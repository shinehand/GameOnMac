#!/bin/bash
# GPTK 설치 및 Wine 실행 환경 검증 스크립트
set -e

GPTK_APP="/Applications/Game Porting Toolkit.app"
WINE64="$GPTK_APP/Contents/Resources/wine/bin/wine64"
D3DMETAL="$GPTK_APP/Contents/Resources/wine/lib/external/D3DMetal.framework"

echo "=== GameOnMac Environment Check ==="
echo ""

# 1. macOS 버전
OS_VER=$(sw_vers -productVersion)
echo "macOS: $OS_VER"
if [[ $(echo "$OS_VER" | cut -d. -f1) -lt 14 ]]; then
    echo "  ⚠️  macOS 14.0+ required for D3DMetal"
else
    echo "  ✅ macOS version OK"
fi

# 2. CPU
CPU=$(sysctl -n machdep.cpu.brand_string)
echo "CPU: $CPU"
if echo "$CPU" | grep -q "Apple"; then
    echo "  ✅ Apple Silicon detected"
else
    echo "  ⚠️  Intel Mac — D3DMetal performance may be limited"
fi

# 3. GPTK
echo ""
echo "--- Game Porting Toolkit ---"
if [ -d "$GPTK_APP" ]; then
    echo "  ✅ GPTK App: $GPTK_APP"
else
    echo "  ❌ GPTK not installed"
    echo "     Install: arch -x86_64 /usr/local/bin/brew install --cask gcenx/wine/game-porting-toolkit"
    exit 1
fi

if [ -f "$WINE64" ]; then
    WINE_VER=$(DYLD_FALLBACK_LIBRARY_PATH="$GPTK_APP/Contents/Resources/wine/lib/external" "$WINE64" --version 2>/dev/null || echo "unknown")
    echo "  ✅ wine64: $WINE_VER"
else
    echo "  ❌ wine64 not found at $WINE64"
    exit 1
fi

if [ -d "$D3DMETAL" ]; then
    echo "  ✅ D3DMetal.framework present"
else
    echo "  ⚠️  D3DMetal.framework not found"
fi

# 4. winetricks
echo ""
echo "--- Tools ---"
if command -v winetricks &>/dev/null; then
    WT_VER=$(winetricks --version 2>/dev/null | head -1 || echo "unknown")
    echo "  ✅ winetricks: $WT_VER"
else
    echo "  ⚠️  winetricks not installed (optional)"
fi

# 5. DXVK 캐시
DXVK_CACHE="$HOME/Library/Application Support/GameOnMac/dxvk"
if [ -f "$DXVK_CACHE/dxvk-builtin.tar.gz" ]; then
    echo "  ✅ DXVK cache present"
else
    echo "  ℹ️  DXVK not cached (will download on first use)"
fi

# 6. x86 Homebrew
echo ""
echo "--- Homebrew ---"
if [ -f "/usr/local/bin/brew" ]; then
    X86_BREW_VER=$(/usr/local/bin/brew --version 2>/dev/null | head -1)
    echo "  ✅ x86_64 brew: $X86_BREW_VER"
else
    echo "  ❌ x86_64 Homebrew not found at /usr/local/bin/brew"
fi

# 7. 테스트 Wine prefix 실행
echo ""
echo "--- Wine Execution Test ---"
TEST_PREFIX=$(mktemp -d)
DYLD_FALLBACK_LIBRARY_PATH="$GPTK_APP/Contents/Resources/wine/lib/external" \
  WINEPREFIX="$TEST_PREFIX" \
  WINEDEBUG="-all" \
  WINEESYNC=1 \
  "$WINE64" wineboot --init 2>/dev/null &
sleep 5
if [ -d "$TEST_PREFIX/drive_c" ]; then
    echo "  ✅ Wine prefix creation: OK"
    rm -rf "$TEST_PREFIX"
else
    echo "  ⚠️  Wine prefix creation may have failed"
fi

echo ""
echo "=== All checks complete ==="
