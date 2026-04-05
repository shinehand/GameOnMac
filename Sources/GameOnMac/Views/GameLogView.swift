import SwiftUI

struct GameLogView: View {
    @Environment(GameLogManager.self) private var logManager

    let game: Game

    @State private var filterLevel: GameLogManager.LogEntry.Level? = nil
    @State private var searchText = ""
    @State private var autoScroll = true

    private var entries: [GameLogManager.LogEntry] {
        logManager.logs(for: game.id).filter { entry in
            (filterLevel == nil || entry.level == filterLevel) &&
            (searchText.isEmpty || entry.line.localizedCaseInsensitiveContains(searchText))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // 툴바
            HStack(spacing: 10) {
                // 레벨 필터
                Picker("Level", selection: $filterLevel) {
                    Text("All").tag(nil as GameLogManager.LogEntry.Level?)
                    Text("Info").tag(Optional(GameLogManager.LogEntry.Level.info))
                    Text("Warn").tag(Optional(GameLogManager.LogEntry.Level.warning))
                    Text("Error").tag(Optional(GameLogManager.LogEntry.Level.error))
                }
                .pickerStyle(.segmented)
                .frame(width: 220)

                TextField("Filter…", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)

                Spacer()

                Toggle("Auto-scroll", isOn: $autoScroll)
                    .toggleStyle(.checkbox)
                    .font(.caption)

                Button("Clear") { logManager.clearLogs(for: game.id) }
                    .buttonStyle(.bordered)

                Button {
                    let text = logManager.exportLogs(for: game.id)
                    let panel = NSSavePanel()
                    panel.nameFieldStringValue = "\(game.name)-log.txt"
                    panel.allowedContentTypes = [.plainText]
                    if panel.runModal() == .OK, let url = panel.url {
                        try? text.write(to: url, atomically: true, encoding: .utf8)
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
                .help("Export log")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.03))

            Divider()

            if entries.isEmpty {
                ContentUnavailableView(
                    "No Log Entries",
                    systemImage: "doc.text",
                    description: Text(logManager.activeGameIDs.contains(game.id)
                        ? "Game is running — logs will appear here."
                        : "Launch the game to capture Wine output.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 1) {
                            ForEach(entries) { entry in
                                LogRow(entry: entry)
                                    .id(entry.id)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                    }
                    .onChange(of: entries.count) {
                        if autoScroll, let last = entries.last {
                            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }
            }

            // 상태 바
            HStack {
                if logManager.activeGameIDs.contains(game.id) {
                    HStack(spacing: 5) {
                        Circle().fill(Color.green).frame(width: 6, height: 6)
                        Text("Running").font(.caption2)
                    }
                }
                Text("\(entries.count) lines")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.03))
        }
    }
}

private struct LogRow: View {
    let entry: GameLogManager.LogEntry

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            // 레벨 인디케이터
            RoundedRectangle(cornerRadius: 1.5)
                .fill(levelColor)
                .frame(width: 3)
                .padding(.vertical, 1)

            VStack(alignment: .leading, spacing: 0) {
                Text(entry.timestamp.formatted(.dateTime.hour().minute().second()))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.tertiary)
                Text(entry.line)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(levelColor.opacity(entry.level == .info ? 0.85 : 1.0))
                    .textSelection(.enabled)
                    .lineLimit(5)
            }
        }
        .padding(.vertical, 2)
        .padding(.horizontal, 4)
        .background(entry.level == .error ? Color.red.opacity(0.06) :
                    entry.level == .warning ? Color.yellow.opacity(0.04) : .clear)
    }

    private var levelColor: Color {
        switch entry.level {
        case .info:    return .primary
        case .warning: return .yellow
        case .error:   return .red
        }
    }
}
