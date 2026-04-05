import SwiftUI

struct CompatibilityView: View {
    @Environment(RemoteCompatibilitySync.self) private var compatSync
    @State private var searchText = ""
    @State private var selectedRating: CompatibilityDB.Rating? = nil

    private var filtered: [CompatibilityDB.Entry] {
        compatSync.search(query: searchText).filter {
            selectedRating == nil || $0.rating == selectedRating
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // 필터 바
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FilterChip(label: "All", isSelected: selectedRating == nil) {
                        selectedRating = nil
                    }
                    ForEach(CompatibilityDB.Rating.allCases, id: \.self) { rating in
                        FilterChip(
                            label: "\(rating.emoji) \(rating.rawValue)",
                            isSelected: selectedRating == rating
                        ) {
                            selectedRating = selectedRating == rating ? nil : rating
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }

            Divider()

            if filtered.isEmpty {
                ContentUnavailableView.search(text: searchText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filtered, id: \.name) { entry in
                    CompatibilityRow(entry: entry)
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Compatibility DB (\(filtered.count))")
        .searchable(text: $searchText, prompt: "Search games…")
        .toolbar {
            ToolbarItem {
                if case .syncing = compatSync.state {
                    ProgressView().controlSize(.small)
                } else {
                    Button {
                        Task { await compatSync.sync() }
                    } label: {
                        Label("Sync", systemImage: "arrow.clockwise")
                    }
                    .help("Sync compatibility database")
                }
            }
        }
    }
}

private struct CompatibilityRow: View {
    let entry: CompatibilityDB.Entry
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 헤더 행
            HStack(spacing: 12) {
                // 레이팅 배지
                Text(entry.rating.emoji)
                    .font(.title2)
                    .frame(width: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.name)
                        .font(.headline)

                    HStack(spacing: 6) {
                        Text(entry.rating.rawValue)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ratingColor)

                        if let appID = entry.steamAppID {
                            Text("Steam #\(appID)")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }

                        Text("Tested: \(entry.testedOn)")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }

                Spacer()

                // 추천 옵션 미니 배지들
                optionBadges

                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.spring(duration: 0.25)) { isExpanded.toggle() } }
            .padding(.vertical, 10)

            // 펼쳐지는 상세 정보
            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    Divider()

                    // 노트
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle").foregroundStyle(.secondary).frame(width: 16)
                        Text(entry.notes)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    // 권장 설정
                    Text("Recommended Settings")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                        SettingRow("Metal HUD", value: entry.recommendedOptions.showMetalHUD)
                        SettingRow("DXR", value: entry.recommendedOptions.enableDXR)
                        SettingRow("AVX", value: entry.recommendedOptions.enableAVX)
                        SettingRow("MetalFX", value: entry.recommendedOptions.enableMetalFX)
                        SettingRow("ESync", value: !entry.recommendedOptions.disableESync)
                    }

                    // GPTK 버전
                    Text("Tested with GPTK \(entry.gptkVersion)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 48)
                .padding(.bottom, 10)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var ratingColor: Color {
        switch entry.rating {
        case .platinum: return .cyan
        case .gold:     return .yellow
        case .silver:   return .gray
        case .bronze:   return .orange
        case .broken:   return .red
        }
    }

    private var optionBadges: some View {
        HStack(spacing: 4) {
            if entry.recommendedOptions.enableAVX     { miniTag("AVX") }
            if entry.recommendedOptions.enableMetalFX { miniTag("FX") }
            if entry.recommendedOptions.enableDXR     { miniTag("DXR") }
        }
    }

    private func miniTag(_ s: String) -> some View {
        Text(s).font(.system(size: 8, weight: .bold))
            .padding(.horizontal, 4).padding(.vertical, 2)
            .background(Color.accentColor.opacity(0.15))
            .foregroundStyle(Color.accentColor)
            .clipShape(Capsule())
    }
}

private struct SettingRow: View {
    let label: String; let value: Bool
    init(_ label: String, value: Bool) { self.label = label; self.value = value }
    var body: some View {
        HStack {
            Image(systemName: value ? "checkmark.circle.fill" : "minus.circle")
                .foregroundStyle(value ? .green : .secondary)
                .font(.caption)
            Text(label).font(.caption).foregroundStyle(value ? .primary : .secondary)
            Spacer()
        }
    }
}

private struct FilterChip: View {
    let label: String; let isSelected: Bool; let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(isSelected ? Color.accentColor : Color.primary.opacity(0.08))
                .foregroundStyle(isSelected ? .white : .primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
