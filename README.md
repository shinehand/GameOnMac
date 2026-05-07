# GameOnMac

Mac에서 Windows 게임을 실행하는 네이티브 macOS 앱입니다.  
Apple의 **Game Porting Toolkit (GPTK)** 을 기반으로 Swift/SwiftUI로 개발됐습니다.

![macOS](https://img.shields.io/badge/macOS-14.0%2B-blue)
![Swift](https://img.shields.io/badge/Swift-5.9%2B-orange)
![License](https://img.shields.io/badge/license-MIT-green)

---

## 주요 기능

| 기능 | 설명 |
|------|------|
| 🎮 **게임 라이브러리** | Windows 게임 관리, 아트워크 자동 다운로드 |
| 🍾 **Wine Bottle 관리** | 게임별 독립 Wine prefix, headless 초기화 |
| 🚀 **GPTK 통합** | D3DMetal (DX11/DX12 → Metal 직접 변환) |
| 🔧 **DXVK 지원** | DX9/DX10/DX11 → Vulkan → Metal |
| 🎯 **Steam 연동** | 자동 설치, 게임 스캔, 라이브러리 임포트 |
| 📊 **호환성 DB** | 주요 게임별 등급(🏆🥇🥈🥉) 및 권장 설정 |
| 📋 **실행 로그** | wine64 출력 실시간 캡처 및 필터 |
| 🔔 **메뉴바** | 실행 중 게임 표시, 빠른 실행 |
| ✅ **사전 검사** | 실행 전 환경 자동 검증 |

---

## 요구사항

- **Mac**: Apple Silicon (M1/M2/M3) 필수
- **OS**: macOS Sonoma 14.0 이상
- **GPTK**: Game Porting Toolkit 설치 필요 (아래 참고)

---

## 설치

### 1. Game Porting Toolkit 설치

```bash
# x86_64 Homebrew 설치 (없는 경우)
arch -x86_64 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# GPTK 3.0 설치 (프리빌트)
arch -x86_64 /usr/local/bin/brew tap gcenx/wine
arch -x86_64 /usr/local/bin/brew install --cask gcenx/wine/game-porting-toolkit
```

### 2. 앱 빌드

```bash
git clone https://github.com/shinehand/GameOnMac.git
cd GameOnMac
bash scripts/run_debug_app.sh
```

또는 Xcode에서:
```bash
xed GameOnMac.xcodeproj
```

`swift build`는 컴파일 확인용으로는 유효하지만, SwiftUI macOS 앱을 정상적인 `.app` 번들 형태로 실행하지는 못합니다. 로컬 실행은 `bash scripts/run_debug_app.sh` 또는 Xcode 실행을 권장합니다.

### 3. 환경 검증

```bash
bash scripts/verify_gptk.sh
```

Battle.net 설치 경로까지 실제로 점검하려면:

```bash
bash scripts/verify_battlenet_installer.sh
```

---

## 사용법

1. **Bottle 생성** — Bottles 탭 → + → 이름 입력 → Create
2. **런처 설치** — 툴바 "Install Battle.net" 또는 "Install Steam" → Bottle 선택 → Install
3. **게임 추가** — Library → Add Game, Import from Steam, 또는 Bottle 상세에서 감지된 게임 추가
4. **게임 실행** — 게임 카드의 Play 버튼

---

## 기술 스택

```
Swift 5.9+ / SwiftUI
├── GPTK 1.1 (wine-7.7)
│   ├── D3DMetal.framework  ← DX11/DX12 → Metal
│   └── wine64              ← Windows API → POSIX
├── DXVK 1.10.3-macOS       ← DX9/DX10/DX11 → Vulkan → Metal
└── winetricks              ← Wine DLL/font 설치 도우미
```

---

## 그래픽 파이프라인

```
Windows 게임
    ↓
wine64 (Win32 API → POSIX)
    ↓
┌─────────────────────────────────┐
│  DX11/DX12 → D3DMetal → Metal  │  (기본, Apple 공식)
│  DX9/DX10  → DXVK → MoltenVK  │  (DXVK 설치 시)
│               → Metal           │
└─────────────────────────────────┘
    ↓
Apple Silicon GPU
```

---

## DMG 빌드

```bash
bash scripts/build_dmg.sh
```

코드 서명이 있는 경우:
```bash
DEVELOPMENT_TEAM="XXXXXXXXXX" \
NOTARIZE_APPLE_ID="your@email.com" \
NOTARIZE_APP_PASSWORD="xxxx-xxxx-xxxx-xxxx" \
bash scripts/build_dmg.sh
```

---

## 프로젝트 구조

```
Sources/GameOnMac/
├── App/
│   ├── GameOnMacApp.swift      앱 진입점, Scene 구성
│   └── MenuBarExtra.swift      메뉴바 아이템
├── Core/
│   ├── GPTKManager.swift       GPTK 감지
│   ├── WineBottleManager.swift Bottle CRUD
│   ├── GameLauncher.swift      wine64 실행
│   ├── GameLibrary.swift       게임 목록 관리
│   ├── SteamInstaller.swift    Steam 자동 설치
│   ├── SteamGameScanner.swift  ACF 파싱
│   ├── DXVKInstaller.swift     DXVK 관리
│   ├── ArtworkManager.swift    Steam CDN 아트워크
│   ├── GameLogManager.swift    실행 로그 캡처
│   ├── GamePreflightCheck.swift 실행 전 검사
│   ├── CompatibilityDB.swift   내장 호환성 DB
│   ├── RemoteCompatibilitySync.swift 원격 동기화
│   └── UpdateChecker.swift     업데이트 확인
├── Models/
│   ├── Game.swift
│   ├── WineBottle.swift
│   └── LaunchOptions.swift
└── Views/ (13개 뷰)
```

---

## 호환성 DB

주요 게임 등급:

| 게임 | 등급 | 비고 |
|------|------|------|
| Elden Ring | 🏆 Platinum | 완벽 동작 |
| The Witcher 3 | 🏆 Platinum | 완벽 동작 |
| Hollow Knight | 🏆 Platinum | 완벽 동작 |
| Cyberpunk 2077 | 🥇 Gold | DX12, AVX+MetalFX 권장 |
| GTA V | 🥇 Gold | DX11, ESync 비활성화 |
| Starfield | 🥉 Bronze | 낮은 설정만 가능 |

---

## Contributing

PR과 이슈 환영합니다!  
특히 게임 호환성 데이터(`Sources/GameOnMac/Core/CompatibilityDB.swift`) 기여를 환영합니다.

---

## License

MIT License — © 2025 GameOnMac Contributors
