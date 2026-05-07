import Foundation
import Observation

/// 원격 서버에서 호환성 DB를 동기화합니다.
/// 로컬 내장 DB를 기반으로 하되, 원격 JSON이 있으면 병합합니다.
@Observable
@MainActor
final class RemoteCompatibilitySync {

    enum State { case idle, syncing, synced(Date), failed(String) }

    var state: State = .idle
    var entries: [CompatibilityDB.Entry] = CompatibilityDB.entries

    private static let remoteURL =
        "https://raw.githubusercontent.com/shinehand/GameOnMac/main/compatibility.json"
    private static let cacheFile: URL = {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GameOnMac/compatibility_cache.json")
    }()

    init() {
        loadFromCache()
    }

    func sync() async {
        state = .syncing
        do {
            let data = try await fetchRemote()
            let decoder = JSONDecoder()
            let remote = try decoder.decode([CompatibilityDB.Entry].self, from: data)
            merge(remote: remote)
            try? FileManager.default.createDirectory(
                at: Self.cacheFile.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? data.write(to: Self.cacheFile)
            state = .synced(Date())
        } catch {
            // 원격 실패 시 캐시 유지 (내장 DB가 기본)
            state = .failed(error.localizedDescription)
        }
    }

    func search(query: String) -> [CompatibilityDB.Entry] {
        guard !query.isEmpty else { return entries }
        return entries.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    func find(name: String) -> CompatibilityDB.Entry? {
        entries.first { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }
            ?? entries.first { $0.name.localizedCaseInsensitiveContains(name) }
    }

    // MARK: - Private

    private func fetchRemote() async throws -> Data {
        guard let url = URL(string: Self.remoteURL) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    private func loadFromCache() {
        guard let data = try? Data(contentsOf: Self.cacheFile),
              let cached = try? JSONDecoder().decode([CompatibilityDB.Entry].self, from: data)
        else { return }
        merge(remote: cached)
    }

    /// 원격 항목을 내장 DB와 병합 (이름 기준, 원격 우선)
    private func merge(remote: [CompatibilityDB.Entry]) {
        var merged = CompatibilityDB.entries
        for remoteEntry in remote {
            if let idx = merged.firstIndex(where: {
                $0.name.localizedCaseInsensitiveCompare(remoteEntry.name) == .orderedSame
            }) {
                merged[idx] = remoteEntry
            } else {
                merged.append(remoteEntry)
            }
        }
        entries = merged.sorted { $0.name < $1.name }
    }
}
