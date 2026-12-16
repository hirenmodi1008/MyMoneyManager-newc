#include <cassert>
#include <cstdio>
#include <sys/stat.h>

#include "../../android/app/src/main/cpp/restore_receipts_rename_preflight_core.h"

using namespace money_manager_receipts_rename_preflight;

static struct stat Dir(dev_t device, ino_t inode) {
  struct stat value{};
  value.st_mode = S_IFDIR | 0700;
  value.st_dev = device;
  value.st_ino = inode;
  return value;
}

int main() {
  const auto canonical = Dir(7, 101);
  const auto staging = Dir(7, 202);
  assert(ParentPairMatches(canonical, staging, 7, 101, 7, 202));
  assert(!ParentPairMatches(canonical, staging, 7, 999, 7, 202));
  assert(!ParentPairMatches(canonical, Dir(8, 202), 7, 101, 8, 202));
  std::puts("PASS: parent identities and same-filesystem requirement");

  const auto source = Dir(7, 303);
  assert(SourceMatches(source, 7, 303));
  assert(!SourceMatches(source, 7, 304));
  assert(!SourceMatches(source, 8, 303));
  auto non_directory = source;
  non_directory.st_mode = S_IFLNK | 0777;
  assert(!SourceMatches(non_directory, 7, 303));
  std::puts("PASS: source directory identity and type");

  assert(NamespaceEdgeMatches(canonical, canonical));
  assert(!NamespaceEdgeMatches(canonical, Dir(7, 999)));
  auto symlink_edge = canonical;
  symlink_edge.st_mode = S_IFLNK | 0777;
  assert(!NamespaceEdgeMatches(canonical, symlink_edge));
  std::puts("PASS: opened parent remains attached to its no-follow namespace edge");
}
