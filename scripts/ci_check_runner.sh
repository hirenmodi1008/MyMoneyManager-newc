#!/usr/bin/env bash
# Shared strict-shell-safe CI check aggregator.
# A failed check is recorded, but does not prevent later independent checks.
ci_run_check() {
  local label="$1"
  shift
  echo
  echo "========== CHECK: $label =========="
  local status=0
  if "$@"; then
    echo "PASS: $label"
  else
    status=$?
    echo "FAIL: $label (exit $status)"
    CI_CHECK_FAILURES=1
  fi
  return 0
}
