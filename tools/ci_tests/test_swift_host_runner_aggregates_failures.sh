#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT

export SWIFT_COMPILE_LOG="$TEMP_DIR/compile.log"
export SWIFT_EXECUTION_LOG="$TEMP_DIR/execution.log"
: > "$SWIFT_COMPILE_LOG"
: > "$SWIFT_EXECUTION_LOG"

FAKE_SWIFTC="$TEMP_DIR/swiftc"
cat > "$FAKE_SWIFTC" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
output=""
test_source=""
previous=""
for argument in "$@"; do
  if [ "$previous" = "-o" ]; then
    output="$argument"
  fi
  case "$argument" in
    *Tests.swift) test_source="$(basename "$argument")" ;;
  esac
  previous="$argument"
done
printf '%s\n' "$test_source" >> "$SWIFT_COMPILE_LOG"
if [ "$test_source" = "RestoreStagedPromotionCoordinatorTests.swift" ]; then
  echo "injected Swift compiler failure" >&2
  exit 41
fi
run_status=0
if [ "$test_source" = "RestoreJournalWriteCoordinatorTests.swift" ]; then
  run_status=23
fi
cat > "$output" <<RUNNER
#!/usr/bin/env bash
echo "$test_source" >> "$SWIFT_EXECUTION_LOG"
exit $run_status
RUNNER
chmod +x "$output"
FAKE
chmod +x "$FAKE_SWIFTC"

set +e
PATH="$TEMP_DIR:$PATH" bash "$ROOT_DIR/tools/ios_journal_host_tests/run_host_tests.sh" \
  > "$TEMP_DIR/output.log" 2>&1
runner_status=$?
set -e

if [ "$runner_status" -eq 0 ]; then
  echo "FAIL: Swift host runner hid injected compile/runtime failures." >&2
  cat "$TEMP_DIR/output.log"
  exit 1
fi

actual_compiles="$(wc -l < "$SWIFT_COMPILE_LOG" | tr -d ' ')"
if [ "$actual_compiles" -ne 4 ]; then
  echo "FAIL: expected 4 Swift compile attempts, saw $actual_compiles." >&2
  cat "$TEMP_DIR/output.log"
  exit 1
fi

actual_executions="$(wc -l < "$SWIFT_EXECUTION_LOG" | tr -d ' ')"
if [ "$actual_executions" -ne 3 ]; then
  echo "FAIL: expected 3 Swift test executable attempts, saw $actual_executions." >&2
  cat "$TEMP_DIR/output.log"
  exit 1
fi

grep -q "COMPILE FAIL: staged promotion coordinator" "$TEMP_DIR/output.log"
grep -q "TEST FAIL: journal write coordinator" "$TEMP_DIR/output.log"
grep -q "SWIFT HOST TESTS FAILED: 2 compile/runtime failure(s)." "$TEMP_DIR/output.log"

echo "PASS: Swift host runner continues independent compile and test attempts, then fails overall."
