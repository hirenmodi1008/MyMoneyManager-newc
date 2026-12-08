#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SOURCE="$ROOT_DIR/ios/Runner/AppDelegate.swift"
TESTS="$ROOT_DIR/tools/ios_journal_host_tests/RestoreJournalWriteCoordinatorTests.swift"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT
python3 - "$SOURCE" "$TEMP_DIR/Coordinator.swift" <<'PY'
import pathlib
import sys
source = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
start_marker = "// BEGIN RESTORE JOURNAL WRITE COORDINATOR"
end_marker = "// END RESTORE JOURNAL WRITE COORDINATOR"
start = source.index(start_marker) + len(start_marker)
end = source.index(end_marker, start)
coordinator = source[start:end].strip()
if "struct RestoreDurableJournalWriteCoordinator" not in coordinator:
    raise SystemExit("Production coordinator declaration was not extracted")
platform_import = "import Darwin" if sys.platform == "darwin" else "import Glibc"
pathlib.Path(sys.argv[2]).write_text(
    "import Foundation" + chr(10) + platform_import + chr(10)*2 + coordinator + chr(10),
    encoding="utf-8",
)
PY
swiftc "$TEMP_DIR/Coordinator.swift" "$TESTS" -o "$TEMP_DIR/restore-journal-tests"
"$TEMP_DIR/restore-journal-tests"
