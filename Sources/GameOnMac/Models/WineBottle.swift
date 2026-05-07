import Foundation

struct WineBottle: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var path: URL
    var windowsVersion: String = "win10"
    var architecture: String = "win64"
    var createdAt: Date = Date()
}
