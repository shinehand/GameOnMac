import Foundation

enum RuntimePaths {
    private static let fileManager = FileManager.default

    private static let knownGPTKRoots = [
        "/Applications/Game Porting Toolkit.app/Contents/Resources/wine",
        "/usr/local/opt/game-porting-toolkit",
        "/opt/homebrew/opt/game-porting-toolkit"
    ]

    private static let fallbackWine64Paths = [
        "/usr/local/bin/wine64",
        "/opt/homebrew/bin/wine64"
    ]

    private static let fallbackWinetricksPaths = [
        "/usr/local/bin/winetricks",
        "/opt/homebrew/bin/winetricks"
    ]

    private static let fallbackNTLMAuthPaths = [
        "/usr/local/bin/ntlm_auth",
        "/opt/homebrew/bin/ntlm_auth",
        "/opt/local/bin/ntlm_auth"
    ]

    static func resolvedGPTKWineRoot(explicitPath: String? = nil) -> String? {
        let candidates = candidateRoots(explicitPath: explicitPath) + knownGPTKRoots

        for candidate in candidates {
            let normalized = normalizeWineRoot(candidate)
            let wine64 = URL(fileURLWithPath: normalized).appendingPathComponent("bin/wine64").path
            if fileManager.isExecutableFile(atPath: wine64) {
                return normalized
            }
        }

        return nil
    }

    static func resolvedWine64Path(explicitGPTKPath: String? = nil) -> String? {
        if let executable = bundledExecutablePath(named: "wine64", explicitGPTKPath: explicitGPTKPath) {
            return executable
        }

        for path in fallbackWine64Paths where fileManager.isExecutableFile(atPath: path) {
            return path
        }

        return pathFromEnvironment(named: "wine64")
    }

    static func resolvedGPTKExternalLibPath(explicitGPTKPath: String? = nil) -> String? {
        guard let gptkRoot = resolvedGPTKWineRoot(explicitPath: explicitGPTKPath) else {
            return nil
        }

        let external = URL(fileURLWithPath: gptkRoot).appendingPathComponent("lib/external").path
        guard fileManager.fileExists(atPath: external) else {
            return nil
        }
        return external
    }

    static func resolvedWinetricksPath() -> String? {
        for path in fallbackWinetricksPaths where fileManager.isExecutableFile(atPath: path) {
            return path
        }

        return pathFromEnvironment(named: "winetricks")
    }

    static func resolvedNTLMAuthPath() -> String? {
        for path in fallbackNTLMAuthPaths where fileManager.isExecutableFile(atPath: path) {
            return path
        }

        return pathFromEnvironment(named: "ntlm_auth")
    }

    static func resolvedWineserverPath(explicitGPTKPath: String? = nil) -> String? {
        if let executable = bundledExecutablePath(named: "wineserver", explicitGPTKPath: explicitGPTKPath) {
            return executable
        }

        return pathFromEnvironment(named: "wineserver")
    }

    private static func candidateRoots(explicitPath: String?) -> [String] {
        guard let explicitPath else { return [] }

        return [
            explicitPath,
            URL(fileURLWithPath: explicitPath).deletingLastPathComponent().path,
            URL(fileURLWithPath: explicitPath).deletingLastPathComponent().deletingLastPathComponent().path
        ]
    }

    private static func normalizeWineRoot(_ path: String) -> String {
        let url = URL(fileURLWithPath: path)
        if url.lastPathComponent == "wine" {
            return url.path
        }

        let bundledWineRoot = url.appendingPathComponent("Contents/Resources/wine")
        if fileManager.fileExists(atPath: bundledWineRoot.path) {
            return bundledWineRoot.path
        }

        return url.path
    }

    private static func bundledExecutablePath(named executableName: String, explicitGPTKPath: String?) -> String? {
        guard let gptkRoot = resolvedGPTKWineRoot(explicitPath: explicitGPTKPath) else {
            return nil
        }

        let executable = URL(fileURLWithPath: gptkRoot)
            .appendingPathComponent("bin/\(executableName)")
            .path
        guard fileManager.isExecutableFile(atPath: executable) else {
            return nil
        }
        return executable
    }

    private static func pathFromEnvironment(named executableName: String) -> String? {
        let pathEntries = (ProcessInfo.processInfo.environment["PATH"] ?? "")
            .split(separator: ":")
            .map(String.init)

        for entry in pathEntries {
            let candidate = URL(fileURLWithPath: entry).appendingPathComponent(executableName).path
            if fileManager.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }

        return nil
    }
}
