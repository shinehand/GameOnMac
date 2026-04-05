import SwiftUI

struct LibraryView: View {
    @Environment(GameLibrary.self) private var gameLibrary
    @State private var showingAddGame = false

    private let columns = [
        GridItem(.adaptive(minimum: 240, maximum: 340), spacing: 20)
    ]

    var body: some View {
        ScrollView {
            if gameLibrary.games.isEmpty {
                ContentUnavailableView(
                    "No Games Yet",
                    systemImage: "arcade.stick.console",
                    description: Text("Add a Windows executable and pair it with a bottle to start launching games.")
                )
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(32)
            } else {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(gameLibrary.games) { game in
                        GameCardView(game: game)
                    }
                }
                .padding(24)
            }
        }
        .navigationTitle("Library")
        .toolbar {
            ToolbarItem {
                Button {
                    showingAddGame = true
                } label: {
                    Label("Add Game", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingAddGame) {
            AddGameView()
                .frame(minWidth: 540, minHeight: 560)
        }
    }
}
