import Foundation

/// 게임 실행 전 사전 검사 — 문제를 미리 감지합니다.
struct GamePreflightCheck {

    enum Issue: Identifiable {
        case bottleNotFound
        case bottleNotInitialized
        case executableNotFound(path: String)
        case gptkMissing
        case dxvkRecommended        // DX9 게임인데 DXVK 없음
        case lowDiskSpace(availableGB: Double)
        case architectureMismatch   // win32 게임 vs win64 bottle

        var id: String { title }

        var title: String {
            switch self {
            case .bottleNotFound:           return "Bottle Not Found"
            case .bottleNotInitialized:     return "Bottle Not Initialized"
            case .executableNotFound:       return "Executable Not Found"
            case .gptkMissing:              return "GPTK Not Installed"
            case .dxvkRecommended:          return "DXVK Recommended"
            case .lowDiskSpace:             return "Low Disk Space"
            case .architectureMismatch:     return "Architecture Mismatch"
            }
        }

        var message: String {
            switch self {
            case .bottleNotFound:
                return "The Wine bottle assigned to this game no longer exists. Reassign a bottle."
            case .bottleNotInitialized:
                return "The bottle's drive_c is missing. Re-create the bottle."
            case .executableNotFound(let path):
                return "Executable not found: \(path). Make sure the game is installed in the bottle."
            case .gptkMissing:
                return "Game Porting Toolkit is not installed. Install it to run Windows games."
            case .dxvkRecommended:
                return "This game may use DirectX 9/10. Install DXVK in the bottle for better compatibility."
            case .lowDiskSpace(let gb):
                return String(format: "Only %.1f GB free. Games need at least 2 GB to run properly.", gb)
            case .architectureMismatch:
                return "A 32-bit executable was detected but the bottle is configured for 64-bit."
            }
        }

        var severity: Severity {
            switch self {
            case .gptkMissing, .bottleNotFound, .bottleNotInitialized: return .error
            case .executableNotFound:   return .error
            case .dxvkRecommended, .architectureMismatch: return .warning
            case .lowDiskSpace:         return .warning
            }
        }

        enum Severity { case error, warning }
    }

    /// 게임 실행 전 모든 검사를 수행합니다.
    static func run(
        game: Game,
        bottle: WineBottle?,
        gptkPath: String?
    ) -> [Issue] {
        var issues: [Issue] = []

        // GPTK
        if gptkPath == nil {
            issues.append(.gptkMissing)
        }

        // Bottle
        guard let bottle else {
            issues.append(.bottleNotFound)
            return issues
        }

        let driveC = bottle.path.appendingPathComponent("drive_c")
        if !FileManager.default.fileExists(atPath: driveC.path) {
            issues.append(.bottleNotInitialized)
        }

        // 실행파일 존재 확인 (Z: 경로 → macOS 경로)
        let macPath = game.executablePath
            .replacingOccurrences(of: "Z:\\", with: "/")
            .replacingOccurrences(of: "Z:/", with: "/")
            .replacingOccurrences(of: "\\", with: "/")
        if macPath.hasPrefix("/"), !FileManager.default.fileExists(atPath: macPath) {
            issues.append(.executableNotFound(path: game.executablePath))
        }

        // 디스크 공간 (2GB 미만 경고)
        if let attrs = try? FileManager.default.attributesOfFileSystem(forPath: bottle.path.path),
           let free = attrs[.systemFreeSize] as? Int {
            let freeGB = Double(free) / 1_073_741_824
            if freeGB < 2.0 {
                issues.append(.lowDiskSpace(availableGB: freeGB))
            }
        }

        // DXVK 권장 검사 (exe 이름에 힌트가 있는 경우)
        let exeLower = game.executablePath.lowercased()
        let dx9Hints = ["d3d9", "dx9", "directx9"]
        let likelydx9 = dx9Hints.contains { exeLower.contains($0) }
        let dxvkInstalled = FileManager.default.fileExists(
            atPath: bottle.path.appendingPathComponent(
                "drive_c/windows/system32/d3d11.dll").path
        )
        if likelydx9 && !dxvkInstalled {
            issues.append(.dxvkRecommended)
        }

        return issues
    }
}
