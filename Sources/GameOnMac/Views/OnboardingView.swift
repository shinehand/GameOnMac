import SwiftUI

struct OnboardingView: View {
    @Environment(GPTKManager.self) private var gptkManager

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Game Porting Toolkit Required")
                .font(.largeTitle.bold())

            Text("GameOnMac relies on Apple's Game Porting Toolkit to provide the Wine-based translation layer needed to launch Windows games on macOS. Install it once with Homebrew, then return here and re-check the installation.")
                .font(.body)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 10) {
                Text("Install with Homebrew")
                    .font(.headline)

                ScrollView {
                    Text(gptkManager.installInstructions)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                }
                .frame(maxHeight: 260)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.16))
                )
            }

            HStack {
                Button("Check Again") {
                    Task {
                        await gptkManager.checkInstallation()
                    }
                }
                .buttonStyle(.borderedProminent)

                Link(
                    "Apple Documentation",
                    destination: URL(string: "https://developer.apple.com/gaming/game-porting-toolkit/")!
                )
            }

            Spacer()
        }
        .padding(28)
    }
}
