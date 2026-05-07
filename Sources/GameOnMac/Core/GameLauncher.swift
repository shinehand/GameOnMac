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

        guard let wine64Path = RuntimePaths.resolvedWine64Path(explicitGPTKPath: gptkPath) else {
            throw NSError(
                domain: "GameLauncher",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Unable to locate wine64."]
            )
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: wine64Path)
        process.currentDirectoryURL = bottle.path
        process.arguments = [game.executablePath]

        var environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": bottle.path.path,
            "WINEARCH": bottle.architecture,
            "WINEESYNC": game.launchOptions.disableESync ? "0" : "1",
            "MTL_HUD_ENABLED": game.launchOptions.showMetalHUD ? "1" : "0",
            "D3DM_SUPPORT_DXR": game.launchOptions.enableDXR ? "1" : "0",
            "ROSETTA_ADVERTISE_AVX": game.launchOptions.enableAVX ? "1" : "0",
            "D3DM_ENABLE_METALFX": game.launchOptions.enableMetalFX ? "1" : "0",
            "WINEDEBUG": "err+all,warn+all"  // 에러/경고만 캡처
        ]) { _, new in new }

        if let externalLibPath = RuntimePaths.resolvedGPTKExternalLibPath(explicitGPTKPath: gptkPath) {
            var dyldPaths = [externalLibPath]
            if let existing = ProcessInfo.processInfo.environment["DYLD_LIBRARY_PATH"] {
                dyldPaths.append(existing)
            }
            environment["DYLD_LIBRARY_PATH"] = dyldPaths.joined(separator: ":")
            environment["DYLD_FALLBACK_LIBRARY_PATH"] = externalLibPath
        }

        process.environment = environment

        // stdout를 읽지 않으면 버퍼가 차서 프로세스가 멎을 수 있으므로 stderr 파이프에 합칩니다.
        let stderrPipe = Pipe()
        process.standardError = stderrPipe
        process.standardOutput = stderrPipe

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
