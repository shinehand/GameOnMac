import SwiftUI

struct GameCardView: View {
    @Environment(GPTKManager.self) private var gptkManager
    @Environment(WineBottleManager.self) private var wineBottleManager
    @Environment(GameLibrary.self) private var gameLibrary
    @Environment(GameLauncher.self) private var gameLauncher

    let game: Game

    @State private var errorMessage: String?

    var body: some View {
        let isRunning = gameLauncher.isRunning(game: game)

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(game.name)
                        .font(.headline)
                        .bold()

                    Text(lastPlayedText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if isRunning {
                    Label("Running", systemImage: "circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                        .labelStyle(.titleAndIcon)
                }
            }

            Text(game.executablePath)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(2)

            Spacer(minLength: 0)

            HStack {
                Spacer()

                if isRunning {
                    Button(action: toggleLaunch) {
                        Label("Stop", systemImage: "stop.fill")
                            .frame(minWidth: 90)
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button(action: toggleLaunch) {
                        Label("Play", systemImage: "play.fill")
                            .frame(minWidth: 90)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 180, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.secondary.opacity(0.16))
        )
        .alert("Unable to Launch", isPresented: errorBinding) {
            Button("OK", role: .cancel) {
                errorMessage = nil
            }
        } message: {
            Text(errorMessage ?? "Unknown error")
        }
    }

    private var lastPlayedText: String {
        guard let lastPlayed = game.lastPlayed else {
            return "Never played"
        }

        return "Last played \(lastPlayed.formatted(date: .abbreviated, time: .shortened))"
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { newValue in
                if !newValue {
                    errorMessage = nil
                }
            }
        )
    }

    private func toggleLaunch() {
        if gameLauncher.isRunning(game: game) {
            gameLauncher.stop(game: game)
            return
        }

        guard let bottle = wineBottleManager.bottles.first(where: { $0.id == game.bottleID }) else {
            errorMessage = "The bottle for this game no longer exists."
            return
        }

        guard let gptkPath = gptkManager.gptkPath else {
            errorMessage = "Game Porting Toolkit could not be found."
            return
        }

        Task {
            do {
                try await gameLauncher.launch(game: game, bottle: bottle, gptkPath: gptkPath)
                var updatedGame = game
                updatedGame.lastPlayed = Date()
                gameLibrary.updateGame(updatedGame)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
