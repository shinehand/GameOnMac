import Foundation

struct LaunchOptions: Codable {
    var showMetalHUD: Bool = false
    var enableDXR: Bool = false
    var enableAVX: Bool = false
    var enableMetalFX: Bool = false
    var disableESync: Bool = false

    static let `default` = LaunchOptions()
}
