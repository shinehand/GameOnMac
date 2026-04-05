#!/bin/bash
# GameOnMac DMG 빌드 및 패키징 스크립트
# 사용법: bash scripts/build_dmg.sh

set -e

PROJECT="GameOnMac.xcodeproj"
SCHEME="GameOnMac"
VERSION="0.1.0"
DMG_NAME="GameOnMac-$VERSION"
BUILD_DIR="$(pwd)/.build/release_app"

echo "=== GameOnMac DMG Builder ==="
echo "Version: $VERSION"
echo ""

# 1. Release 빌드
echo "Building Release..."
xcodebuild -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination "platform=macOS" \
  CONFIGURATION_BUILD_DIR="$BUILD_DIR" \
  build 2>&1 | grep -E "(error:|BUILD SUCCEEDED|BUILD FAILED)"

APP_PATH="$BUILD_DIR/GameOnMac.app"
if [ ! -d "$APP_PATH" ]; then
  echo "❌ Build failed — app not found at $APP_PATH"
  exit 1
fi
echo "✅ Build succeeded: $APP_PATH"

# 2. 코드 서명 (Developer ID가 있는 경우)
TEAM_ID="${DEVELOPMENT_TEAM:-}"
if [ -n "$TEAM_ID" ]; then
  echo "Signing with Team ID: $TEAM_ID"
  codesign --deep --force --options runtime \
    --entitlements GameOnMac.entitlements \
    --sign "Developer ID Application" \
    "$APP_PATH"
  echo "✅ Code signed"
else
  echo "ℹ️  No DEVELOPMENT_TEAM set — skipping code signing (ad-hoc)"
  codesign --deep --force --sign - "$APP_PATH"
fi

# 3. DMG 생성
echo ""
echo "Creating DMG..."
DMG_TMP="$(pwd)/.build/${DMG_NAME}_tmp.dmg"
DMG_FINAL="$(pwd)/${DMG_NAME}.dmg"

# 임시 DMG 생성 (쓰기 가능)
hdiutil create -size 200m -fs HFS+ -volname "GameOnMac" "$DMG_TMP" -ov -quiet

# 마운트
MOUNT_POINT=$(hdiutil attach "$DMG_TMP" -readwrite -noverify -quiet | tail -1 | awk '{print $NF}')

# 앱 복사
cp -R "$APP_PATH" "$MOUNT_POINT/"

# Applications 심볼릭 링크
ln -s /Applications "$MOUNT_POINT/Applications"

# 배경 이미지 폴더 (선택)
mkdir -p "$MOUNT_POINT/.background"

# 언마운트
hdiutil detach "$MOUNT_POINT" -quiet

# 압축 DMG로 변환
hdiutil convert "$DMG_TMP" -format UDZO -imagekey zlib-level=9 -o "$DMG_FINAL" -quiet
rm "$DMG_TMP"

echo "✅ DMG created: $DMG_FINAL"
echo "   Size: $(du -sh "$DMG_FINAL" | cut -f1)"

# 4. Notarization (Team ID가 있는 경우)
if [ -n "$TEAM_ID" ] && [ -n "$NOTARIZE_APPLE_ID" ]; then
  echo ""
  echo "Notarizing..."
  xcrun notarytool submit "$DMG_FINAL" \
    --apple-id "$NOTARIZE_APPLE_ID" \
    --team-id "$TEAM_ID" \
    --password "$NOTARIZE_APP_PASSWORD" \
    --wait

  xcrun stapler staple "$DMG_FINAL"
  echo "✅ Notarization complete"
else
  echo "ℹ️  Skipping notarization (set DEVELOPMENT_TEAM, NOTARIZE_APPLE_ID, NOTARIZE_APP_PASSWORD)"
fi

echo ""
echo "=== Done: $DMG_FINAL ==="
