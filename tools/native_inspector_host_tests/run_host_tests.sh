#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TEST_DIR="$ROOT/tools/native_inspector_host_tests"
OUT_DIR="${TMPDIR:-/tmp}"
CXX_BIN="${CXX:-g++}"
FAILURES=0

INSPECTOR_OUT="$OUT_DIR/mmm_restore_fs_inspector_core_test"
FAULT_OUT="$OUT_DIR/mmm_restore_fault_injection_core_test"
RECEIPTS_OUT="$OUT_DIR/mmm_restore_receipts_directory_transaction_core_test"
ENTRY_OUT="$OUT_DIR/mmm_restore_receipts_entry_inspection_core_test"
TREE_OUT="$OUT_DIR/mmm_restore_receipts_tree_inspection_core_test"
CONCURRENCY_OUT="$OUT_DIR/mmm_restore_journal_concurrency_test"
LOCK_IDENTITY_OUT="$OUT_DIR/mmm_restore_lock_identity_core_test"
EVIDENCE_OUT="$OUT_DIR/mmm_restore_receipts_inspection_evidence_core_test"
RENAME_OUT="$OUT_DIR/mmm_restore_rename_no_replace_core_test"
RENAME_PREFLIGHT_OUT="$OUT_DIR/mmm_restore_receipts_rename_preflight_core_test"

cleanup() {
  rm -f "$INSPECTOR_OUT" "$FAULT_OUT" "$RECEIPTS_OUT" \
    "$ENTRY_OUT" "$TREE_OUT" "$CONCURRENCY_OUT" "$LOCK_IDENTITY_OUT" \
    "$EVIDENCE_OUT" "$RENAME_OUT" "$RENAME_PREFLIGHT_OUT"
}
trap cleanup EXIT

compile_and_run() {
  local label="$1"
  local source="$2"
  local output="$3"

  rm -f "$output"
  echo
  echo "========== NATIVE TEST: $label =========="
  if "$CXX_BIN" -std=c++17 -Wall -Wextra -Werror -O2 \
      -I "$ROOT/android/app/src/main/cpp" \
      "$TEST_DIR/$source" -o "$output"; then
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

compile_and_run "filesystem inspector" \
  "restore_fs_inspector_core_test.cpp" "$INSPECTOR_OUT"
compile_and_run "fault injection core" \
  "restore_fault_injection_core_test.cpp" "$FAULT_OUT"
compile_and_run "receipt directory transaction" \
  "restore_receipts_directory_transaction_core_test.cpp" "$RECEIPTS_OUT"
compile_and_run "receipt entry inspection" \
  "restore_receipts_entry_inspection_core_test.cpp" "$ENTRY_OUT"
compile_and_run "receipt tree inspection" \
  "restore_receipts_tree_inspection_core_test.cpp" "$TREE_OUT"
compile_and_run "journal concurrency" \
  "restore_journal_concurrency_test.cpp" "$CONCURRENCY_OUT"
compile_and_run "held lock identity" \
  "restore_lock_identity_core_test.cpp" "$LOCK_IDENTITY_OUT"
compile_and_run "C/O/S JNI inspection evidence decoder" \
  "restore_receipts_inspection_evidence_core_test.cpp" "$EVIDENCE_OUT"
compile_and_run "atomic no-replace rename contract" \
  "restore_rename_no_replace_core_test.cpp" "$RENAME_OUT"

compile_and_run "receipts rename preflight identity contract" \
  "restore_receipts_rename_preflight_core_test.cpp" "$RENAME_PREFLIGHT_OUT"

echo
if [ "$FAILURES" -ne 0 ]; then
  echo "NATIVE HOST TESTS FAILED: $FAILURES compile/runtime failure(s)." >&2
  exit 1
fi

echo "ALL NATIVE HOST TESTS PASSED."
