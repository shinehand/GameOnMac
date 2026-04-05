import AppKit
import Foundation
import Observation

/// GitHub Releases API를 통해 앱 업데이트를 확인합니다.
@Observable
@MainActor
final class UpdateChecker {

    struct Release: Codable {
        let tagName: String
        let name: String
        let body: String
        let htmlURL: String
        let publishedAt: String
        let assets: [Asset]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case name, body
            case htmlURL = "html_url"
            case publishedAt = "published_at"
            case assets
        }
    }

    struct Asset: Codable {
        let name: String
        let browserDownloadURL: String
        let size: Int
        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
            case size
        }
    }

    enum State {
        case idle
        case checking
        case upToDate
        case updateAvailable(Release)
        case failed(String)
    }

    var state: State = .idle
    var lastChecked: Date?

    private static let currentVersion = "0.1.0"
    // GitHub 저장소 주소 (추후 실제 주소로 변경)
    private static let repoAPI = "https://api.github.com/repos/GameOnMac/GameOnMac/releases/latest"

    func checkForUpdates() async {
        state = .checking

        do {
            guard let url = URL(string: Self.repoAPI) else {
                state = .upToDate
                return
            }

            var request = URLRequest(url: url)
            request.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")
            request.timeoutInterval = 10

            let (data, response) = try await URLSession.shared.data(for: request)

            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                // 404 = 아직 릴리즈 없음 → upToDate로 처리
                state = .upToDate
                lastChecked = Date()
                return
            }

            let decoder = JSONDecoder()
            let release = try decoder.decode(Release.self, from: data)

            lastChecked = Date()

            if isNewer(release.tagName, than: Self.currentVersion) {
                state = .updateAvailable(release)
            } else {
                state = .upToDate
            }
        } catch {
            state = .failed(error.localizedDescription)
            lastChecked = Date()
        }
    }

    func openReleasePage(_ release: Release) {
        if let url = URL(string: release.htmlURL) {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Version comparison

    private func isNewer(_ tag: String, than current: String) -> Bool {
        let remote = tag.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
        let remoteComponents = remote.split(separator: ".").compactMap { Int($0) }
        let currentComponents = current.split(separator: ".").compactMap { Int($0) }

        for (r, c) in zip(remoteComponents, currentComponents) {
            if r > c { return true }
            if r < c { return false }
        }
        return remoteComponents.count > currentComponents.count
    }
}
