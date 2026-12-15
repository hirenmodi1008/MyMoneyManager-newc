#ifndef MONEY_MANAGER_RESTORE_RECEIPTS_TREE_INSPECTION_CORE_H_
#define MONEY_MANAGER_RESTORE_RECEIPTS_TREE_INSPECTION_CORE_H_

#include <cerrno>
#include <cstddef>
#include <dirent.h>
#include <fcntl.h>
#include <string>
#include <vector>
#include <algorithm>
#include <sys/stat.h>
#include <unistd.h>

namespace money_manager_receipts_tree_inspection {

struct Limits {
  size_t max_depth = 32;
  size_t max_entries = 100000;
};

struct Result {
  bool safe = false;
  int error_number = 0;
  size_t entries_seen = 0;
};

struct NamedEntry {
  std::string name;
  dev_t device;
  ino_t inode;
  mode_t mode;
};

// Narrow syscall seam: production uses POSIX defaults; host tests can inject
// deterministic failures and namespace races into this same inspector.
inline int DefaultOpenAt(int fd, const char* path, int flags) {
  return ::openat(fd, path, flags);
}
struct Syscalls {
  int (*open_at)(int, const char*, int) = DefaultOpenAt;
  int (*stat_at)(int, const char*, struct stat*, int) = ::fstatat;
  int (*stat_fd)(int, struct stat*) = ::fstat;
  DIR* (*dir_open)(int) = ::fdopendir;
  dirent* (*dir_read)(DIR*) = ::readdir;
  int (*dir_close)(DIR*) = ::closedir;
  int (*fd_close)(int) = ::close;
};

inline bool SameEntry(const NamedEntry& a, const NamedEntry& b) {
  return a.name == b.name && a.device == b.device &&
         a.inode == b.inode && a.mode == b.mode;
}

inline bool ReadDirectorySnapshot(int directory_fd,
                                  std::vector<NamedEntry>* entries,
                                  size_t* remaining,
                                  int* error_number, const Syscalls& calls) {
  *error_number = 0;
  // openat(".") creates an independent directory stream offset. dup() would
  // share the original open-file-description offset and make the second
  // snapshot appear empty after the first readdir pass.
  const int duplicate_fd = calls.open_at(directory_fd, ".",
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (duplicate_fd < 0) { *error_number = errno; return false; }
  DIR* stream = calls.dir_open(duplicate_fd);
  if (stream == nullptr) {
    *error_number = errno;
    calls.fd_close(duplicate_fd);
    return false;
  }
  errno = 0;
  for (;;) {
    dirent* item = calls.dir_read(stream);
    if (item == nullptr) {
      if (errno != 0) *error_number = errno;
      break;
    }
    const std::string name(item->d_name);
    if (name == "." || name == "..") continue;
    if (name.empty() || name.find('/') != std::string::npos ||
        name.find('\0') != std::string::npos) {
      *error_number = EINVAL;
      calls.dir_close(stream);
      return false;
    }
    if (*remaining == 0) {
      *error_number = E2BIG;
      calls.dir_close(stream);
      return false;
    }
    --(*remaining);
    struct stat observed {};
    if (calls.stat_at(directory_fd, name.c_str(), &observed, AT_SYMLINK_NOFOLLOW) != 0) {
      *error_number = errno;
      calls.dir_close(stream);
      return false;
    }
    entries->push_back({name, observed.st_dev, observed.st_ino, observed.st_mode});
    errno = 0;
  }
  const int read_error = *error_number;
  const int stream_close_result = calls.dir_close(stream);
  const int stream_close_error = errno;
  if (read_error != 0) return false;
  if (stream_close_result != 0) {
    *error_number = stream_close_error != 0 ? stream_close_error : EIO;
    return false;
  }
  std::sort(entries->begin(), entries->end(),
            [](const NamedEntry& a, const NamedEntry& b) { return a.name < b.name; });
  return true;
}

inline bool InspectDirectoryContents(int directory_fd, size_t depth,
                                     const Limits& limits, size_t* remaining,
                                     size_t* seen, int* error_number, const Syscalls& calls) {
  if (depth > limits.max_depth) { *error_number = ELOOP; return false; }
  std::vector<NamedEntry> before;
  if (!ReadDirectorySnapshot(directory_fd, &before, remaining, error_number, calls)) return false;
  *seen += before.size();

  for (const auto& entry : before) {
    if (S_ISDIR(entry.mode)) {
      const int child_fd = calls.open_at(directory_fd, entry.name.c_str(),
          O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
      if (child_fd < 0) { *error_number = errno; return false; }
      struct stat opened {};
      struct stat named_after {};
      const bool opened_ok = calls.stat_fd(child_fd, &opened) == 0 &&
          calls.stat_at(directory_fd, entry.name.c_str(), &named_after, AT_SYMLINK_NOFOLLOW) == 0;
      if (!opened_ok) {
        const int primary_error = errno != 0 ? errno : EIO;
        calls.fd_close(child_fd);
        *error_number = primary_error;
        return false;
      }
      if (!S_ISDIR(opened.st_mode) || !S_ISDIR(named_after.st_mode) ||
          opened.st_dev != entry.device ||
          opened.st_ino != entry.inode || named_after.st_dev != opened.st_dev ||
          named_after.st_ino != opened.st_ino) {
        *error_number = ESTALE;
        calls.fd_close(child_fd);
        return false;
      }
      const bool child_safe = InspectDirectoryContents(
          child_fd, depth + 1, limits, remaining, seen, error_number, calls);
      struct stat named_final {};
      int final_error = 0;
      const int final_stat_result = calls.stat_at(
          directory_fd, entry.name.c_str(), &named_final, AT_SYMLINK_NOFOLLOW);
      if (final_stat_result != 0) {
        final_error = errno != 0 ? errno : EIO;
      } else if (!S_ISDIR(named_final.st_mode) ||
                 named_final.st_dev != opened.st_dev ||
                 named_final.st_ino != opened.st_ino) {
        final_error = ESTALE;
      }
      const int child_close_result = calls.fd_close(child_fd);
      const int child_close_error = errno;
      if (!child_safe) return false;
      if (final_error != 0) {
        *error_number = final_error;
        return false;
      }
      if (child_close_result != 0) {
        *error_number = child_close_error != 0 ? child_close_error : EIO;
        return false;
      }
    } else if (S_ISREG(entry.mode)) {
      const int file_fd = calls.open_at(directory_fd, entry.name.c_str(),
          O_RDONLY | O_NONBLOCK | O_CLOEXEC | O_NOFOLLOW);
      if (file_fd < 0) { *error_number = errno; return false; }
      struct stat opened {};
      struct stat named_after {};
      const bool inspected = calls.stat_fd(file_fd, &opened) == 0 &&
          calls.stat_at(directory_fd, entry.name.c_str(), &named_after, AT_SYMLINK_NOFOLLOW) == 0;
      const int saved_error = inspected ? 0 : errno;
      const int file_close_result = calls.fd_close(file_fd);
      const int file_close_error = errno;
      if (!inspected) { *error_number = saved_error; return false; }
      if (file_close_result != 0) {
        *error_number = file_close_error != 0 ? file_close_error : EIO;
        return false;
      }
      if (!S_ISREG(opened.st_mode) || !S_ISREG(named_after.st_mode) ||
          opened.st_dev != entry.device || opened.st_ino != entry.inode ||
          named_after.st_dev != opened.st_dev || named_after.st_ino != opened.st_ino) {
        *error_number = ESTALE;
        return false;
      }
    } else {
      *error_number = S_ISLNK(entry.mode) ? ELOOP : EINVAL;
      return false;
    }
  }

  std::vector<NamedEntry> after;
  if (!ReadDirectorySnapshot(directory_fd, &after, remaining, error_number, calls)) return false;
  if (before.size() != after.size()) { *error_number = ESTALE; return false; }
  for (size_t i = 0; i < before.size(); ++i) {
    if (!SameEntry(before[i], after[i])) { *error_number = ESTALE; return false; }
  }
  return true;
}

inline Result InspectTreeAt(int parent_fd, const std::string& leaf,
                            const Limits& limits = Limits{}, const Syscalls& calls = Syscalls{}) {
  Result result{};
  if (leaf.empty() || leaf == "." || leaf == ".." ||
      leaf.find('/') != std::string::npos || limits.max_depth == 0 ||
      limits.max_entries == 0) {
    result.error_number = EINVAL;
    return result;
  }
  struct stat before {};
  if (calls.stat_at(parent_fd, leaf.c_str(), &before, AT_SYMLINK_NOFOLLOW) != 0) {
    if (errno == ENOENT) { result.safe = true; return result; }
    result.error_number = errno;
    return result;
  }
  if (!S_ISDIR(before.st_mode)) {
    result.error_number = S_ISLNK(before.st_mode) ? ELOOP : EINVAL;
    return result;
  }
  const int root_fd = calls.open_at(parent_fd, leaf.c_str(),
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  if (root_fd < 0) { result.error_number = errno; return result; }
  struct stat opened {}, named_after {};
  if (calls.stat_fd(root_fd, &opened) != 0 ||
      calls.stat_at(parent_fd, leaf.c_str(), &named_after, AT_SYMLINK_NOFOLLOW) != 0) {
    const int primary_error = errno != 0 ? errno : EIO;
    calls.fd_close(root_fd);
    result.error_number = primary_error;
    return result;
  }
  if (!S_ISDIR(opened.st_mode) || !S_ISDIR(named_after.st_mode) ||
      opened.st_dev != before.st_dev || opened.st_ino != before.st_ino ||
      named_after.st_dev != opened.st_dev || named_after.st_ino != opened.st_ino ||
      !S_ISDIR(named_after.st_mode)) {
    result.error_number = ESTALE;
    calls.fd_close(root_fd);
    return result;
  }
  size_t remaining = limits.max_entries;
  bool safe = InspectDirectoryContents(root_fd, 1, limits, &remaining,
                                       &result.entries_seen, &result.error_number, calls);
  struct stat final_named {};
  int root_revalidation_error = 0;
  if (calls.stat_at(parent_fd, leaf.c_str(), &final_named,
                    AT_SYMLINK_NOFOLLOW) != 0) {
    root_revalidation_error = errno != 0 ? errno : EIO;
  } else if (!S_ISDIR(final_named.st_mode) ||
             final_named.st_dev != opened.st_dev ||
             final_named.st_ino != opened.st_ino) {
    root_revalidation_error = ESTALE;
  }
  const int root_close_result = calls.fd_close(root_fd);
  const int root_close_error = errno;
  if (!safe) {
    // Keep the original tree-inspection failure as the primary error.
  } else if (root_revalidation_error != 0) {
    result.error_number = root_revalidation_error;
    safe = false;
  } else if (root_close_result != 0) {
    result.error_number = root_close_error != 0 ? root_close_error : EIO;
    safe = false;
  }
  result.safe = safe;
  return result;
}

}  // namespace money_manager_receipts_tree_inspection
#endif
