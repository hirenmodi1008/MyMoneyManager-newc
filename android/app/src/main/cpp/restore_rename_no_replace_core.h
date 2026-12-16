#ifndef MONEY_MANAGER_RESTORE_RENAME_NO_REPLACE_CORE_H_
#define MONEY_MANAGER_RESTORE_RENAME_NO_REPLACE_CORE_H_

#include <cerrno>
#include <string>

#include <sys/syscall.h>
#include <unistd.h>

namespace money_manager_restore_rename {

constexpr unsigned int kRenameNoReplace = 1U;

struct Result {
  bool ok;
  int error_number;
};

class RenameAt2 {
 public:
  virtual ~RenameAt2() = default;
  virtual bool Invoke(int source_parent_fd, const char* source_name,
                      int destination_parent_fd, const char* destination_name,
                      unsigned int flags, int* error_number) = 0;
};

// Linux/Android syscall adapter. If this ABI's NDK headers do not expose the
// syscall number, or the running kernel/filesystem rejects it, fail closed.
class LinuxRenameAt2 final : public RenameAt2 {
 public:
  bool Invoke(int source_parent_fd, const char* source_name,
              int destination_parent_fd, const char* destination_name,
              unsigned int flags, int* error_number) override {
#if defined(__NR_renameat2)
    if (syscall(__NR_renameat2, source_parent_fd, source_name,
                destination_parent_fd, destination_name, flags) == 0) {
      return true;
    }
    if (error_number != nullptr) *error_number = errno;
    return false;
#else
    (void)source_parent_fd;
    (void)source_name;
    (void)destination_parent_fd;
    (void)destination_name;
    (void)flags;
    if (error_number != nullptr) *error_number = ENOSYS;
    return false;
#endif
  }
};

inline bool IsSafeLeafName(const std::string& name) {
  return !name.empty() && name != "." && name != ".." &&
      name.find('/') == std::string::npos &&
      name.find(char{0}) == std::string::npos;
}

// Calls renameat2(RENAME_NOREPLACE) exactly once. Unsupported kernels or
// filesystems fail closed; callers must not fall back to rename(), link/unlink,
// or copy/delete for a directory transaction.
inline Result RenameDirectoryNoReplace(
    RenameAt2& operation, int source_parent_fd, const std::string& source_name,
    int destination_parent_fd, const std::string& destination_name) {
  if (source_parent_fd < 0 || destination_parent_fd < 0 ||
      !IsSafeLeafName(source_name) || !IsSafeLeafName(destination_name)) {
    return {false, EINVAL};
  }
  int error_number = 0;
  if (!operation.Invoke(source_parent_fd, source_name.c_str(),
                        destination_parent_fd, destination_name.c_str(),
                        kRenameNoReplace, &error_number)) {
    return {false, error_number == 0 ? EIO : error_number};
  }
  return {true, 0};
}

}  // namespace money_manager_restore_rename

#endif  // MONEY_MANAGER_RESTORE_RENAME_NO_REPLACE_CORE_H_
