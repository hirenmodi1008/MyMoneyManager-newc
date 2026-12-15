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
swiftc "$TEMP_DIR/Coordinators.swift" "$JOURNAL_TESTS" -o "$TEMP_DIR/restore-journal-tests"
"$TEMP_DIR/restore-journal-tests"
swiftc "$TEMP_DIR/Coordinators.swift" "$PROMOTION_TESTS" -o "$TEMP_DIR/restore-promotion-tests"
"$TEMP_DIR/restore-promotion-tests"

swiftc "$TEMP_DIR/Coordinators.swift" "$HELD_RELEASE_TESTS" -o "$TEMP_DIR/held-profile-lock-release-tests"
"$TEMP_DIR/held-profile-lock-release-tests"

swiftc "$TEMP_DIR/Coordinators.swift" "$HELD_ACQUISITION_TESTS" -o "$TEMP_DIR/held-profile-lock-acquisition-tests"
"$TEMP_DIR/held-profile-lock-acquisition-tests"
