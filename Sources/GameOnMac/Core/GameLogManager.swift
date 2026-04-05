import Foundation
import Observation

/// 게임 실행 로그를 캡처하고 관리합니다.
@Observable
@MainActor
final class GameLogManager {

    struct LogEntry: Identifiable {
        let id = UUID()
        let gameID: UUID
        let gameName: String
        let timestamp: Date
        let line: String
        let level: Level

        enum Level {
            case info, warning, error

            init(line: String) {
                let l = line.lowercased()
                if l.contains("err:") || l.contains("error") || l.contains("crash") {
                    self = .error
                } else if l.contains("fixme:") || l.contains("warn") {
                    self = .warning
                } else {
                    self = .info
                }
            }
        }
    }

    var logs: [LogEntry] = []
    var activeGameIDs: Set<UUID> = []

    private let maxLines = 2000

    func startCapturing(for game: Game, process: Process) {
        activeGameIDs.insert(game.id)

        guard let stderrPipe = process.standardError as? Pipe else { return }

        let gameID = game.id
        let gameName = game.name

        Task.detached(priority: .background) {
            let handle = stderrPipe.fileHandleForReading
            while true {
                let data = handle.availableData
                if data.isEmpty { break }
                guard let text = String(data: data, encoding: .utf8) else { continue }

                let entries = text.components(separatedBy: "\n")
                    .filter { !$0.isEmpty }
                    .map { line in
                        LogEntry(
                            gameID: gameID,
                            gameName: gameName,
                            timestamp: Date(),
                            line: line,
                            level: LogEntry.Level(line: line)
                        )
                    }

                await MainActor.run {
                    self.logs.append(contentsOf: entries)
                    if self.logs.count > self.maxLines {
                        self.logs.removeFirst(self.logs.count - self.maxLines)
                    }
                }
            }
            let id = gameID
            _ = await MainActor.run { [self] in
                self.activeGameIDs.remove(id)
            }
        }
    }

    func logs(for gameID: UUID) -> [LogEntry] {
        logs.filter { $0.gameID == gameID }
    }

    func clearLogs(for gameID: UUID) {
        logs.removeAll { $0.gameID == gameID }
    }

    func exportLogs(for gameID: UUID) -> String {
        logs(for: gameID)
            .map { "[\($0.timestamp.formatted())] \($0.line)" }
            .joined(separator: "\n")
    }
}
