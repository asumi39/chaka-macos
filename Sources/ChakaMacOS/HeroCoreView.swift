import ChakaKit
import SwiftUI

/// Compact architectural Connection Control Deck (~62pt tall).
/// Single unambiguous primary CTA, machined status dial reflecting 3-state Chakana fidelity.
struct HeroCoreView: View {
    let l10n: L10n
    let trayState: TrayState
    let title: String
    let subtitle: String
    let activeTailnetName: String?
    let modeLabel: String
    let activeDelay: Int?
    let isConnected: Bool
    let isBusy: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var ringColor: Color {
        switch trayState {
        case .off: return ChakaTheme.hairlineStrong
        case .proxy: return ChakaTheme.cobalt
        case .proxyTailnet: return ChakaTheme.glacier
        }
    }

    private var wellFill: Color {
        switch trayState {
        case .off: return ChakaTheme.wellRecessed
        case .proxy: return ChakaTheme.cobaltSoft
        case .proxyTailnet: return ChakaTheme.glacierSoft
        }
    }

    var body: some View {
        ChakaCard(padding: 10, cornerRadius: ChakaTheme.radiusCard) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(wellFill)
                        .frame(width: 40, height: 40)
                        .overlay(
                            Circle()
                                .strokeBorder(ringColor, lineWidth: trayState == .off ? 1 : 1.5)
                        )

                    if isBusy {
                        ProgressView()
                            .controlSize(.small)
                            .tint(ChakaTheme.porcelain)
                    } else {
                        ChakanaEmblem(trayState: trayState, size: 22)
                    }
                }
                .animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.12), value: trayState)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(ChakaFont.headline)
                            .foregroundStyle(ChakaTheme.porcelain)

                        if let tailnet = activeTailnetName, isConnected {
                            Text(tailnet)
                                .font(ChakaFont.captionStrong)
                                .foregroundStyle(ChakaTheme.glacier)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(
                                    RoundedRectangle(cornerRadius: ChakaTheme.radiusInner)
                                        .fill(ChakaTheme.glacierSoft)
                                )
                                .lineLimit(1)
                        }
                    }

                    HStack(spacing: 6) {
                        Text(subtitle)
                            .font(ChakaFont.meta)
                            .foregroundStyle(ChakaTheme.muted)
                            .lineLimit(1)

                        if isConnected {
                            Text(modeLabel)
                                .font(ChakaFont.caption)
                                .foregroundStyle(ChakaTheme.faint)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 3) {
                    if let delay = activeDelay, isConnected {
                        Text(delay > 0 ? "\(delay) ms" : l10n.text(.timeout))
                            .font(ChakaFont.captionStrong.monospacedDigit())
                            .foregroundStyle(ChakaTheme.latencyColor(for: delay))
                    }

                    if isConnected {
                        Button(l10n.text(.disconnect), action: action)
                            .buttonStyle(ChakaSecondaryButtonStyle(compact: true))
                            .disabled(isBusy)
                            .help(l10n.text(.heroDisconnectHelp))
                            .accessibilityValue("\(title). \(subtitle). \(modeLabel)")
                            .accessibilityHint(l10n.text(.heroDisconnectHint))
                    } else {
                        Button(l10n.text(.connect), action: action)
                            .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
                            .disabled(isBusy)
                            .help(l10n.text(.heroConnectHelp))
                            .accessibilityValue("\(title). \(subtitle). \(modeLabel)")
                            .accessibilityHint(l10n.text(.heroConnectHint))
                    }
                }
            }
        }
    }
}
