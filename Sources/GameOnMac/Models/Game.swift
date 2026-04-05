import Foundation

struct Game: Identifiable, Codable {
    var id: UUID = UUID()
    var name: String
    var executablePath: String   // Windows path e.g. "C:\\Program Files\\Game\\game.exe"
    var bottleID: UUID
    var launchOptions: LaunchOptions = .default
    var lastPlayed: Date? = nil
}
