#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FLUTTER_VERSION="${FLUTTER_VERSION:-$(tr -d '[:space:]' < "$ROOT_DIR/.flutter-version")}"
SDK_ROOT="${FLUTTER_SDK_ROOT:-$HOME/.local/share/flutter}"
SDK_DIR="$SDK_ROOT/$FLUTTER_VERSION"

if ! command -v git >/dev/null 2>&1; then
  echo "Git is required to install Flutter." >&2
  exit 2
fi

mkdir -p "$SDK_ROOT"
if [ -x "$SDK_DIR/bin/flutter" ]; then
  CURRENT_VERSION="$("$SDK_DIR/bin/flutter" --version --machine | python3 -c 'import json,sys; print(json.load(sys.stdin)["frameworkVersion"])')"
  if [ "$CURRENT_VERSION" != "$FLUTTER_VERSION" ]; then
    echo "Existing SDK version $CURRENT_VERSION does not match requested $FLUTTER_VERSION." >&2
    exit 3
  fi
else
  if [ -e "$SDK_DIR" ]; then
    echo "SDK destination exists but is not a valid Flutter installation: $SDK_DIR" >&2
    exit 4
  fi
  git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$SDK_DIR"
fi

export PATH="$SDK_DIR/bin:$PATH"
flutter --version
dart --version
flutter doctor -v

echo
echo "Flutter SDK installed at: $SDK_DIR"
echo "Add this to your shell profile:"
echo "export PATH=\"$SDK_DIR/bin:\$PATH\""
echo
echo "Then run: ./scripts/verify_flutter.sh"
