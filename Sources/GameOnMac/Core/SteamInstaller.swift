import Foundation
import Observation

@Observable
@MainActor
final class SteamInstaller {
    enum State: Equatable {
        case idle
        case downloading(progress: Double)
        case installing
        case done
        case failed(String)
    }

    var state: State = .idle

    private static let steamInstallerURL = "https://cdn.akamai.steamstatic.com/client/installer/SteamSetup.exe"
    private static let wine64Path =
        "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/bin/wine64"
    private static let gptkExternalLibPath =
        "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/lib/external"

    /// Steam이 이미 설치되어 있는지 확인
    func isSteamInstalled(in bottle: WineBottle) -> Bool {
        let steamExe = bottle.path
            .appendingPathComponent("drive_c/Program Files (x86)/Steam/Steam.exe")
        return FileManager.default.fileExists(atPath: steamExe.path)
    }

    /// Steam 설치: 다운로드 → Wine으로 silent install
    func install(into bottle: WineBottle) async {
        state = .downloading(progress: 0)

        do {
            let installerURL = try await downloadSteamInstaller { [weak self] progress in
                Task { @MainActor in
                    self?.state = .downloading(progress: progress)
                }
            }

            state = .installing
            try await runSteamInstaller(at: installerURL, bottle: bottle)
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
        buffer.reserveCapacity(Int(min(total, 1024 * 1024 * 64)))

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
        let wine64 = FileManager.default.fileExists(atPath: Self.wine64Path)
            ? Self.wine64Path : "/usr/local/bin/wine64"

        let process = Process()
        process.executableURL = URL(fileURLWithPath: wine64)
        // /S = silent install, /D = install dir (Windows path)
        let steamInstallDir = "C:\\Program Files (x86)\\Steam"
        process.arguments = [
            "Z:\\" + installerURL.path.replacingOccurrences(of: "/", with: "\\"),
            "/S",
            "/D=\(steamInstallDir)"
        ]
        process.environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": bottle.path.path,
            "WINEARCH": bottle.architecture,
            "WINEESYNC": "1",
            "DYLD_FALLBACK_LIBRARY_PATH": Self.gptkExternalLibPath,
            "WINEDEBUG": "-all"
        ]) { _, new in new }

        try process.run()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { p in
                if p.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: NSError(
                        domain: "SteamInstaller",
                        code: Int(p.terminationStatus),
                        userInfo: [NSLocalizedDescriptionKey: "Steam installer exited with code \(p.terminationStatus)"]
                    ))
                }
            }
        }
    }
}
