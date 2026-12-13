#ifndef MONEY_MANAGER_RESTORE_LOCK_IDENTITY_CORE_H_
#define MONEY_MANAGER_RESTORE_LOCK_IDENTITY_CORE_H_

#include <sys/stat.h>

namespace money_manager_restore_lock_identity {

inline bool IsRegularFile(const struct stat& value) {
  return S_ISREG(value.st_mode);
}

inline bool SameRegularFileIdentity(const struct stat& held,
                                    const struct stat& named) {
  return IsRegularFile(held) && IsRegularFile(named) &&
         held.st_dev == named.st_dev && held.st_ino == named.st_ino;
}

}  // namespace money_manager_restore_lock_identity

#endif
