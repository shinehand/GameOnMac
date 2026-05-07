import Foundation

enum SteamSupport {
    static let windowsSteamPath = "C:\\Program Files (x86)\\Steam\\steam.exe"

    private static let installRelativePath = "drive_c/Program Files (x86)/Steam"
    private static let legacyPackageURL = "http://web.archive.org/web/20250306194830if_/media.steampowered.com/client"
    private static let repairArguments = [
        "-forcesteamupdate",
        "-forcepackagedownload",
        "-overridepackageurl",
        legacyPackageURL,
        "-exitsteam"
    ]
    private static let compatibilityLaunchArguments = [
        "-noverifyfiles",
        "-nobootstrapupdate",
        "-skipinitialbootstrap",
        "-norepairfiles",
        "-overridepackageurl"
    ]
    private static let compatibilityConfig = """
    BootStrapperInhibitAll=enable
    BootStrapperForceSelfUpdate=disable
    """

    static func isInstalled(in bottle: WineBottle) -> Bool {
        FileManager.default.fileExists(atPath: steamExecutableURL(in: bottle).path)
    }

    static func installationDirectory(in bottle: WineBottle) -> URL {
        bottle.path.appendingPathComponent(installRelativePath, isDirectory: true)
    }

    static func steamExecutableURL(in bottle: WineBottle) -> URL {
        installationDirectory(in: bottle).appendingPathComponent("Steam.exe")
    }

    static func compatibilityStatus(in bottle: WineBottle) -> String {
        if needsCompatibilityRepair(in: bottle) {
            return "Steam compatibility repair is recommended before launch."
        }

        return "Steam launches with a pinned client build to avoid known webhelper crashes."
    }

    static func diagnosticMessage(in bottle: WineBottle) -> String? {
        if let runtimeMessage = runtimeRequirementMessage() {
            return runtimeMessage
        }

        if needsCompatibilityRepair(in: bottle) {
            return "Steam detected a recent webhelper crash. Repairing will roll back to a known-compatible client build and pin updates."
        }

        return nil
    }

    static func runtimeRequirementMessage() -> String? {
        guard RuntimePaths.resolvedNTLMAuthPath() == nil else {
            return nil
        }

        return "Steam login may fail because `ntlm_auth` is missing. Install the Samba/Winbind helper, for example `brew install samba`, so Wine can provide NTLM authentication."
    }

    static func needsCompatibilityRepair(in bottle: WineBottle) -> Bool {
        guard isInstalled(in: bottle) else {
            return false
        }

        if !hasCompatibilityConfig(in: bottle) {
            return true
        }

        let recentLog = readLog(named: "webhelper.txt", in: bottle)
        let recentStartCounts = recentLog
            .components(separatedBy: .newlines)
            .suffix(30)
            .compactMap { line -> Int? in
                guard let range = line.range(of: "startcount=") else {
                    return nil
                }

                let suffix = line[range.upperBound...]
                let digits = suffix.prefix { $0.isNumber }
                return Int(digits)
            }

        if recentStartCounts.count >= 2, let maxStartCount = recentStartCounts.max(), maxStartCount > 0 {
            return true
        }

        let consoleLog = readLog(named: "console_log.txt", in: bottle)
        if consoleLog.contains("Failed creating offscreen shared JS context") {
            return true
        }

        return false
    }

    static func prepareForLaunch(
        in bottle: WineBottle,
        explicitGPTKPath: String? = nil
    ) async throws {
        try ensureSteamInstalled(in: bottle)
        try writeCompatibilityConfig(in: bottle)
        try clearCrashMarker(in: bottle)

        if needsCompatibilityRepair(in: bottle) {
            try await repairCompatibility(in: bottle, explicitGPTKPath: explicitGPTKPath)
        }
    }

    static func repairCompatibility(
        in bottle: WineBottle,
        explicitGPTKPath: String? = nil
    ) async throws {
        try ensureSteamInstalled(in: bottle)

        try await stopProcesses(in: bottle, explicitGPTKPath: explicitGPTKPath)
        try clearTransientSteamState(in: bottle)
        _ = try await runSteam(
            in: bottle,
            arguments: repairArguments,
            explicitGPTKPath: explicitGPTKPath,
            allowBootstrapCompletionExit: true
        )
        try writeCompatibilityConfig(in: bottle)
        try clearCrashMarker(in: bottle)
        try await stopProcesses(in: bottle, explicitGPTKPath: explicitGPTKPath)
    }

    static func launchProcess(
        in bottle: WineBottle,
        explicitGPTKPath: String? = nil
    ) throws -> Process {
        try ensureSteamInstalled(in: bottle)

        guard let wine64Path = RuntimePaths.resolvedWine64Path(explicitGPTKPath: explicitGPTKPath) else {
            throw NSError(
                domain: "SteamSupport",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Unable to locate wine64."]
            )
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: wine64Path)
        process.currentDirectoryURL = bottle.path
        process.arguments = [windowsSteamPath] + compatibilityLaunchArguments
        process.environment = wineEnvironment(for: bottle, explicitGPTKPath: explicitGPTKPath)
        return process
    }

    private static func ensureSteamInstalled(in bottle: WineBottle) throws {
        guard isInstalled(in: bottle) else {
            throw NSError(
                domain: "SteamSupport",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Steam is not installed in this bottle."]
            )
        }
    }

    private static func runSteam(
        in bottle: WineBottle,
        arguments: [String],
        explicitGPTKPath: String?,
        allowBootstrapCompletionExit: Bool = false
    ) async throws -> ProcessResult {
        guard let wine64Path = RuntimePaths.resolvedWine64Path(explicitGPTKPath: explicitGPTKPath) else {
            throw NSError(
                domain: "SteamSupport",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Unable to locate wine64."]
            )
        }

        do {
            return try await AsyncProcessRunner.run(
                executablePath: wine64Path,
                arguments: [windowsSteamPath] + arguments,
                environment: wineEnvironment(for: bottle, explicitGPTKPath: explicitGPTKPath),
                currentDirectoryURL: bottle.path
            )
        } catch {
            if allowBootstrapCompletionExit, bootstrapLogIndicatesSuccessfulRepair(in: bottle) {
                return ProcessResult(terminationStatus: 0, stdout: "", stderr: "")
            }

            throw error
        }
    }

    private static func stopProcesses(
        in bottle: WineBottle,
        explicitGPTKPath: String?
    ) async throws {
        guard let wineserverPath = RuntimePaths.resolvedWineserverPath(explicitGPTKPath: explicitGPTKPath) else {
            return
        }

        _ = try? await AsyncProcessRunner.run(
            executablePath: wineserverPath,
            arguments: ["-k"],
            environment: wineEnvironment(for: bottle, explicitGPTKPath: explicitGPTKPath),
            currentDirectoryURL: bottle.path
        )
    }

    private static func clearTransientSteamState(in bottle: WineBottle) throws {
        let fileManager = FileManager.default

        try clearCrashMarker(in: bottle)

        for directoryName in ["appcache", "depotcache"] {
            let directoryURL = installationDirectory(in: bottle).appendingPathComponent(directoryName, isDirectory: true)
            guard fileManager.fileExists(atPath: directoryURL.path) else {
                continue
            }

            let contents = try fileManager.contentsOfDirectory(
                at: directoryURL,
                includingPropertiesForKeys: nil
            )

            for item in contents {
                try? fileManager.removeItem(at: item)
            }
        }
    }

    private static func clearCrashMarker(in bottle: WineBottle) throws {
        let crashMarkerURL = installationDirectory(in: bottle).appendingPathComponent(".crash")
        if FileManager.default.fileExists(atPath: crashMarkerURL.path) {
            try? FileManager.default.removeItem(at: crashMarkerURL)
        }
    }

    private static func hasCompatibilityConfig(in bottle: WineBottle) -> Bool {
        guard let contents = try? String(contentsOf: configURL(in: bottle), encoding: .utf8) else {
            return false
        }

        return contents.contains("BootStrapperInhibitAll=enable") &&
            contents.contains("BootStrapperForceSelfUpdate=disable")
    }

    private static func writeCompatibilityConfig(in bottle: WineBottle) throws {
        try compatibilityConfig.write(to: configURL(in: bottle), atomically: true, encoding: .utf8)
    }

    private static func configURL(in bottle: WineBottle) -> URL {
        installationDirectory(in: bottle).appendingPathComponent("steam.cfg")
    }

    private static func logsDirectory(in bottle: WineBottle) -> URL {
        installationDirectory(in: bottle).appendingPathComponent("logs", isDirectory: true)
    }

    private static func readLog(named name: String, in bottle: WineBottle) -> String {
        let url = logsDirectory(in: bottle).appendingPathComponent(name)
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    private static func bootstrapLogIndicatesSuccessfulRepair(in bottle: WineBottle) -> Bool {
        let log = readLog(named: "bootstrap_log.txt", in: bottle)
        return log.contains("Update complete, launching Steam...")
    }

    private static func wineEnvironment(
        for bottle: WineBottle,
        explicitGPTKPath: String?
    ) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": bottle.path.path,
            "WINEARCH": bottle.architecture,
            "WINEESYNC": "1",
            "MTL_HUD_ENABLED": "0",
            "WINEDEBUG": "-all"
        ]) { _, new in new }

        if let externalLibPath = RuntimePaths.resolvedGPTKExternalLibPath(explicitGPTKPath: explicitGPTKPath) {
            environment["DYLD_FALLBACK_LIBRARY_PATH"] = externalLibPath
        }

        return environment
    }
}
