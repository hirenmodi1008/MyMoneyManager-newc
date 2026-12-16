#ifndef MONEY_MANAGER_RESTORE_RECEIPTS_INSPECTION_EVIDENCE_CORE_H_
#define MONEY_MANAGER_RESTORE_RECEIPTS_INSPECTION_EVIDENCE_CORE_H_

#include <cstddef>
#include <cstdint>
#include <limits>
#include <sys/stat.h>

#include "restore_receipts_directory_transaction_core.h"

namespace money_manager_receipts_transaction {

// JNI's read-only Android C/O/S probe returns a fixed 22-slot evidence array.
// Keep this decoder independent of JNI so the exact ABI mapping is host-testable.
constexpr size_t kAndroidReceiptsInspectionEvidenceSize = 22;

inline bool DecodeSuccessfulInspectionEvidence(
    const long long* values, size_t count, Inspection* inspection) {
  if (values == nullptr || inspection == nullptr ||
      count != kAndroidReceiptsInspectionEvidenceSize ||
      values[0] != 0 || values[1] != 0 ||
      values[6] != 1 || values[19] != 1 ||
      values[20] != 1 || values[21] != 1) {
    return false;
  }

  const auto decode_entry = [](long long kind, long long device, long long inode,
                               long long mode, Entry* output) -> bool {
    if (output == nullptr || kind < 0 || kind > 4) return false;
    if (kind == 0) {
      *output = Entry{EntryKind::kMissing, Identity{}};
      return device == -1 && inode == -1 && mode == 0;
    }
    if (kind == 1) {
      // JNI transports mode_t through signed 64-bit slots. Reject values that
      // cannot be represented by mode_t before casting, rather than allowing
      // high bits to truncate into a valid directory mode.
      if (device < 0 || inode <= 0 || mode < 0 ||
          static_cast<unsigned long long>(mode) >
              static_cast<unsigned long long>(
                  std::numeric_limits<mode_t>::max()) ||
          !S_ISDIR(static_cast<mode_t>(mode))) {
        return false;
      }
      *output = Entry{EntryKind::kDirectory,
                      Identity{static_cast<uint64_t>(device),
                               static_cast<uint64_t>(inode), true}};
      return true;
    }
    *output = Entry{EntryKind::kOther, Identity{}};
    return false;
  };

  Inspection decoded{};
  if (values[2] < 0 || values[3] <= 0 ||
      values[4] < 0 || values[5] <= 0 ||
      values[2] != values[4]) {
    return false;
  }
  decoded.canonical_parent =
      Identity{static_cast<uint64_t>(values[2]),
               static_cast<uint64_t>(values[3]), true};
  decoded.staging_parent =
      Identity{static_cast<uint64_t>(values[4]),
               static_cast<uint64_t>(values[5]), true};
  decoded.parent_identities_valid = true;
  decoded.same_filesystem = true;
  decoded.descriptor_relative_no_follow = true;
  decoded.all_descriptors_revalidated = true;
  decoded.all_tree_entries_safe = true;

  if (!decode_entry(values[7], values[8], values[9], values[10],
                    &decoded.canonical) ||
      !decode_entry(values[11], values[12], values[13], values[14],
                    &decoded.original) ||
      !decode_entry(values[15], values[16], values[17], values[18],
                    &decoded.selected)) {
    return false;
  }
  *inspection = decoded;
  return true;
}

}  // namespace money_manager_receipts_transaction

#endif  // MONEY_MANAGER_RESTORE_RECEIPTS_INSPECTION_EVIDENCE_CORE_H_
