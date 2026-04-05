# GameOnMac Work History

## 2026-04-02

- Created a full Swift Package scaffold for a macOS 14+ SwiftUI app at `Sources/GameOnMac`.
- Added models for `WineBottle`, `Game`, and `LaunchOptions`.
- Added observable core managers for GPTK detection, bottle persistence, game persistence, and process-based launching.
- Added SwiftUI views for onboarding, navigation, library grid, game cards, bottle management, and add-game flow.
- Added `Resources/.gitkeep` and verified the package path layout matches `Package.swift`.
- Verified source-level constraints: `@Observable` is used, `Combine` is not imported, and async entry points use async/await call sites.
- Did not run `swift build`, per task instruction.
