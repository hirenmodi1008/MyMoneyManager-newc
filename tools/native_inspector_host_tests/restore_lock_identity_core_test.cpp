#include <cassert>
#include <cstdio>
#include <sys/stat.h>

#include "../../android/app/src/main/cpp/restore_lock_identity_core.h"

using money_manager_restore_lock_identity::IsRegularFile;
using money_manager_restore_lock_identity::SameRegularFileIdentity;

int main() {
  struct stat held {};
  struct stat named {};
  held.st_mode = S_IFREG | 0600;
  named.st_mode = S_IFREG | 0600;
  held.st_dev = named.st_dev = 7;
  held.st_ino = named.st_ino = 41;
  assert(IsRegularFile(held));
  assert(SameRegularFileIdentity(held, named));

  named.st_ino = 42;
  assert(!SameRegularFileIdentity(held, named));
  named.st_ino = 41;
  named.st_dev = 8;
  assert(!SameRegularFileIdentity(held, named));

  named.st_dev = 7;
  named.st_mode = S_IFLNK | 0777;
  assert(!IsRegularFile(named));
  assert(!SameRegularFileIdentity(held, named));

  held.st_mode = S_IFDIR | 0700;
  named.st_mode = S_IFREG | 0600;
  assert(!IsRegularFile(held));
  assert(!SameRegularFileIdentity(held, named));

  std::puts("PASS: held lock descriptor requires regular-file device/inode identity");
  return 0;
}
