import AppKit
import ChakaKit
import SwiftUI

struct TailnetWaitingCard: View {
    let l10n: L10n
    let authURL: String?

    @State private var copiedLink = false
    @State private var copyTask: Task<Void, Never>? = nil

    var body: some View {
        ChakaCard(padding: 18, cornerRadius: ChakaTheme.radiusCard) {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.small)
                    .tint(ChakaTheme.glacier)

                VStack(spacing: 4) {
                    Text(l10n.text(.waitingForTailscaleSignIn))
                        .font(ChakaFont.bodyStrong)
                        .foregroundStyle(ChakaTheme.porcelain)
                    Text(l10n.text(.waitingForTailscaleSignInBody))
                        .font(ChakaFont.meta)
                        .foregroundStyle(ChakaTheme.muted)
                        .multilineTextAlignment(.center)
                }

                if let authURL, let url = URL(string: authURL) {
                    HStack(spacing: 8) {
                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.up.right.square")
                                    .font(ChakaFont.captionStrong)
                                Text(l10n.text(.openBrowser))
                            }
                        }
                        .buttonStyle(ChakaPrimaryButtonStyle(compact: true))

                        Button {
                            copyLink(authURL)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: copiedLink ? "checkmark" : "doc.on.doc")
                                    .font(ChakaFont.captionStrong)
                                Text(copiedLink ? l10n.text(.copied) : l10n.text(.copyLink))
                            }
                        }
                        .buttonStyle(ChakaSecondaryButtonStyle(compact: true))
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .onDisappear {
            copyTask?.cancel()
        }
    }

    private func copyLink(_ raw: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(raw, forType: .string)
        copiedLink = true
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            copiedLink = false
        }
    }
}
