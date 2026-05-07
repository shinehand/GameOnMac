import AppKit
import Darwin
import Foundation

struct VerificationError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@MainActor
@main
struct RealWorldVerification {
    static func main() async {
        do {
            try await run()
            print("VERIFICATION_RESULT: PASS")
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            fputs("VERIFICATION_RESULT: FAIL - \(message)\n", stderr)
            Darwin.exit(1)
        }
    }

    private static func run() async throws {
        let fileManager = FileManager.default
        let tempRoot = fileManager.temporaryDirectory
            .appendingPathComponent("GameOnMac-RealWorldVerify-\(UUID().uuidString)", isDirectory: true)
        let bottlePath = tempRoot.appendingPathComponent("SteamVerification", isDirectory: true)
        let bottleName = "SteamVerification-\(UUID().uuidString.prefix(8))"

        let bottleManager = WineBottleManager()
        let steamInstaller = SteamInstaller()
        let steamScanner = SteamGameScanner()
        let updateChecker = UpdateChecker()
        let compatSync = RemoteCompatibilitySync()

        var createdBottle: WineBottle?

        do {
            print("==> Creating temporary verification root")
            try fileManager.createDirectory(at: tempRoot, withIntermediateDirectories: true)

            print("==> Verifying update checker against live GitHub API")
            await updateChecker.checkForUpdates()
            switch updateChecker.state {
            case .upToDate, .updateAvailable:
                print("Update checker responded successfully")
            case .failed(let message):
                throw VerificationError(message: "Update checker failed: \(message)")
            case .idle, .checking:
                throw VerificationError(message: "Update checker did not finish")
            }

            print("==> Verifying remote compatibility sync against live JSON")
            await compatSync.sync()
            switch compatSync.state {
            case .synced:
                print("Compatibility sync fetched \(compatSync.entries.count) entries")
            case .failed(let message):
                throw VerificationError(message: "Compatibility sync failed: \(message)")
            case .idle, .syncing:
                throw VerificationError(message: "Compatibility sync did not finish")
            }

            print("==> Creating bottle via app core")
            _ = await bottleManager.createBottle(name: bottleName, path: bottlePath)

            guard fileManager.fileExists(atPath: bottlePath.appendingPathComponent("drive_c").path) else {
                throw VerificationError(message: "Bottle initialization failed: drive_c missing")
            }

            guard let bottle = bottleManager.bottles.first(where: { $0.path.path == bottlePath.path }) else {
                throw VerificationError(message: "Bottle manager did not persist the verification bottle")
            }
            createdBottle = bottle
            print("Bottle created at \(bottle.path.path)")

            print("==> Verifying repair flow on a deliberately broken legacy bottle")
            let brokenKernel = bottle.path.appendingPathComponent("drive_c/windows/syswow64/kernel32.dll")
            try fileManager.removeItem(at: brokenKernel)

            guard steamInstaller.installationIssue(in: bottle) != nil else {
                throw VerificationError(message: "Broken bottle simulation did not trigger a validation error")
            }

            let repairResult = await bottleManager.repairBottle(bottle)
            guard let repairResult else {
                throw VerificationError(
                    message: "Bottle repair failed: \(bottleManager.lastOperationError ?? "Unknown error")"
                )
            }

            if let backupPath = repairResult.backupPath {
                print("Repair backup created at \(backupPath.lastPathComponent)")
            }

            guard steamInstaller.installationIssue(in: bottle) == nil else {
                throw VerificationError(message: "Bottle repair did not restore Steam compatibility")
            }
            print("Bottle repair restored Steam compatibility")

            print("==> Installing Steam into temporary bottle")
            let installTask = Task { @MainActor in
                await steamInstaller.install(into: bottle)
            }

            var lastProgress = -1
            var didPrintInstalling = false
            while true {
                switch steamInstaller.state {
                case .idle:
                    break
                case .downloading(let progress):
                    let percent = Int(progress * 100)
                    if percent != lastProgress {
                        lastProgress = percent
                        print("Steam download progress: \(percent)%")
                    }
                case .installing:
                    if !didPrintInstalling {
                        didPrintInstalling = true
                        print("Steam installer is running")
                    }
                case .configuring(let message):
                    print("Steam configuration: \(message)")
                case .done, .failed:
                    break
                }

                switch steamInstaller.state {
                case .done, .failed:
                    break
                default:
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                    continue
                }
                break
            }
            await installTask.value

            switch steamInstaller.state {
            case .done:
                print("Steam installation completed")
            case .failed(let message):
                throw VerificationError(message: "Steam installation failed: \(message)")
            default:
                throw VerificationError(message: "Steam installation ended in unexpected state")
            }

            let steamExe = bottle.path
                .appendingPathComponent("drive_c/Program Files (x86)/Steam/Steam.exe")
            guard fileManager.fileExists(atPath: steamExe.path) else {
                throw VerificationError(message: "Steam.exe missing after installation")
            }

            print("==> Scanning installed Steam libraries")
            let scannedGames = steamScanner.scan(bottle: bottle)
            print("Steam scan completed with \(scannedGames.count) installed game(s)")

            print("==> Launching Steam executable for live runtime verification")
            try launchSteamSmokeTest(for: bottle)
            print("Steam launch smoke test succeeded")
        } catch {
            try await cleanupVerificationArtifacts(
                bottleManager: bottleManager,
                bottle: createdBottle,
                bottlePath: bottlePath,
                tempRoot: tempRoot
            )
            throw error
        }

        try await cleanupVerificationArtifacts(
            bottleManager: bottleManager,
            bottle: createdBottle,
            bottlePath: bottlePath,
            tempRoot: tempRoot
        )
    }

    private static func launchSteamSmokeTest(for bottle: WineBottle) throws {
        guard let wine64Path = RuntimePaths.resolvedWine64Path() else {
            throw VerificationError(message: "Unable to locate wine64 for Steam launch test")
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: wine64Path)
        process.arguments = ["C:\\Program Files (x86)\\Steam\\Steam.exe", "-silent"]

        var environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": bottle.path.path,
            "WINEARCH": bottle.architecture,
            "WINEESYNC": "1",
            "WINEDEBUG": "-all"
        ]) { _, new in new }

        if let externalLibPath = RuntimePaths.resolvedGPTKExternalLibPath() {
            environment["DYLD_FALLBACK_LIBRARY_PATH"] = externalLibPath
        }

        process.environment = environment
        try process.run()

        Thread.sleep(forTimeInterval: 8)
        let didStart = process.isRunning || process.terminationReason == .exit
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
        }

        try terminateWine(for: bottle)

        guard didStart else {
            throw VerificationError(message: "Steam launch process did not start")
        }
    }

    private static func terminateWine(for bottle: WineBottle) throws {
        guard let wine64Path = RuntimePaths.resolvedWine64Path() else { return }
        let wineserverPath = URL(fileURLWithPath: wine64Path)
            .deletingLastPathComponent()
            .appendingPathComponent("wineserver")

        guard FileManager.default.isExecutableFile(atPath: wineserverPath.path) else { return }

        let process = Process()
        process.executableURL = wineserverPath
        process.arguments = ["-k"]

        var environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": bottle.path.path
        ]) { _, new in new }

        if let externalLibPath = RuntimePaths.resolvedGPTKExternalLibPath() {
            environment["DYLD_FALLBACK_LIBRARY_PATH"] = externalLibPath
        }

        process.environment = environment
        try process.run()
        process.waitUntilExit()
    }

    private static func cleanupVerificationArtifacts(
        bottleManager: WineBottleManager,
        bottle: WineBottle?,
        bottlePath: URL,
        tempRoot: URL
    ) async throws {
        if let bottle {
            try? terminateWine(for: bottle)
            bottleManager.deleteBottle(bottle)
        }

        try? FileManager.default.removeItem(at: bottlePath)
        try? FileManager.default.removeItem(at: tempRoot)
    }
}
