import ChakaKit
import SwiftUI

/// Compact architectural Connection Control Deck (~62pt tall).
/// Replaces oversized glowing orbs with a flat machined obsidian dial and crisp status hierarchy.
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

    @State private var isDialHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var ringColor: Color {
        switch trayState {
        case .off: return isDialHovered ? ChakaTheme.muted.opacity(0.6) : ChakaTheme.hairlineStrong
        case .proxy: return ChakaTheme.cobalt
        case .proxyTailnet: return ChakaTheme.glacier
        }
    }

    private var wellFill: Color {
        switch trayState {
        case .off: return isDialHovered ? ChakaTheme.surfaceHover : Color.white.opacity(0.04)
        case .proxy: return ChakaTheme.cobaltSoft
        case .proxyTailnet: return ChakaTheme.glacierSoft
        }
    }

    var body: some View {
        ChakaCard(padding: 10, cornerRadius: ChakaTheme.radiusCard) {
            HStack(spacing: 12) {
                Button(action: action) {
                    ZStack {
                        Circle()
                            .fill(wellFill)
                            .frame(width: 42, height: 42)
                            .overlay(
                                Circle()
                                    .strokeBorder(ringColor, lineWidth: trayState == .off ? 1 : 1.5)
                            )

                        if isBusy {
                            ProgressView()
                                .controlSize(.small)
                                .tint(ChakaTheme.porcelain)
                        } else {
                            ChakanaEmblem(trayState: trayState, size: 24)
                        }
                    }
                    .contentShape(Circle())
                    .scaleEffect(!reduceMotion && isDialHovered ? 1.03 : 1.0)
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .onHover { isDialHovered = $0 }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isDialHovered)
                .help(isConnected ? l10n.text(.heroDisconnectHelp) : l10n.text(.heroConnectHelp))
                .accessibilityLabel(isConnected ? l10n.text(.disconnect) : l10n.text(.connect))
                .accessibilityValue("\(title). \(subtitle). \(modeLabel)")
                .accessibilityHint(isConnected ? l10n.text(.heroDisconnectHint) : l10n.text(.heroConnectHint))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(ChakaTheme.porcelain)

                        if let tailnet = activeTailnetName, isConnected {
                            Text(tailnet)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(ChakaTheme.glacier)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(
                                    RoundedRectangle(cornerRadius: 5)
                                        .fill(ChakaTheme.glacierSoft)
                                )
                                .lineLimit(1)
                        }
                    }

                    HStack(spacing: 6) {
                        Text(subtitle)
                            .font(.system(size: 12))
                            .foregroundStyle(ChakaTheme.muted)
                            .lineLimit(1)

                        if isConnected {
                            Text(modeLabel)
                                .font(.system(size: 11))
                                .foregroundStyle(ChakaTheme.faint)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 2) {
                    if let delay = activeDelay, isConnected {
                        Text(delay > 0 ? "\(delay) ms" : l10n.text(.timeout))
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundStyle(ChakaTheme.latencyColor(for: delay))
                    }

                    Button(action: action) {
                        Text(isConnected ? l10n.text(.disconnect) : l10n.text(.connect))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(isConnected ? ChakaTheme.muted : ChakaTheme.porcelain)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(isConnected ? ChakaTheme.surfaceHover : ChakaTheme.cobaltFill)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(isConnected ? ChakaTheme.hairline : Color.clear, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)
                }
            }
        }
    }
}
