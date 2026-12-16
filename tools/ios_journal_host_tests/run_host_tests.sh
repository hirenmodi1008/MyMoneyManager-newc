#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
if [[ ! -f "$ROOT_DIR/ios/Runner/AppDelegate.swift" ]]; then
  echo "Could not resolve repository root from iOS host test runner: $ROOT_DIR" >&2
  exit 2
fi
SOURCE="$ROOT_DIR/ios/Runner/AppDelegate.swift"
JOURNAL_TESTS="$ROOT_DIR/tools/ios_journal_host_tests/RestoreJournalWriteCoordinatorTests.swift"
PROMOTION_TESTS="$ROOT_DIR/tools/ios_journal_host_tests/RestoreStagedPromotionCoordinatorTests.swift"
HELD_RELEASE_TESTS="$ROOT_DIR/tools/ios_journal_host_tests/HeldProfileTransactionLockReleaseCoordinatorTests.swift"
HELD_ACQUISITION_TESTS="$ROOT_DIR/tools/ios_journal_host_tests/HeldProfileTransactionLockAcquisitionLifecycleTests.swift"
RECEIPTS_TRANSACTION_TESTS="$ROOT_DIR/tools/ios_journal_host_tests/ReceiptsDirectoryTransactionCoordinatorTests.swift"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT
python3 - "$SOURCE" "$TEMP_DIR/Coordinators.swift" <<'PY'
import pathlib
import sys

source = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [
    ("// BEGIN RESTORE JOURNAL WRITE COORDINATOR", "// END RESTORE JOURNAL WRITE COORDINATOR"),
    ("// BEGIN RESTORE STAGED PROMOTION COORDINATOR", "// END RESTORE STAGED PROMOTION COORDINATOR"),
    ("// BEGIN HELD PROFILE TRANSACTION LOCK RELEASE COORDINATOR", "// END HELD PROFILE TRANSACTION LOCK RELEASE COORDINATOR"),
    ("// BEGIN HELD PROFILE TRANSACTION LOCK ACQUISITION LIFECYCLE", "// END HELD PROFILE TRANSACTION LOCK ACQUISITION LIFECYCLE"),
    ("// BEGIN RESTORE RECEIPTS DIRECTORY TRANSACTION COORDINATOR", "// END RESTORE RECEIPTS DIRECTORY TRANSACTION COORDINATOR"),
]
extracted = []
for start_marker, end_marker in blocks:
    start = source.index(start_marker) + len(start_marker)
    end = source.index(end_marker, start)
    block = source[start:end].strip()
    if not block:
        raise SystemExit(f"Empty production coordinator block: {start_marker}")
    extracted.append(block)

platform_import = "import Darwin" if sys.platform == "darwin" else "import Glibc"
pathlib.Path(sys.argv[2]).write_text(
    "import Foundation" + chr(10) + platform_import + chr(10)*2
    + (chr(10)*2).join(extracted) + chr(10),
    encoding="utf-8",
)
PY
FAILURES=0

compile_and_run() {
  local label="$1"
  local test_source="$2"
  local output="$3"

  echo
  echo "========== SWIFT HOST TEST: $label =========="
  if swiftc "$TEMP_DIR/Coordinators.swift" "$test_source" -o "$output"; then
    echo "COMPILE PASS: $label"
  else
    local status=$?
    echo "COMPILE FAIL: $label (exit $status)" >&2
    FAILURES=$((FAILURES + 1))
    return 0
  fi

  if "$output"; then
    echo "TEST PASS: $label"
  else
    local status=$?
    echo "TEST FAIL: $label (exit $status)" >&2
    FAILURES=$((FAILURES + 1))
  fi
}

compile_and_run "journal write coordinator" "$JOURNAL_TESTS" "$TEMP_DIR/restore-journal-tests"
compile_and_run "staged promotion coordinator" "$PROMOTION_TESTS" "$TEMP_DIR/restore-promotion-tests"
compile_and_run "held profile lock release" "$HELD_RELEASE_TESTS" "$TEMP_DIR/held-profile-lock-release-tests"
compile_and_run "held profile lock acquisition lifecycle" "$HELD_ACQUISITION_TESTS" "$TEMP_DIR/held-profile-lock-acquisition-tests"
compile_and_run "receipts directory transaction coordinator" "$RECEIPTS_TRANSACTION_TESTS" "$TEMP_DIR/receipts-directory-transaction-tests"

if [ "$FAILURES" -ne 0 ]; then
  echo "SWIFT HOST TESTS FAILED: $FAILURES compile/runtime failure(s)." >&2
  exit 1
fi

echo "ALL SWIFT HOST TESTS PASSED."
