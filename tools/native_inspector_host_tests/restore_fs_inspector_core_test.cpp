#include <cassert>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#include "../../android/app/src/main/cpp/restore_fs_inspector_core.h"

using money_manager_restore_fs::InspectDirectoryPathAt;
using money_manager_restore_fs::InspectAndCompareDirectoryParents;
using money_manager_restore_fs::CompareDirectoryDescriptorIdentity;
using money_manager_restore_fs::IsSingleSafeComponent;
using money_manager_restore_fs::Status;

int main() {
  char template_path[] = "/tmp/mmm_restore_inspector_XXXXXX";
  char* root_path = mkdtemp(template_path);
  assert(root_path != nullptr);

  const std::string root(root_path);
  const std::string level_one = root + "/level_one";
  const std::string level_two = level_one + "/level_two";
  const std::string final_dir = level_two + "/final_dir";
  const std::string file_path = root + "/plain_file";
  const std::string symlink_one = root + "/linked_level";
  const std::string symlink_two = level_one + "/linked_level_two";

  assert(mkdir(level_one.c_str(), 0700) == 0);
  assert(mkdir(level_two.c_str(), 0700) == 0);
  assert(mkdir(final_dir.c_str(), 0700) == 0);
  int file_fd = open(file_path.c_str(), O_CREAT | O_WRONLY | O_EXCL, 0600);
  assert(file_fd >= 0);
  close(file_fd);
  assert(symlinkat("level_one", AT_FDCWD, symlink_one.c_str()) == 0);
  assert(symlinkat("level_two", AT_FDCWD, symlink_two.c_str()) == 0);

  const int root_fd = open(root.c_str(),
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  assert(root_fd >= 0);

  assert(IsSingleSafeComponent("level_one"));
  assert(!IsSingleSafeComponent(""));
  assert(!IsSingleSafeComponent("."));
  assert(!IsSingleSafeComponent(".."));
  assert(!IsSingleSafeComponent("../level_one"));
  assert(!IsSingleSafeComponent("a/b"));
  assert(!IsSingleSafeComponent("a\\b"));
  assert(!IsSingleSafeComponent(std::string(121, 'x')));

  const std::vector<std::string> valid_path = {
      "level_one", "level_two", "final_dir"};
  const auto valid = InspectDirectoryPathAt(root_fd, valid_path);
  assert(valid.status == Status::kOk);
  assert(valid.has_root_stat);
  assert(valid.components.size() == 3);
  for (const auto& evidence : valid.components) {
    assert(evidence.parent_before.st_dev == evidence.parent_after.st_dev);
    assert(evidence.parent_before.st_ino == evidence.parent_after.st_ino);
    assert(evidence.child.st_dev == evidence.entry.st_dev);
    assert(evidence.child.st_ino == evidence.entry.st_ino);
    assert(S_ISDIR(evidence.child.st_mode));
  }

  const auto missing = InspectDirectoryPathAt(
      root_fd, {"level_one", "not_present"});
  assert(missing.status == Status::kChildOpenFailed);
  assert(missing.error_number == ENOENT);

  const auto linked_first = InspectDirectoryPathAt(
      root_fd, {"linked_level", "level_two"});
  assert(linked_first.status == Status::kChildOpenFailed);
  assert(linked_first.error_number == ELOOP || linked_first.error_number == ENOTDIR);

  const auto linked_nested = InspectDirectoryPathAt(
      root_fd, {"level_one", "linked_level_two", "final_dir"});
  assert(linked_nested.status == Status::kChildOpenFailed);
  assert(linked_nested.error_number == ELOOP || linked_nested.error_number == ENOTDIR);

  const auto regular = InspectDirectoryPathAt(root_fd, {"plain_file"});
  assert(regular.status == Status::kChildOpenFailed ||
         regular.status == Status::kUnexpectedType);

  const auto traversal = InspectDirectoryPathAt(root_fd, {"level_one", "..", "level_two"});
  assert(traversal.status == Status::kInvalidName);
  const auto empty = InspectDirectoryPathAt(root_fd, {});
  assert(empty.status == Status::kInvalidName);
  const auto too_deep = InspectDirectoryPathAt(
      root_fd, std::vector<std::string>(33, "x"));
  assert(too_deep.status == Status::kInvalidName);

  // Compare two opened descriptors that refer to the same directory object.
  const auto same_object = CompareDirectoryDescriptorIdentity(root_fd, root_fd);
  assert(same_object.status == Status::kOk);
  assert(same_object.has_comparison);
  assert(same_object.same_object);

  // Compare a different real directory object, even on the same filesystem.
  const int level_one_fd = openat(root_fd, "level_one",
      O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
  assert(level_one_fd >= 0);
  const auto different_object =
      CompareDirectoryDescriptorIdentity(root_fd, level_one_fd);
  assert(different_object.status == Status::kOk);
  assert(different_object.has_comparison);
  assert(!different_object.same_object);
  close(level_one_fd);

  // Compare two independently pinned directory parents on the same filesystem.
  const auto same_fs = InspectAndCompareDirectoryParents(
      root_fd, {"level_one"}, root_fd, {"level_one", "level_two"});
  assert(same_fs.status == Status::kOk);
  assert(same_fs.has_filesystem_comparison);
  assert(same_fs.same_filesystem);

  // If /dev/shm is mounted separately, verify a cross-filesystem result.
  // Skip only when the test environment does not provide a separate mount.
  struct stat shm_stat {};
  if (stat("/dev/shm", &shm_stat) == 0 &&
      shm_stat.st_dev != valid.root_stat.st_dev) {
    const int shm_fd = open("/dev/shm",
        O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
    assert(shm_fd >= 0);
    assert(mkdirat(shm_fd, "mmm_restore_fs_probe", 0700) == 0);
    const auto different_fs = InspectAndCompareDirectoryParents(
        root_fd, {"level_one"}, shm_fd, {"mmm_restore_fs_probe"});
    assert(different_fs.status == Status::kOk);
    assert(different_fs.has_filesystem_comparison);
    assert(!different_fs.same_filesystem);
    std::puts("PASS: cross-filesystem parent comparison");
    assert(unlinkat(shm_fd, "mmm_restore_fs_probe", AT_REMOVEDIR) == 0);
    close(shm_fd);
  }

  const auto invalid_second = InspectAndCompareDirectoryParents(
      root_fd, {"level_one"}, root_fd, {".."});
  assert(invalid_second.status == Status::kInvalidName);
  assert(!invalid_second.has_filesystem_comparison);

  // A path replacement cannot redirect traversal after the root is pinned.
  const std::string moved_root = root + "_moved";
  assert(rename(root.c_str(), moved_root.c_str()) == 0);
  assert(mkdir(root.c_str(), 0700) == 0);
  const std::string replacement_one = root + "/level_one";
  assert(mkdir(replacement_one.c_str(), 0700) == 0);
  assert(mkdir((replacement_one + "/level_two").c_str(), 0700) == 0);
  assert(mkdir((replacement_one + "/level_two/final_dir").c_str(), 0700) == 0);

  const auto pinned = InspectDirectoryPathAt(root_fd, valid_path);
  assert(pinned.status == Status::kOk);
  struct stat replacement_stat {};
  assert(stat((replacement_one + "/level_two/final_dir").c_str(),
              &replacement_stat) == 0);
  assert(pinned.components.back().child.st_ino != replacement_stat.st_ino);

  close(root_fd);

  assert(unlink((moved_root + "/linked_level").c_str()) == 0);
  assert(unlink((moved_root + "/level_one/linked_level_two").c_str()) == 0);
  assert(unlink((moved_root + "/plain_file").c_str()) == 0);
  assert(rmdir((moved_root + "/level_one/level_two/final_dir").c_str()) == 0);
  assert(rmdir((moved_root + "/level_one/level_two").c_str()) == 0);
  assert(rmdir((moved_root + "/level_one").c_str()) == 0);
  assert(rmdir(moved_root.c_str()) == 0);
  assert(rmdir((replacement_one + "/level_two/final_dir").c_str()) == 0);
  assert(rmdir((replacement_one + "/level_two").c_str()) == 0);
  assert(rmdir(replacement_one.c_str()) == 0);
  assert(rmdir(root.c_str()) == 0);

  std::puts("PASS: safe component validation");
  std::puts("PASS: three-component directory traversal");
  std::puts("PASS: every component identity and parent revalidation");
  std::puts("PASS: missing nested child rejection");
  std::puts("PASS: first-component symlink rejection");
  std::puts("PASS: nested-component symlink rejection");
  std::puts("PASS: regular-file rejection");
  std::puts("PASS: traversal, empty and excessive-depth rejection");
  std::puts("PASS: pinned root survives path replacement");
  std::puts("PASS: same-filesystem parent comparison");
  std::puts("PASS: identical directory descriptor identity");
  std::puts("PASS: distinct directory object identity");
  std::puts("PASS: invalid second root fails closed");
  return 0;
}
