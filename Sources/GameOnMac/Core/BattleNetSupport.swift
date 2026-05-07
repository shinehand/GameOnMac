import Foundation

enum BattleNetSupport {
    static let installerURLString =
        "https://downloader.battle.net/download/getInstallerForGame?os=win&gameProgram=BATTLENET_APP&version=Live"
    static let launcherRelativePath = "drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe"
    static let launcherWindowsPath = "C:\\Program Files (x86)\\Battle.net\\Battle.net Launcher.exe"
    static let updateAgentRelativePath = "drive_c/ProgramData/Battle.net/Agent/Agent.exe"
    static let diagnosticsRootRelativePath = "drive_c/ProgramData/Battle.net"

    struct InstalledGame {
        let name: String
        let executableWindowsPath: String
        let recommendedOptions: LaunchOptions
        let notes: String
    }

    static func isInstalled(in bottle: WineBottle) -> Bool {
        FileManager.default.fileExists(atPath: launcherURL(in: bottle).path)
    }

    static func launcherURL(in bottle: WineBottle) -> URL {
        bottle.path.appendingPathComponent(launcherRelativePath)
    }

    static func hasPartialUpdateAgentInstall(in bottle: WineBottle) -> Bool {
        let updateAgent = bottle.path.appendingPathComponent(updateAgentRelativePath)
        return FileManager.default.fileExists(atPath: updateAgent.path) && !isInstalled(in: bottle)
    }

    static func partialInstallDescription() -> String {
        "Battle.net Setup downloaded the Update Agent but stopped before installing the Battle.net launcher."
    }

    static func diabloIVInstallation(in bottle: WineBottle) -> InstalledGame? {
        let candidates = [
            "drive_c/Program Files (x86)/Diablo IV/Diablo IV Launcher.exe",
            "drive_c/Program Files (x86)/Diablo IV/Diablo IV.exe"
        ]

        for relativePath in candidates {
            let absolutePath = bottle.path.appendingPathComponent(relativePath)
            guard FileManager.default.fileExists(atPath: absolutePath.path) else { continue }

            return InstalledGame(
                name: "Diablo IV",
                executableWindowsPath: windowsPath(forRelativePath: relativePath),
                recommendedOptions: LaunchOptions(
                    showMetalHUD: false,
                    enableDXR: false,
                    enableAVX: true,
                    enableMetalFX: false,
                    disableESync: false
                ),
                notes: "Battle.net build. Recent Blizzard patches may still freeze or fail after launch."
            )
        }

        return nil
    }

    static func installationFailureDescription(in bottle: WineBottle) -> String? {
        let setupLogText = recentLogContents(
            under: bottle.path.appendingPathComponent("\(diagnosticsRootRelativePath)/Setup")
        )
        let agentLogText = recentLogContents(
            under: bottle.path.appendingPathComponent("\(diagnosticsRootRelativePath)/Agent")
        )
        let combinedText = [setupLogText, agentLogText]
            .compactMap { $0 }
            .joined(separator: "\n")

        if combinedText.contains("BLZBNTBTS0000005C") {
            return "Battle.net Setup reached the Update Agent stage, but the agent could not launch in this Wine environment (BLZBNTBTS0000005C)."
        }

        if combinedText.contains("Failed Caller authorization due to signature") {
            return "Battle.net Setup reached the Update Agent stage, but the Update Agent rejected the installer signature inside Wine. The Battle.net launcher was not installed."
        }

        if combinedText.contains("Agent init returned status code=401")
            && combinedText.contains("STATE_UPDATE_AGENT")
        {
            return "Battle.net Setup reached the Update Agent stage, but the agent failed authorization in this Wine environment (status code 401)."
        }

        if combinedText.contains("Failed to communicate with Agent after launch") {
            return "Battle.net Setup launched its Update Agent, but could not communicate with it long enough to finish installation."
        }

        if hasPartialUpdateAgentInstall(in: bottle) {
            return "\(partialInstallDescription()) The installer is currently failing at the Update Agent stage in this Wine environment."
        }

        return nil
    }

    private static func windowsPath(forRelativePath relativePath: String) -> String {
        let windowsRelativePath = relativePath
            .replacingOccurrences(of: "drive_c/", with: "")
            .replacingOccurrences(of: "/", with: "\\")
        return "C:\\\(windowsRelativePath)"
    }

    private static func recentLogContents(under root: URL, maxFiles: Int = 6) -> String? {
        let recentLogURLs = recentLogURLs(under: root, maxFiles: maxFiles)
        guard !recentLogURLs.isEmpty else {
            return nil
        }

        let contents = recentLogURLs.compactMap { try? String(contentsOf: $0, encoding: .utf8) }
        guard !contents.isEmpty else {
            return nil
        }

        return contents.joined(separator: "\n")
    }

    private static func recentLogURLs(under root: URL, maxFiles: Int) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var datedLogURLs: [(url: URL, modifiedAt: Date)] = []

        for case let fileURL as URL in enumerator {
            guard fileURL.pathExtension == "log" else { continue }

            let values = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey])
            guard values?.isRegularFile == true else { continue }

            let modifiedAt = values?.contentModificationDate ?? .distantPast
            datedLogURLs.append((url: fileURL, modifiedAt: modifiedAt))
        }

        return datedLogURLs
            .sorted { lhs, rhs in
                if lhs.modifiedAt == rhs.modifiedAt {
                    return lhs.url.path > rhs.url.path
                }
                return lhs.modifiedAt > rhs.modifiedAt
            }
            .prefix(maxFiles)
            .map(\.url)
    }
}
