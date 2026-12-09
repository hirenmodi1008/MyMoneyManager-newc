#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT_DIR/scripts/ci_check_runner.sh"
TRACE="$(mktemp)"
trap 'rm -f "$TRACE"' EXIT
CI_CHECK_FAILURES=0
fail_first() { echo first >> "$TRACE"; return 7; }
pass_second() { echo second >> "$TRACE"; return 0; }
fail_third() { echo third >> "$TRACE"; return 9; }
ci_run_check "injected first failure" fail_first
ci_run_check "independent passing check" pass_second
ci_run_check "injected third failure" fail_third
EXPECTED=$'first\nsecond\nthird'
ACTUAL="$(cat "$TRACE")"
if [ "$ACTUAL" != "$EXPECTED" ]; then
  echo "FAIL: later independent checks did not all execute." >&2
  exit 1
fi
if [ "$CI_CHECK_FAILURES" -ne 1 ]; then
  echo "FAIL: failure state was not retained." >&2
  exit 1
fi
echo "PASS: failure aggregation continues and retains failure state."
