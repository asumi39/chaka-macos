import ChakaKit
import SwiftUI

struct BootstrapLoadingView: View {
    let l10n: L10n
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            if reduceMotion {
                ChakanaEmblem(trayState: .off, size: 40)
                    .opacity(0.85)
            } else {
                ChakanaEmblem(trayState: .off, size: 40)
                    .phaseAnimator([0.45, 1.0]) { content, phase in
                        content.opacity(phase)
                    } animation: { _ in
                        .easeInOut(duration: 1.0)
                    }
            }
            Text(l10n.text(.startingChaka))
                .font(ChakaFont.meta)
                .foregroundStyle(ChakaTheme.muted)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct BootstrapErrorView: View {
    let l10n: L10n
    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            ChakanaEmblem(trayState: .off, size: 40)
            Text(l10n.text(.couldNotReachService))
                .font(ChakaFont.headline)
                .foregroundStyle(ChakaTheme.porcelain)
            Text(message)
                .font(ChakaFont.meta)
                .foregroundStyle(ChakaTheme.muted)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
                .padding(.horizontal, 28)
            Button(l10n.text(.retry), action: onRetry)
                .buttonStyle(ChakaPrimaryButtonStyle(compact: false))
                .frame(width: 140)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
