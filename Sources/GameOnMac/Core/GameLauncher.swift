import Foundation
import Observation

@Observable
@MainActor
final class GameLauncher {
    var runningGames: [UUID: Process] = [:]

    func launch(
        game: Game,
        bottle: WineBottle,
        gptkPath: String,
        logManager: GameLogManager? = nil
    ) async throws {
        if isRunning(game: game) { return }

        let wineBinaryURL = URL(fileURLWithPath: gptkPath).appendingPathComponent("bin/wine64")
        let executableURL = FileManager.default.fileExists(atPath: wineBinaryURL.path)
            ? wineBinaryURL
            : URL(fileURLWithPath: "/usr/local/bin/wine64")

        let process = Process()
        process.executableURL = executableURL
        process.currentDirectoryURL = bottle.path
        process.arguments = [game.executablePath]

        // D3DMetal 경로
        let externalLibPath = URL(fileURLWithPath: gptkPath)
            .appendingPathComponent("lib/external").path
        var dyldPaths = [externalLibPath]
        if let existing = ProcessInfo.processInfo.environment["DYLD_LIBRARY_PATH"] {
            dyldPaths.append(existing)
        }

        process.environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": bottle.path.path,
            "WINEARCH": bottle.architecture,
            "WINEESYNC": game.launchOptions.disableESync ? "0" : "1",
            "MTL_HUD_ENABLED": game.launchOptions.showMetalHUD ? "1" : "0",
            "D3DM_SUPPORT_DXR": game.launchOptions.enableDXR ? "1" : "0",
            "ROSETTA_ADVERTISE_AVX": game.launchOptions.enableAVX ? "1" : "0",
            "D3DM_ENABLE_METALFX": game.launchOptions.enableMetalFX ? "1" : "0",
            "DYLD_LIBRARY_PATH": dyldPaths.joined(separator: ":"),
            "DYLD_FALLBACK_LIBRARY_PATH": externalLibPath,
            "WINEDEBUG": "err+all,warn+all"  // 에러/경고만 캡처
        ]) { _, new in new }

        // 로그 캡처를 위한 파이프 연결
        let stderrPipe = Pipe()
        process.standardError = stderrPipe
        process.standardOutput = Pipe()  // stdout도 캡처 (버림)

        try process.run()
        runningGames[game.id] = process

        // 로그 매니저에 캡처 시작
        logManager?.startCapturing(for: game, process: process)

        let gameID = game.id
        Task { @MainActor in
            await withCheckedContinuation { continuation in
                DispatchQueue.global().async {
                    process.waitUntilExit()
                    continuation.resume()
                }
            }
            self.runningGames.removeValue(forKey: gameID)
        }

        await Task.yield()
    }

    func stop(game: Game) {
        guard let process = runningGames[game.id] else { return }
        if process.isRunning { process.terminate() }
        runningGames.removeValue(forKey: game.id)
    }

    func isRunning(game: Game) -> Bool {
        runningGames[game.id]?.isRunning == true
    }
}
