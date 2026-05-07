#!/bin/bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DERIVED_DATA_PATH="$ROOT_DIR/.build/xcode"
APP_PATH="$DERIVED_DATA_PATH/Build/Products/Debug/GameOnMac.app"

echo "==> Building GameOnMac.app"
xcodebuild \
  -project "$ROOT_DIR/GameOnMac.xcodeproj" \
  -scheme GameOnMac \
  -configuration Debug \
  -destination "platform=macOS" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  build

echo "==> Opening $APP_PATH"
open "$APP_PATH"
