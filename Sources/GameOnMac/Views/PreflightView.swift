import SwiftUI

/// 게임 실행 전 사전 검사 결과를 보여줍니다.
struct PreflightView: View {
    @Environment(\.dismiss) private var dismiss

    let issues: [GamePreflightCheck.Issue]
    let gameName: String
    let onLaunch: () -> Void

    private var errors: [GamePreflightCheck.Issue] { issues.filter { $0.severity == .error } }
    private var warnings: [GamePreflightCheck.Issue] { issues.filter { $0.severity == .warning } }
    private var canLaunch: Bool { errors.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            // 헤더
            HStack(spacing: 14) {
                Image(systemName: canLaunch ? "exclamationmark.triangle.fill" : "xmark.octagon.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(canLaunch ? .yellow : .red)

                VStack(alignment: .leading, spacing: 4) {
                    Text(canLaunch ? "Launch with Warnings" : "Cannot Launch")
                        .font(.title2.bold())
                    Text(gameName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(24)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !errors.isEmpty {
                        issueSection(title: "Errors", issues: errors, color: .red)
                    }
                    if !warnings.isEmpty {
                        issueSection(title: "Warnings", issues: warnings, color: .yellow)
                    }
                }
                .padding(20)
            }

            Divider()

            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)

                Spacer()

                if canLaunch {
                    Button("Launch Anyway") {
                        dismiss()
                        onLaunch()
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
        }
        .frame(minWidth: 440, minHeight: 260)
    }

    private func issueSection(
        title: String,
        issues: [GamePreflightCheck.Issue],
        color: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
                .textCase(.uppercase)

            ForEach(issues) { issue in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: color == .red ? "xmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(color)
                        .frame(width: 18)
                        .padding(.top, 1)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(issue.title)
                            .font(.subheadline.weight(.semibold))
                        Text(issue.message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(color.opacity(0.07))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }
}
