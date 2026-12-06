#ifndef MONEY_MANAGER_RESTORE_FS_INSPECTOR_CORE_H_
#define MONEY_MANAGER_RESTORE_FS_INSPECTOR_CORE_H_

#include <cerrno>
#include <string>
#include <vector>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace money_manager_restore_fs {

enum class Status : int {
  kOk = 0,
  kInvalidName = 1,
  kRootOpenFailed = 2,
  kRootStatFailed = 3,
  kChildOpenFailed = 4,
  kChildStatFailed = 5,
  kEntryStatFailed = 6,
  kIdentityMismatch = 7,
  kUnexpectedType = 8,
};

struct ComponentEvidence {
  struct stat parent_before;
  struct stat child;
  struct stat entry;
  struct stat parent_after;
};

struct InspectionResult {
  Status status;
  int error_number;
  struct stat root_stat;
  std::vector<ComponentEvidence> components;
  bool has_root_stat;
};

class OwnedDescriptors {
 public:
  ~OwnedDescriptors() {
    for (auto it = descriptors_.rbegin(); it != descriptors_.rend(); ++it) {
      if (*it >= 0) close(*it);
    }
  }
  void Add(int fd) { descriptors_.push_back(fd); }
  int At(size_t index) const { return descriptors_.at(index); }

 private:
  std::vector<int> descriptors_;
};

inline bool IsSingleSafeComponent(const std::string& value) {
  if (value.empty() || value == "." || value == ".." ||
      value.size() > 120 || value.find('/') != std::string::npos ||
      value.find('\\') != std::string::npos) {
    return false;
  }
  for (unsigned char c : value) {
    const bool allowed = (c >= 'a' && c <= 'z') ||
                         (c >= 'A' && c <= 'Z') ||
                         (c >= '0' && c <= '9') || c == '_' || c == '-';
    if (!allowed) return false;
  }
  return true;
}

/// Inspect a relative path one component at a time. Every opened directory
/// descriptor remains pinned until the complete traversal and revalidation
/// finish. No component may contain a separator or traversal token.
inline InspectionResult InspectDirectoryPathAt(
    int root_fd, const std::vector<std::string>& components) {
  InspectionResult result{};
  result.status = Status::kInvalidName;
  result.error_number = EINVAL;

  if (root_fd < 0 || components.empty() || components.size() > 32) return result;
  for (const auto& component : components) {
    if (!IsSingleSafeComponent(component)) return result;
  }

  OwnedDescriptors owned;
  const int root_copy = dup(root_fd);
  if (root_copy < 0) {
    result.status = Status::kRootOpenFailed;
    result.error_number = errno;
    return result;
  }
  owned.Add(root_copy);

  if (fstat(root_copy, &result.root_stat) != 0) {
    result.status = Status::kRootStatFailed;
    result.error_number = errno;
    return result;
  }
  result.has_root_stat = true;
  if (!S_ISDIR(result.root_stat.st_mode)) {
    result.status = Status::kRootStatFailed;
    result.error_number = ENOTDIR;
    return result;
  }

  int parent_fd = root_copy;
  for (const auto& component : components) {
    ComponentEvidence evidence{};
    if (fstat(parent_fd, &evidence.parent_before) != 0) {
      result.status = Status::kRootStatFailed;
      result.error_number = errno;
      return result;
    }
    if (!S_ISDIR(evidence.parent_before.st_mode)) {
      result.status = Status::kRootStatFailed;
      result.error_number = ENOTDIR;
      return result;
    }

    const int child_fd = openat(parent_fd, component.c_str(),
        O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
    if (child_fd < 0) {
      result.status = Status::kChildOpenFailed;
      result.error_number = errno;
      return result;
    }
    owned.Add(child_fd);

    if (fstat(child_fd, &evidence.child) != 0) {
      result.status = Status::kChildStatFailed;
      result.error_number = errno;
      return result;
    }
    if (!S_ISDIR(evidence.child.st_mode)) {
      result.status = Status::kUnexpectedType;
      result.error_number = ENOTDIR;
      return result;
    }

    if (fstatat(parent_fd, component.c_str(), &evidence.entry,
                AT_SYMLINK_NOFOLLOW) != 0) {
      result.status = Status::kEntryStatFailed;
      result.error_number = errno;
      return result;
    }
    const bool same_child =
        evidence.child.st_dev == evidence.entry.st_dev &&
        evidence.child.st_ino == evidence.entry.st_ino &&
        S_ISDIR(evidence.entry.st_mode);
    if (!same_child) {
      result.status = Status::kIdentityMismatch;
      result.error_number = ESTALE;
      return result;
    }
    result.components.push_back(evidence);
    parent_fd = child_fd;
  }

  // Revalidate every pinned descriptor and each named edge while all
  // descriptors remain open. This detects many namespace replacement races,
  // but does not claim immunity to all concurrent filesystem mutation.
  for (size_t i = 0; i < result.components.size(); ++i) {
    auto& evidence = result.components[i];
    const int pinned_parent = owned.At(i);
    const int pinned_child = owned.At(i + 1);
    struct stat parent_after {};
    if (fstat(pinned_parent, &parent_after) != 0) {
      result.status = Status::kRootStatFailed;
      result.error_number = errno;
      return result;
    }
    if (parent_after.st_dev != evidence.parent_before.st_dev ||
        parent_after.st_ino != evidence.parent_before.st_ino ||
        !S_ISDIR(parent_after.st_mode)) {
      result.status = Status::kIdentityMismatch;
      result.error_number = ESTALE;
      return result;
    }
    struct stat child_after {};
    if (fstat(pinned_child, &child_after) != 0) {
      result.status = Status::kChildStatFailed;
      result.error_number = errno;
      return result;
    }
    struct stat entry_after {};
    if (fstatat(pinned_parent, components[i].c_str(), &entry_after,
                AT_SYMLINK_NOFOLLOW) != 0) {
      result.status = Status::kEntryStatFailed;
      result.error_number = errno;
      return result;
    }
    if (child_after.st_dev != evidence.child.st_dev ||
        child_after.st_ino != evidence.child.st_ino ||
        entry_after.st_dev != child_after.st_dev ||
        entry_after.st_ino != child_after.st_ino ||
        !S_ISDIR(entry_after.st_mode)) {
      result.status = Status::kIdentityMismatch;
      result.error_number = ESTALE;
      return result;
    }
    evidence.parent_after = parent_after;
  }

  struct stat root_after {};
  if (fstat(root_copy, &root_after) != 0 ||
      root_after.st_dev != result.root_stat.st_dev ||
      root_after.st_ino != result.root_stat.st_ino ||
      !S_ISDIR(root_after.st_mode)) {
    result.status = Status::kIdentityMismatch;
    result.error_number = ESTALE;
    return result;
  }

  result.status = Status::kOk;
  result.error_number = 0;
  return result;
}


struct DualRootInspectionResult {
  Status status;
  int error_number;
  InspectionResult first;
  InspectionResult second;
  bool same_filesystem;
  bool has_filesystem_comparison;
};

/// Inspect two directory paths from independently trusted, already-open root
/// descriptors and compare the terminal directory st_dev values. Callers
/// must pass the actual source and destination parent directories, not
/// arbitrary user-controlled paths.
inline DualRootInspectionResult InspectAndCompareDirectoryParents(
    int first_root_fd, const std::vector<std::string>& first_components,
    int second_root_fd, const std::vector<std::string>& second_components) {
  DualRootInspectionResult result{};
  result.status = Status::kInvalidName;
  result.error_number = EINVAL;
  result.same_filesystem = false;
  result.has_filesystem_comparison = false;

  if (first_root_fd < 0 || second_root_fd < 0 ||
      first_components.empty() || second_components.empty()) {
    return result;
  }

  result.first = InspectDirectoryPathAt(first_root_fd, first_components);
  if (result.first.status != Status::kOk) {
    result.status = result.first.status;
    result.error_number = result.first.error_number;
    return result;
  }

  result.second = InspectDirectoryPathAt(second_root_fd, second_components);
  if (result.second.status != Status::kOk) {
    result.status = result.second.status;
    result.error_number = result.second.error_number;
    return result;
  }

  const struct stat& first_parent = result.first.components.back().child;
  const struct stat& second_parent = result.second.components.back().child;
  result.same_filesystem = first_parent.st_dev == second_parent.st_dev;
  result.has_filesystem_comparison = true;
  result.status = Status::kOk;
  result.error_number = 0;
  return result;
}


struct DirectoryIdentityComparison {
  Status status;
  int error_number;
  struct stat trusted;
  struct stat candidate;
  bool same_object;
  bool has_comparison;
};

/// Compare two already-open directory descriptors by fstat identity.
/// Does not inspect or mutate directory contents.
inline DirectoryIdentityComparison CompareDirectoryDescriptorIdentity(
    int trusted_fd, int candidate_fd) {
  DirectoryIdentityComparison result{};
  result.status = Status::kRootStatFailed;
  result.error_number = EBADF;
  result.same_object = false;
  result.has_comparison = false;
  if (trusted_fd < 0 || candidate_fd < 0) return result;

  if (fstat(trusted_fd, &result.trusted) != 0) {
    result.error_number = errno;
    return result;
  }
  if (!S_ISDIR(result.trusted.st_mode)) {
    result.error_number = ENOTDIR;
    return result;
  }
  if (fstat(candidate_fd, &result.candidate) != 0) {
    result.error_number = errno;
    return result;
  }
  if (!S_ISDIR(result.candidate.st_mode)) {
    result.status = Status::kUnexpectedType;
    result.error_number = ENOTDIR;
    return result;
  }

  struct stat trusted_after {};
  struct stat candidate_after {};
  if (fstat(trusted_fd, &trusted_after) != 0 ||
      fstat(candidate_fd, &candidate_after) != 0) {
    result.error_number = errno;
    return result;
  }
  if (trusted_after.st_dev != result.trusted.st_dev ||
      trusted_after.st_ino != result.trusted.st_ino ||
      candidate_after.st_dev != result.candidate.st_dev ||
      candidate_after.st_ino != result.candidate.st_ino) {
    result.status = Status::kIdentityMismatch;
    result.error_number = ESTALE;
    return result;
  }

  result.same_object =
      result.trusted.st_dev == result.candidate.st_dev &&
      result.trusted.st_ino == result.candidate.st_ino;
  result.has_comparison = true;
  result.status = Status::kOk;
  result.error_number = 0;
  return result;
}

}  // namespace money_manager_restore_fs

#endif  // MONEY_MANAGER_RESTORE_FS_INSPECTOR_CORE_H_
