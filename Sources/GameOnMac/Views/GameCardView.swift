import SwiftUI

struct GameCardView: View {
    @Environment(GPTKManager.self) private var gptkManager
    @Environment(WineBottleManager.self) private var wineBottleManager
    @Environment(GameLibrary.self) private var gameLibrary
    @Environment(GameLauncher.self) private var gameLauncher

    let game: Game

    @State private var errorMessage: String?
    @State private var isHovered = false
    @State private var pulseAnimation = false

    private var isRunning: Bool { gameLauncher.isRunning(game: game) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 상단: 게임 이름 + 실행 상태
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(game.name)
                        .font(.headline)
                        .lineLimit(2)

                    Text(lastPlayedText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if isRunning {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)
                        .scaleEffect(pulseAnimation ? 1.4 : 1.0)
                        .animation(
                            .easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                            value: pulseAnimation
                        )
                        .onAppear { pulseAnimation = true }
                        .onDisappear { pulseAnimation = false }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)

            Spacer(minLength: 10)

            // 실행 경로
            Text(game.executablePath)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 16)

            // 옵션 배지
            if hasAnyOption {
                optionBadges
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
            }

            Spacer(minLength: 12)

            Divider()
                .padding(.horizontal, 16)

            // 버튼 영역
            HStack(spacing: 8) {
                Spacer()

                if isRunning {
                    Button(action: toggleLaunch) {
                        Label("Stop", systemImage: "stop.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(minWidth: 80)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                } else {
                    Button(action: toggleLaunch) {
                        Label("Play", systemImage: "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(minWidth: 80)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, minHeight: 180, alignment: .topLeading)
        .background(cardBackground)
        .overlay(cardBorder)
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .animation(.spring(duration: 0.2), value: isHovered)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button {
                toggleLaunch()
            } label: {
                Label(isRunning ? "Stop" : "Play", systemImage: isRunning ? "stop.fill" : "play.fill")
            }

            Divider()

            Button(role: .destructive) {
                gameLibrary.removeGame(game)
            } label: {
                Label("Remove from Library", systemImage: "trash")
            }
        }
        .alert("Unable to Launch", isPresented: errorBinding) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "Unknown error")
        }
    }

    // MARK: - Sub views

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(isRunning
                  ? Color.green.opacity(0.07)
                  : Color.primary.opacity(isHovered ? 0.07 : 0.04))
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(
                isRunning
                    ? Color.green.opacity(0.4)
                    : Color.secondary.opacity(isHovered ? 0.30 : 0.14),
                lineWidth: isRunning ? 1.5 : 1
            )
    }

    private var optionBadges: some View {
        HStack(spacing: 4) {
            if game.launchOptions.showMetalHUD  { badge("HUD") }
            if game.launchOptions.enableDXR     { badge("DXR") }
            if game.launchOptions.enableAVX     { badge("AVX") }
            if game.launchOptions.enableMetalFX { badge("MetalFX") }
        }
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Color.accentColor.opacity(0.15))
            .foregroundStyle(Color.accentColor)
            .clipShape(Capsule())
    }

    // MARK: - Helpers

    private var hasAnyOption: Bool {
        game.launchOptions.showMetalHUD ||
        game.launchOptions.enableDXR ||
        game.launchOptions.enableAVX ||
        game.launchOptions.enableMetalFX
    }

    private var lastPlayedText: String {
        guard let lastPlayed = game.lastPlayed else { return "Never played" }
        return "Played \(lastPlayed.formatted(.relative(presentation: .named)))"
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private func toggleLaunch() {
        if isRunning {
            gameLauncher.stop(game: game)
            return
        }

        guard let bottle = wineBottleManager.bottles.first(where: { $0.id == game.bottleID }) else {
            errorMessage = "The bottle for this game no longer exists."
            return
        }
        guard let gptkPath = gptkManager.gptkPath else {
            errorMessage = "Game Porting Toolkit is not installed."
            return
        }

        Task {
            do {
                try await gameLauncher.launch(game: game, bottle: bottle, gptkPath: gptkPath)
                var updated = game
                updated.lastPlayed = Date()
                gameLibrary.updateGame(updated)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
