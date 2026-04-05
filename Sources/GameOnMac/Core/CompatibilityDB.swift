import Foundation

/// 게임별 권장 실행 옵션 데이터베이스
/// 향후 원격 JSON 동기화로 확장 가능
struct CompatibilityDB {

    struct Entry: Codable {
        var name: String
        var steamAppID: String?
        var rating: Rating
        var recommendedOptions: LaunchOptions
        var notes: String
        var testedOn: String   // "M1", "M2", "M3"
        var gptkVersion: String
    }

    enum Rating: String, Codable, CaseIterable {
        case platinum = "Platinum"  // 완벽 동작
        case gold     = "Gold"      // 약간의 설정 필요
        case silver   = "Silver"    // 일부 문제 있음
        case bronze   = "Bronze"    // 많은 문제
        case broken   = "Broken"    // 실행 불가

        var emoji: String {
            switch self {
            case .platinum: return "🏆"
            case .gold:     return "🥇"
            case .silver:   return "🥈"
            case .bronze:   return "🥉"
            case .broken:   return "💔"
            }
        }

        var color: String {
            switch self {
            case .platinum: return "cyan"
            case .gold:     return "yellow"
            case .silver:   return "gray"
            case .bronze:   return "orange"
            case .broken:   return "red"
            }
        }
    }

    // 내장 호환성 데이터 (주요 게임들)
    static let entries: [Entry] = [
        Entry(name: "Cyberpunk 2077",
              steamAppID: "1091500",
              rating: .gold,
              recommendedOptions: LaunchOptions(showMetalHUD: false, enableDXR: false, enableAVX: true, enableMetalFX: true, disableESync: false),
              notes: "DX12 모드로 실행. 낮은/중간 설정 권장. Ray Tracing 비활성화.",
              testedOn: "M2", gptkVersion: "1.1"),

        Entry(name: "Elden Ring",
              steamAppID: "1245620",
              rating: .platinum,
              recommendedOptions: LaunchOptions(showMetalHUD: false, enableDXR: false, enableAVX: true, enableMetalFX: false, disableESync: false),
              notes: "DX12로 완벽 동작. 60fps 안정적.",
              testedOn: "M1", gptkVersion: "1.1"),

        Entry(name: "The Witcher 3",
              steamAppID: "292030",
              rating: .platinum,
              recommendedOptions: LaunchOptions(showMetalHUD: false, enableDXR: false, enableAVX: false, enableMetalFX: false, disableESync: false),
              notes: "DX11 모드. 높은 설정에서도 원활.",
              testedOn: "M1", gptkVersion: "1.1"),

        Entry(name: "Red Dead Redemption 2",
              steamAppID: "1174180",
              rating: .silver,
              recommendedOptions: LaunchOptions(showMetalHUD: false, enableDXR: false, enableAVX: true, enableMetalFX: true, disableESync: false),
              notes: "Vulkan 모드 권장. 셰이더 컴파일 대기 필요. 낮은 설정.",
              testedOn: "M2", gptkVersion: "1.1"),

        Entry(name: "Hollow Knight",
              steamAppID: "367520",
              rating: .platinum,
              recommendedOptions: LaunchOptions(),
              notes: "완벽 동작. 특별한 설정 불필요.",
              testedOn: "M1", gptkVersion: "1.1"),

        Entry(name: "Hades",
              steamAppID: "1145360",
              rating: .platinum,
              recommendedOptions: LaunchOptions(showMetalHUD: false, enableDXR: false, enableAVX: false, enableMetalFX: false, disableESync: false),
              notes: "완벽 동작.",
              testedOn: "M1", gptkVersion: "1.1"),

        Entry(name: "Death Stranding",
              steamAppID: "1190460",
              rating: .gold,
              recommendedOptions: LaunchOptions(showMetalHUD: false, enableDXR: false, enableAVX: true, enableMetalFX: true, disableESync: false),
              notes: "DX12. 중간 설정 권장.",
              testedOn: "M2", gptkVersion: "1.1"),

        Entry(name: "Fallout 4",
              steamAppID: "377160",
              rating: .gold,
              recommendedOptions: LaunchOptions(showMetalHUD: false, enableDXR: false, enableAVX: false, enableMetalFX: false, disableESync: false),
              notes: "DX11. 모드 호환성 양호.",
              testedOn: "M1", gptkVersion: "1.1"),

        Entry(name: "Starfield",
              steamAppID: "1716740",
              rating: .bronze,
              recommendedOptions: LaunchOptions(showMetalHUD: false, enableDXR: false, enableAVX: true, enableMetalFX: true, disableESync: false),
              notes: "매우 낮은 설정만 가능. 잦은 크래시.",
              testedOn: "M2", gptkVersion: "1.1"),

        Entry(name: "Grand Theft Auto V",
              steamAppID: "271590",
              rating: .gold,
              recommendedOptions: LaunchOptions(showMetalHUD: false, enableDXR: false, enableAVX: false, enableMetalFX: false, disableESync: true),
              notes: "DX11 모드. ESync 비활성화 권장. 온라인 불가.",
              testedOn: "M1", gptkVersion: "1.1"),
    ]

    /// 게임 이름으로 호환성 정보 검색
    static func find(name: String) -> Entry? {
        entries.first { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }
    }

    /// Steam AppID로 검색
    static func find(steamAppID: String) -> Entry? {
        entries.first { $0.steamAppID == steamAppID }
    }

    /// 게임 이름 부분 일치 검색
    static func search(query: String) -> [Entry] {
        guard !query.isEmpty else { return entries }
        return entries.filter {
            $0.name.localizedCaseInsensitiveContains(query)
        }
    }
}
