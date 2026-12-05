#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TEST_DIR="$ROOT/tools/native_inspector_host_tests"
OUT="${TMPDIR:-/tmp}/mmm_restore_fs_inspector_core_test"
"${CXX:-g++}" -std=c++17 -Wall -Wextra -Werror -O2 \
  "$TEST_DIR/restore_fs_inspector_core_test.cpp" -o "$OUT"
"$OUT"
rm -f "$OUT"
