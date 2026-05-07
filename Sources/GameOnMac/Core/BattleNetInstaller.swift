import Foundation
import Observation

@Observable
@MainActor
final class BattleNetInstaller {
    enum State: Equatable {
        case idle
        case downloading(progress: Double)
        case launchingInstaller
        case waitingForCompletion
        case done
        case failed(String)
    }

    var state: State = .idle

    private var activeBottle: WineBottle?
    private var installerProcess: Process?

    func isBattleNetInstalled(in bottle: WineBottle) -> Bool {
        BattleNetSupport.isInstalled(in: bottle)
    }

    func installationIssue(in bottle: WineBottle) -> String? {
        BottleValidation.issue(for: bottle)?.localizedDescription
    }

    func install(into bottle: WineBottle) async {
        do {
            try BottleValidation.validateSteamCompatible(bottle)
            activeBottle = bottle
            state = .downloading(progress: 0)

            let installerURL = try await downloadInstaller { [weak self] progress in
                Task { @MainActor in
                    self?.state = .downloading(progress: progress)
                }
            }

            state = .launchingInstaller
            let process = try runInstaller(at: installerURL, bottle: bottle)
            installerProcess = process

            state = .waitingForCompletion
            try await waitForInstallation(in: bottle, installerProcess: process)

            try? FileManager.default.removeItem(at: installerURL)
            installerProcess = nil
            activeBottle = nil
            state = .done
        } catch {
            installerProcess = nil
            activeBottle = nil
            state = .failed(error.localizedDescription)
        }
    }

    func reset() {
        state = .idle
    }

    func cancelInstall() {
        if let activeBottle {
            stopInstallerAndWine(for: activeBottle)
        } else {
            installerProcess?.terminate()
        }
        installerProcess = nil
        activeBottle = nil
        state = .idle
    }

    private func downloadInstaller(
        progress: @escaping (Double) -> Void
    ) async throws -> URL {
        guard let url = URL(string: BattleNetSupport.installerURLString) else {
            throw URLError(.badURL)
        }

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("Battle.net-Setup-\(UUID().uuidString).exe")

        let (asyncBytes, response) = try await URLSession.shared.bytes(from: url)
        let total = response.expectedContentLength

        var downloaded: Int64 = 0
        var buffer = Data()
        if total > 0 {
            buffer.reserveCapacity(Int(min(total, 1024 * 1024 * 16)))
        }

        for try await byte in asyncBytes {
            buffer.append(byte)
            downloaded += 1
            if downloaded % 65536 == 0, total > 0 {
                progress(Double(downloaded) / Double(total))
            }
        }

        try buffer.write(to: destination)
        return destination
    }

    private func runInstaller(at installerURL: URL, bottle: WineBottle) throws -> Process {
        guard let wine64 = RuntimePaths.resolvedWine64Path() else {
            throw NSError(
                domain: "BattleNetInstaller",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Unable to locate wine64."]
            )
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: wine64)
        process.currentDirectoryURL = bottle.path
        process.arguments = ["Z:\\" + installerURL.path.replacingOccurrences(of: "/", with: "\\")]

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

        let outputPipe = Pipe()
        process.standardError = outputPipe
        process.standardOutput = outputPipe

        try process.run()
        return process
    }

    private func waitForInstallation(
        in bottle: WineBottle,
        installerProcess: Process
    ) async throws {
        let deadline = Date().addingTimeInterval(15 * 60)

        while Date() < deadline {
            if BattleNetSupport.isInstalled(in: bottle) {
                return
            }

            if let failureDescription = BattleNetSupport.installationFailureDescription(in: bottle) {
                stopInstallerAndWine(for: bottle)
                throw NSError(
                    domain: "BattleNetInstaller",
                    code: 4,
                    userInfo: [NSLocalizedDescriptionKey: failureDescription]
                )
            }

            if !installerProcess.isRunning {
                throw NSError(
                    domain: "BattleNetInstaller",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: failureDescription(for: bottle)]
                )
            }

            try await Task.sleep(nanoseconds: 2_000_000_000)
        }

        if BattleNetSupport.isInstalled(in: bottle) {
            return
        }

        stopInstallerAndWine(for: bottle)
        throw NSError(
            domain: "BattleNetInstaller",
            code: 3,
            userInfo: [NSLocalizedDescriptionKey: "Battle.net installation timed out before the launcher appeared in the bottle."]
        )
    }

    private func failureDescription(for bottle: WineBottle) -> String {
        if let failureDescription = BattleNetSupport.installationFailureDescription(in: bottle) {
            return failureDescription
        }

        return "Battle.net Setup closed before the launcher appeared in the bottle."
    }

    private func stopInstallerAndWine(for bottle: WineBottle) {
        installerProcess?.terminate()

        guard let wineserver = RuntimePaths.resolvedWineserverPath() else {
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: wineserver)
        process.arguments = ["-k"]
        process.environment = wineEnvironment(for: bottle)

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            NSLog("GameOnMac: failed to stop Battle.net Wine services: %@", error.localizedDescription)
        }
    }

    private func wineEnvironment(for bottle: WineBottle) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": bottle.path.path,
            "WINEARCH": bottle.architecture,
            "WINEESYNC": "1",
            "WINEDEBUG": "-all"
        ]) { _, new in new }

        if let externalLibPath = RuntimePaths.resolvedGPTKExternalLibPath() {
            environment["DYLD_FALLBACK_LIBRARY_PATH"] = externalLibPath
        }

        return environment
    }
}
