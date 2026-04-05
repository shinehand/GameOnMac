import SwiftUI

struct SteamScanView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(WineBottleManager.self) private var wineBottleManager
    @Environment(GameLibrary.self) private var gameLibrary

    @State private var selectedBottleID: UUID?
    @State private var foundGames: [SteamGameScanner.SteamGame] = []
    @State private var selectedGameIDs: Set<String> = []
    @State private var hasScanned = false
    @State private var isScanning = false

    private let scanner = SteamGameScanner()

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 14) {
                Image(systemName: "magnifyingglass.circle.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(.purple)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Import Steam Games")
                        .font(.title2.bold())
                    Text("Scan a bottle for installed Steam games and add them to your library.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding([.horizontal, .top], 24)
            .padding(.bottom, 16)

            Divider()

            // Bottle picker
            HStack(spacing: 12) {
                Picker("Bottle", selection: $selectedBottleID) {
                    Text("Select a bottle…").tag(nil as UUID?)
                    ForEach(wineBottleManager.bottles) { bottle in
                        Text(bottle.name).tag(Optional(bottle.id))
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 260)

                Button(action: scan) {
                    if isScanning {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Scanning…")
                        }
                    } else {
                        Label("Scan", systemImage: "arrow.clockwise")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(selectedBottleID == nil || isScanning)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)

            Divider()

            // Results
            if !hasScanned {
                ContentUnavailableView(
                    "Select a Bottle and Scan",
                    systemImage: "tray.and.arrow.down",
                    description: Text("GameOnMac will look for installed Steam games inside the bottle's Wine prefix.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if foundGames.isEmpty {
                ContentUnavailableView(
                    "No Steam Games Found",
                    systemImage: "gamecontroller",
                    description: Text("Make sure Steam is installed and at least one game is downloaded in this bottle.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(foundGames, id: \.appID, selection: $selectedGameIDs) { game in
                    HStack(spacing: 12) {
                        Image(systemName: selectedGameIDs.contains(game.appID)
                              ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selectedGameIDs.contains(game.appID) ? .blue : .secondary)
                            .font(.title3)
                            .onTapGesture { toggleSelection(game.appID) }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(game.name)
                                .font(.headline)
                            Text(game.executablePath)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Text("ID: \(game.appID)")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { toggleSelection(game.appID) }
                    .padding(.vertical, 2)
                }
                .listStyle(.plain)
            }

            Divider()

            // Footer
            HStack {
                if hasScanned && !foundGames.isEmpty {
                    Button("Select All") {
                        selectedGameIDs = Set(foundGames.map(\.appID))
                    }
                    .buttonStyle(.bordered)

                    Text("\(selectedGameIDs.count) of \(foundGames.count) selected")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)

                Button("Add to Library") {
                    addSelectedGames()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedGameIDs.isEmpty)
                .keyboardShortcut(.defaultAction)
            }
            .padding(20)
        }
        .frame(minWidth: 600, minHeight: 460)
    }

    private func scan() {
        guard let id = selectedBottleID,
              let bottle = wineBottleManager.bottles.first(where: { $0.id == id })
        else { return }

        isScanning = true
        hasScanned = false
        foundGames = []
        selectedGameIDs = []

        Task.detached(priority: .userInitiated) {
            let games = SteamGameScanner().scan(bottle: bottle)
            await MainActor.run {
                foundGames = games
                selectedGameIDs = Set(games.map(\.appID))
                hasScanned = true
                isScanning = false
            }
        }
    }

    private func toggleSelection(_ appID: String) {
        if selectedGameIDs.contains(appID) {
            selectedGameIDs.remove(appID)
        } else {
            selectedGameIDs.insert(appID)
        }
    }

    private func addSelectedGames() {
        guard let bottleID = selectedBottleID else { return }
        let toAdd = foundGames.filter { selectedGameIDs.contains($0.appID) }

        for steamGame in toAdd {
            // 이미 라이브러리에 있는 게임은 스킵
            guard !gameLibrary.games.contains(where: { $0.name == steamGame.name }) else { continue }
            let game = Game(
                name: steamGame.name,
                executablePath: steamGame.executablePath,
                bottleID: bottleID
            )
            gameLibrary.addGame(game)
        }
    }
}
