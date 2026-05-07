import Foundation
import Observation

@Observable
@MainActor
final class SteamInstaller {
    enum State: Equatable {
        case idle
        case downloading(progress: Double)
        case installing
        case configuring(String)
        case done
        case failed(String)
    }

    var state: State = .idle

    private static let steamInstallerURL = "https://cdn.akamai.steamstatic.com/client/installer/SteamSetup.exe"
    /// Steam이 이미 설치되어 있는지 확인
    func isSteamInstalled(in bottle: WineBottle) -> Bool {
        SteamSupport.isInstalled(in: bottle)
    }

    func installationIssue(in bottle: WineBottle) -> String? {
        BottleValidation.issue(for: bottle)?.localizedDescription
    }

    /// Steam 설치: 다운로드 → Wine으로 silent install
    func install(into bottle: WineBottle) async {
        do {
            try BottleValidation.validateSteamCompatible(bottle)
            state = .downloading(progress: 0)
            let installerURL = try await downloadSteamInstaller { [weak self] progress in
                Task { @MainActor in
                    self?.state = .downloading(progress: progress)
                }
            }

            state = .installing
            try await runSteamInstaller(at: installerURL, bottle: bottle)
            guard isSteamInstalled(in: bottle) else {
                throw NSError(
                    domain: "SteamInstaller",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "Steam installer finished, but Steam.exe was not found in the bottle."]
                )
            }
            state = .configuring("Preparing a compatible Steam client…")
            try await SteamSupport.repairCompatibility(in: bottle)
            try? FileManager.default.removeItem(at: installerURL)
            state = .done
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func reset() { state = .idle }

    // MARK: - Private

    private func downloadSteamInstaller(
        progress: @escaping (Double) -> Void
    ) async throws -> URL {
        guard let url = URL(string: Self.steamInstallerURL) else {
            throw URLError(.badURL)
        }

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("SteamSetup-\(UUID().uuidString).exe")

        let (asyncBytes, response) = try await URLSession.shared.bytes(from: url)
        let total = response.expectedContentLength

        var downloaded: Int64 = 0
        var buffer = Data()
        if total > 0 {
            buffer.reserveCapacity(Int(min(total, 1024 * 1024 * 64)))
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

    private func runSteamInstaller(at installerURL: URL, bottle: WineBottle) async throws {
        guard let wine64 = RuntimePaths.resolvedWine64Path() else {
            throw NSError(
                domain: "SteamInstaller",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Unable to locate wine64."]
            )
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: wine64)
        process.currentDirectoryURL = bottle.path
        // /S = silent install, /D = install dir (Windows path)
        let steamInstallDir = "C:\\Program Files (x86)\\Steam"
        process.arguments = [
            "Z:\\" + installerURL.path.replacingOccurrences(of: "/", with: "\\"),
            "/S",
            "/D=\(steamInstallDir)"
        ]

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

        let stderrPipe = Pipe()
        process.standardError = stderrPipe
        process.standardOutput = stderrPipe

        try process.run()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { p in
                if p.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                    let stderrText = String(decoding: stderrData, as: UTF8.self)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let description = stderrText.isEmpty
                        ? "Steam installer exited with code \(p.terminationStatus)"
                        : "Steam installer exited with code \(p.terminationStatus): \(stderrText)"
                    continuation.resume(throwing: NSError(
                        domain: "SteamInstaller",
                        code: Int(p.terminationStatus),
                        userInfo: [NSLocalizedDescriptionKey: description]
                    ))
                }
            }
        }
    }
}
