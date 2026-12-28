import ChakaKit
import SwiftUI

/// Fixed-height 60pt Hero Connection Deck (sole elevated card on the Dashboard).
/// Bare 32pt Chakana mark, zero duplicate mode label, zero height bounce.
struct HeroCoreView: View {
    let l10n: L10n
    let trayState: TrayState
    let title: String
    let subtitle: String
    let activeTailnetName: String?
    let activeDelay: Int?
    let isConnected: Bool
    let isBusy: Bool
    let onToggle: () -> Void

    var body: some View {
        ChakaCard(padding: 0, cornerRadius: ChakaTheme.radiusCard) {
            HStack(spacing: 11) {
                ZStack {
                    if isBusy {
                        ProgressView()
                            .controlSize(.small)
                            .tint(ChakaTheme.porcelain)
                    } else {
                        ChakanaEmblem(trayState: trayState, size: 32)
                    }
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(ChakaFont.headline)
                            .foregroundStyle(ChakaTheme.porcelain)
                            .lineLimit(1)

                        if isConnected, let tailnet = activeTailnetName, !tailnet.isEmpty {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(ChakaTheme.glacier)
                                    .frame(width: 5, height: 5)
                                Text(tailnet)
                                    .font(ChakaFont.captionStrong)
                                    .foregroundStyle(ChakaTheme.glacier)
                                    .lineLimit(1)
                            }
                        }
                    }

                    HStack(spacing: 6) {
                        Text(subtitle)
                            .font(ChakaFont.meta)
                            .foregroundStyle(ChakaTheme.muted)
                            .lineLimit(1)

                        if isConnected, let d = activeDelay, d != 0 {
                            Text(d < 0 ? l10n.text(.timeout) : "\(d) ms")
                                .font(ChakaFont.captionStrong.monospacedDigit())
                                .foregroundStyle(ChakaTheme.latencyColor(ms: d))
                                .fixedSize()
                        }
                    }
                }

                Spacer(minLength: 6)

                if isConnected {
                    Button(l10n.text(.disconnect), action: onToggle)
                        .buttonStyle(ChakaSecondaryButtonStyle(compact: true))
                        .disabled(isBusy)
                        .help(l10n.text(.heroDisconnectHelp))
                } else {
                    Button(l10n.text(.connect), action: onToggle)
                        .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
                        .disabled(isBusy)
                        .help(l10n.text(.heroConnectHelp))
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 60)
        }
        .accessibilityElement(children: .contain)
    }
}
