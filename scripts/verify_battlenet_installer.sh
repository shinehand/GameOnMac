#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT_BIN="${TMPDIR:-/tmp}/verify-battlenet-installer"

swiftc -parse-as-library \
  "$ROOT_DIR/scripts/verify_battlenet_installer.swift" \
  "$ROOT_DIR/Sources/GameOnMac/Core/BattleNetInstaller.swift" \
  "$ROOT_DIR/Sources/GameOnMac/Core/BattleNetSupport.swift" \
  "$ROOT_DIR/Sources/GameOnMac/Core/BottleValidation.swift" \
  "$ROOT_DIR/Sources/GameOnMac/Core/RuntimePaths.swift" \
  "$ROOT_DIR/Sources/GameOnMac/Core/WineBottleManager.swift" \
  "$ROOT_DIR/Sources/GameOnMac/Models/WineBottle.swift" \
  "$ROOT_DIR/Sources/GameOnMac/Models/LaunchOptions.swift" \
  "$ROOT_DIR/Sources/GameOnMac/Models/Game.swift" \
  -o "$OUTPUT_BIN"

"$OUTPUT_BIN"
