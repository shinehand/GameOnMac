import SwiftUI

struct LibraryView: View {
    @Environment(GameLibrary.self) private var gameLibrary
    @Environment(WineBottleManager.self) private var wineBottleManager

    @State private var showingAddGame = false
    @State private var showingSteamScan = false
    @State private var searchText = ""

    private let columns = [
        GridItem(.adaptive(minimum: 240, maximum: 340), spacing: 20)
    ]

    private var filteredGames: [Game] {
        guard !searchText.isEmpty else { return gameLibrary.games }
        return gameLibrary.games.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        ScrollView {
            if gameLibrary.games.isEmpty {
                ContentUnavailableView(
                    "No Games Yet",
                    systemImage: "arcade.stick.console",
                    description: Text("Add a Windows executable or import games from Steam.")
                )
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(32)
            } else if filteredGames.isEmpty {
                ContentUnavailableView.search(text: searchText)
                    .frame(maxWidth: .infinity, minHeight: 240)
                    .padding(32)
            } else {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(filteredGames) { game in
                        GameCardView(game: game)
                    }
                }
                .padding(24)
            }
        }
        .navigationTitle("Library")
        .searchable(text: $searchText, prompt: "Search games…")
        .toolbar {
            ToolbarItemGroup {
                // Steam 게임 임포트
                Button {
                    showingSteamScan = true
                } label: {
                    Label("Import from Steam", systemImage: "arrow.down.doc")
                }
                .help("Scan a bottle for installed Steam games")
                .disabled(wineBottleManager.bottles.isEmpty)

                // 수동 게임 추가
                Button {
                    showingAddGame = true
                } label: {
                    Label("Add Game", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingAddGame) {
            AddGameView()
                .frame(minWidth: 540, minHeight: 480)
        }
        .sheet(isPresented: $showingSteamScan) {
            SteamScanView()
        }
    }
}
