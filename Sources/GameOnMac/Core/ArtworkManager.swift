import Foundation
import AppKit
import Observation

/// Steam CDN에서 게임 아트워크(커버/배너)를 다운로드하고 캐시합니다.
@Observable
@MainActor
final class ArtworkManager {

    // 메모리 캐시 (appID → NSImage)
    private var cache: [String: NSImage] = [:]

    private static var cacheDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GameOnMac/Artwork", isDirectory: true)
    }

    // Steam CDN URL 형식들
    private enum ArtworkKind: String, CaseIterable {
        case header      = "header"          // 460×215 가로 배너
        case libraryHero = "library_hero"    // 1920×620 히어로
        case logo        = "logo"            // 게임 로고 (투명)

        func url(appID: String) -> URL? {
            URL(string: "https://cdn.akamai.steamstatic.com/steam/apps/\(appID)/\(rawValue).jpg")
        }
    }

    func image(for game: Game) -> NSImage? {
        guard let appID = steamAppID(from: game) else { return nil }
        return cache[appID]
    }

    /// 게임 아트워크를 비동기로 로드 (캐시 → 디스크 → 네트워크)
    func loadArtwork(for game: Game) async {
        guard let appID = steamAppID(from: game) else { return }
        if cache[appID] != nil { return }

        // 디스크 캐시 확인
        if let img = loadFromDisk(appID: appID) {
            cache[appID] = img
            return
        }

        // 네트워크 다운로드
        await downloadArtwork(appID: appID)
    }

    func clearCache() {
        cache.removeAll()
        try? FileManager.default.removeItem(at: Self.cacheDir)
    }

    // MARK: - Private

    private func steamAppID(from game: Game) -> String? {
        // executablePath에서 steamapps/appmanifest 경로로 AppID 추출
        // 또는 CompatibilityDB에서 매칭
        if let entry = CompatibilityDB.find(name: game.name) {
            return entry.steamAppID
        }

        // 경로에서 숫자 추출 시도 (steamapps/common/GameName 패턴)
        let pattern = #"steamapps[/\\]appmanifest_(\d+)\.acf"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: game.executablePath,
                                        range: NSRange(game.executablePath.startIndex..., in: game.executablePath)),
           let range = Range(match.range(at: 1), in: game.executablePath) {
            return String(game.executablePath[range])
        }
        return nil
    }

    private func loadFromDisk(appID: String) -> NSImage? {
        let path = Self.cacheDir.appendingPathComponent("\(appID)_header.jpg")
        guard FileManager.default.fileExists(atPath: path.path) else { return nil }
        return NSImage(contentsOf: path)
    }

    private func downloadArtwork(appID: String) async {
        try? FileManager.default.createDirectory(at: Self.cacheDir, withIntermediateDirectories: true)

        // header.jpg 우선, 실패 시 다음 형식 시도
        for kind in ArtworkKind.allCases {
            guard let url = kind.url(appID: appID) else { continue }
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                      let image = NSImage(data: data)
                else { continue }

                // 디스크 저장
                let dest = Self.cacheDir.appendingPathComponent("\(appID)_\(kind.rawValue).jpg")
                try? data.write(to: dest)

                // header만 메인 캐시에 저장
                if kind == .header {
                    cache[appID] = image
                }
                return
            } catch { continue }
        }
    }
}
