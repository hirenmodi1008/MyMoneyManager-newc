#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT

export NATIVE_COMPILE_LOG="$TEMP_DIR/compile.log"
export NATIVE_EXECUTION_LOG="$TEMP_DIR/execution.log"
: > "$NATIVE_COMPILE_LOG"
: > "$NATIVE_EXECUTION_LOG"

FAKE_CXX="$TEMP_DIR/fake-cxx"
cat > "$FAKE_CXX" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
output=""
source_file=""
previous=""
for argument in "$@"; do
  if [ "$previous" = "-o" ]; then
    output="$argument"
  fi
  case "$argument" in
    *.cpp) source_file="$(basename "$argument")" ;;
  esac
  previous="$argument"
done
printf '%s\n' "$source_file" >> "$NATIVE_COMPILE_LOG"
if [ "$source_file" = "restore_fault_injection_core_test.cpp" ]; then
  echo "injected compiler failure" >&2
  exit 41
fi
run_status=0
if [ "$source_file" = "restore_receipts_tree_inspection_core_test.cpp" ]; then
  run_status=23
fi
cat > "$output" <<RUNNER
#!/usr/bin/env bash
echo "$source_file" >> "$NATIVE_EXECUTION_LOG"
exit $run_status
RUNNER
chmod +x "$output"
FAKE
chmod +x "$FAKE_CXX"

set +e
CXX="$FAKE_CXX" bash "$ROOT_DIR/tools/native_inspector_host_tests/run_host_tests.sh" \
  > "$TEMP_DIR/output.log" 2>&1
runner_status=$?
set -e

if [ "$runner_status" -eq 0 ]; then
  echo "FAIL: native runner hid injected compile/runtime failures." >&2
  cat "$TEMP_DIR/output.log"
  exit 1
fi

expected_compiles=7
actual_compiles="$(wc -l < "$NATIVE_COMPILE_LOG" | tr -d ' ')"
if [ "$actual_compiles" -ne "$expected_compiles" ]; then
  echo "FAIL: expected $expected_compiles compile attempts, saw $actual_compiles." >&2
  cat "$TEMP_DIR/output.log"
  exit 1
fi

expected_executions=6
actual_executions="$(wc -l < "$NATIVE_EXECUTION_LOG" | tr -d ' ')"
if [ "$actual_executions" -ne "$expected_executions" ]; then
  echo "FAIL: expected $expected_executions executable test attempts, saw $actual_executions." >&2
  cat "$TEMP_DIR/output.log"
  exit 1
fi

grep -q "COMPILE FAIL: fault injection core" "$TEMP_DIR/output.log"
grep -q "TEST FAIL: receipt tree inspection" "$TEMP_DIR/output.log"
grep -q "NATIVE HOST TESTS FAILED: 2 compile/runtime failure(s)." "$TEMP_DIR/output.log"

echo "PASS: native host runner continues all independent compile and test attempts, then fails overall."
