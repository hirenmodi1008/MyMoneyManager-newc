#include <cassert>
#include <cstdint>
#include <cstdio>
#include <limits>

#include "../../android/app/src/main/cpp/restore_receipts_inspection_evidence_core.h"

using namespace money_manager_receipts_transaction;

static long long ValidEvidence[kAndroidReceiptsInspectionEvidenceSize] = {
    0, 0, 10, 101, 10, 202, 1,
    1, 10, 301, 0040755,
    0, -1, -1, 0,
    1, 10, 302, 0040755,
    1, 1, 1
};

int main() {
  {
    Inspection decoded{};
    assert(DecodeSuccessfulInspectionEvidence(
        ValidEvidence, kAndroidReceiptsInspectionEvidenceSize, &decoded));
    assert(ValidDirectory(decoded.canonical));
    assert(ValidMissing(decoded.original));
    assert(ValidDirectory(decoded.selected));
    assert(SameIdentity(decoded.canonical_parent, Identity{10, 101, true}));
    assert(SameIdentity(decoded.staging_parent, Identity{10, 202, true}));
    assert(decoded.same_filesystem && decoded.descriptor_relative_no_follow);
    assert(decoded.all_descriptors_revalidated && decoded.all_tree_entries_safe);
    assert(ValidPreflight(decoded));
    std::puts("PASS: JNI C/O/S evidence decodes into coordinator inspection");
  }
  {
    Inspection decoded{};
    assert(!DecodeSuccessfulInspectionEvidence(ValidEvidence, 21, &decoded));
    assert(!DecodeSuccessfulInspectionEvidence(nullptr, 22, &decoded));
    assert(!DecodeSuccessfulInspectionEvidence(ValidEvidence, 22, nullptr));
    std::puts("PASS: null and truncated JNI evidence is rejected");
  }
  {
    auto bad = ValidEvidence;
    bad[21] = 0;
    Inspection decoded{};
    assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
    bad = ValidEvidence; bad[20] = 0;
    assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
    bad = ValidEvidence; bad[19] = 0;
    assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
    std::puts("PASS: incomplete inspection flags fail closed");
  }
  {
    auto bad = ValidEvidence;
    bad[7] = 3;
    Inspection decoded{};
    assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
    bad = ValidEvidence; bad[15] = 2;
    assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
    bad = ValidEvidence; bad[11] = 4;
    assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
    std::puts("PASS: symlink, special and unknown entries are rejected");
  }
  {
    auto bad = ValidEvidence;
    bad[4] = 11;
    Inspection decoded{};
    assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
    bad = ValidEvidence; bad[3] = -1;
    assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
    bad = ValidEvidence; bad[9] = 0;
    assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
    std::puts("PASS: invalid parent and entry identities are rejected");
  }
  {
    auto bad = ValidEvidence;
    bad[0] = 4;
    Inspection decoded{};
    assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
    bad = ValidEvidence; bad[1] = 5;
    assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
    bad = ValidEvidence; bad[6] = 0;
    assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
    std::puts("PASS: failed JNI status and cross-filesystem evidence are rejected");
  }
  {
    // A 64-bit JNI slot must not be accepted merely because its low mode_t
    // bits happen to describe a directory after a narrowing cast.
    if (static_cast<unsigned long long>(
            std::numeric_limits<mode_t>::max()) <
        static_cast<unsigned long long>(
            std::numeric_limits<long long>::max())) {
      auto bad = ValidEvidence;
      bad[10] = static_cast<long long>(
                    std::numeric_limits<mode_t>::max()) + 1LL;
      Inspection decoded{};
      assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
      bad = ValidEvidence;
      bad[18] = static_cast<long long>(
                    std::numeric_limits<mode_t>::max()) + 1LL;
      assert(!DecodeSuccessfulInspectionEvidence(bad, 22, &decoded));
      std::puts("PASS: out-of-range mode_t evidence is rejected before narrowing");
    }
  }
}
