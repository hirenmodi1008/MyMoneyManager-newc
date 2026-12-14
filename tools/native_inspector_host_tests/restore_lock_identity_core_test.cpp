#include <cassert>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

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

  char path[] = "/tmp/mmm-lock-identity-XXXXXX";
  const int held_fd = mkstemp(path);
  assert(held_fd >= 0);
  const int duplicate_fd = dup(held_fd);
  assert(duplicate_fd >= 0);

  struct stat held_actual {};
  struct stat duplicate_actual {};
  assert(fstat(held_fd, &held_actual) == 0);
  assert(fstat(duplicate_fd, &duplicate_actual) == 0);
  assert(SameRegularFileIdentity(held_actual, duplicate_actual));

  assert(unlink(path) == 0);
  const int replacement_fd = open(
      path, O_CREAT | O_EXCL | O_RDWR | O_CLOEXEC, 0600);
  assert(replacement_fd >= 0);
  struct stat replacement_actual {};
  assert(fstat(replacement_fd, &replacement_actual) == 0);
  assert(!SameRegularFileIdentity(held_actual, replacement_actual));

  assert(close(replacement_fd) == 0);
  assert(unlink(path) == 0);
  assert(close(duplicate_fd) == 0);
  assert(close(held_fd) == 0);

  std::puts("PASS: lock descriptor identity rejects path replacement");
  return 0;
}
