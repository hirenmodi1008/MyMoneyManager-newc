#ifndef MONEY_MANAGER_RECEIPTS_RENAME_PREFLIGHT_CORE_H_
#define MONEY_MANAGER_RECEIPTS_RENAME_PREFLIGHT_CORE_H_

#include <cstdint>
#include <sys/stat.h>

namespace money_manager_receipts_rename_preflight {

inline bool SameDirectory(const struct stat& opened,
                          const struct stat& expected) {
  return S_ISDIR(opened.st_mode) && S_ISDIR(expected.st_mode) &&
         opened.st_dev == expected.st_dev && opened.st_ino == expected.st_ino;
}

inline bool ParentPairMatches(const struct stat& canonical,
                              const struct stat& staging,
                              uint64_t canonical_device,
                              uint64_t canonical_inode,
                              uint64_t staging_device,
                              uint64_t staging_inode) {
  return S_ISDIR(canonical.st_mode) && S_ISDIR(staging.st_mode) &&
         static_cast<uint64_t>(canonical.st_dev) == canonical_device &&
         static_cast<uint64_t>(canonical.st_ino) == canonical_inode &&
         static_cast<uint64_t>(staging.st_dev) == staging_device &&
         static_cast<uint64_t>(staging.st_ino) == staging_inode &&
         canonical.st_dev == staging.st_dev;
}

inline bool SourceMatches(const struct stat& source,
                          uint64_t expected_device,
                          uint64_t expected_inode) {
  return S_ISDIR(source.st_mode) &&
         static_cast<uint64_t>(source.st_dev) == expected_device &&
         static_cast<uint64_t>(source.st_ino) == expected_inode;
}

inline bool NamespaceEdgeMatches(const struct stat& opened,
                                 const struct stat& named_edge) {
  return SameDirectory(opened, named_edge);
}

}  // namespace money_manager_receipts_rename_preflight

#endif  // MONEY_MANAGER_RECEIPTS_RENAME_PREFLIGHT_CORE_H_
