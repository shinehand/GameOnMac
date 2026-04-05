import SwiftUI

/// 메뉴바 아이템 — 실행 중인 게임 표시 및 빠른 실행
struct GameOnMacMenuBar: View {
    @Environment(GameLauncher.self) private var gameLauncher
    @Environment(GameLibrary.self) private var gameLibrary
    @Environment(WineBottleManager.self) private var wineBottleManager
    @Environment(GPTKManager.self) private var gptkManager

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // 앱 제목
            HStack {
                Image(systemName: "gamecontroller.fill")
                    .foregroundStyle(.blue)
                Text("GameOnMac")
                    .font(.headline)
                Spacer()
                // GPTK 상태 도트
                Circle()
                    .fill(gptkManager.isInstalled ? Color.green : Color.red)
                    .frame(width: 7, height: 7)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            Divider()
                .padding(.vertical, 2)

            // 실행 중인 게임
            let running = gameLibrary.games.filter { gameLauncher.isRunning(game: $0) }
            if !running.isEmpty {
                Text("Running")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)

                ForEach(running) { game in
                    HStack {
                        Circle().fill(Color.green).frame(width: 6, height: 6)
                        Text(game.name).font(.subheadline)
                        Spacer()
                        Button("Stop") {
                            gameLauncher.stop(game: game)
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.red)
                        .font(.caption)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 3)
                }

                Divider().padding(.vertical, 2)
            }

            // 최근 게임 (최대 5개)
            let recent = gameLibrary.games
                .filter { !gameLauncher.isRunning(game: $0) }
                .sorted { ($0.lastPlayed ?? .distantPast) > ($1.lastPlayed ?? .distantPast) }
                .prefix(5)

            if !recent.isEmpty {
                Text("Recent")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)

                ForEach(Array(recent)) { game in
                    Button {
                        launchGame(game)
                    } label: {
                        HStack {
                            Image(systemName: "play.fill")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .frame(width: 14)
                            Text(game.name)
                                .font(.subheadline)
                            Spacer()
                            if let played = game.lastPlayed {
                                Text(played.formatted(.relative(presentation: .named)))
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
            } else if gameLibrary.games.isEmpty {
                Text("No games in library")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
            }

            Divider().padding(.vertical, 2)

            // 앱 열기
            Button("Open GameOnMac…") {
                NSApp.activate(ignoringOtherApps: true)
                NSApp.windows.first?.makeKeyAndOrderFront(nil)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 3)

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 3)
            .padding(.bottom, 6)
        }
        .frame(width: 280)
    }

    private func launchGame(_ game: Game) {
        guard let bottle = wineBottleManager.bottles.first(where: { $0.id == game.bottleID }),
              let gptkPath = gptkManager.gptkPath
        else { return }

        Task {
            try? await gameLauncher.launch(game: game, bottle: bottle, gptkPath: gptkPath)
        }
    }
}
