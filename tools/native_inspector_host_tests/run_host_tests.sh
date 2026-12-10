#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TEST_DIR="$ROOT/tools/native_inspector_host_tests"
OUT_DIR="${TMPDIR:-/tmp}"
INSPECTOR_OUT="$OUT_DIR/mmm_restore_fs_inspector_core_test"
FAULT_OUT="$OUT_DIR/mmm_restore_fault_injection_core_test"
RECEIPTS_OUT="$OUT_DIR/mmm_restore_receipts_directory_transaction_core_test"

"${CXX:-g++}" -std=c++17 -Wall -Wextra -Werror -O2 \
  "$TEST_DIR/restore_fs_inspector_core_test.cpp" -o "$INSPECTOR_OUT"
"$INSPECTOR_OUT"

"${CXX:-g++}" -std=c++17 -Wall -Wextra -Werror -O2 \
  "$TEST_DIR/restore_fault_injection_core_test.cpp" -o "$FAULT_OUT"
"$FAULT_OUT"

"${CXX:-g++}" -std=c++17 -Wall -Wextra -Werror -O2 \
  "$TEST_DIR/restore_receipts_directory_transaction_core_test.cpp" -o "$RECEIPTS_OUT"

ENTRY_OUT="$OUT_DIR/mmm_restore_receipts_entry_inspection_core_test"
"${CXX:-g++}" -std=c++17 -Wall -Wextra -Werror -O2 "$TEST_DIR/restore_receipts_entry_inspection_core_test.cpp" -o "$ENTRY_OUT"

TREE_OUT="$OUT_DIR/mmm_restore_receipts_tree_inspection_core_test"
"${CXX:-g++}" -std=c++17 -Wall -Wextra -Werror -O2 "$TEST_DIR/restore_receipts_tree_inspection_core_test.cpp" -o "$TREE_OUT"
"$TREE_OUT"
"$ENTRY_OUT"
"$RECEIPTS_OUT"

CONCURRENCY_OUT="$OUT_DIR/mmm_restore_journal_concurrency_test"
"${CXX:-g++}" -std=c++17 -Wall -Wextra -Werror -O2 "$TEST_DIR/restore_journal_concurrency_test.cpp" -o "$CONCURRENCY_OUT"
"$CONCURRENCY_OUT"

rm -f "$INSPECTOR_OUT" "$FAULT_OUT" "$RECEIPTS_OUT" "$ENTRY_OUT" "$TREE_OUT" "$CONCURRENCY_OUT"
