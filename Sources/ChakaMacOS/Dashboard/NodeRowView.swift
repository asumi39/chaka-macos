import AppKit
import ChakaKit
import SwiftUI

/// Pure value-based 30pt node row (narrows SwiftUI Observation dependencies).
/// Preserves country flag emojis (🇺🇸 / 🇯🇵) and uses calm pill selection (no left accent bar).
struct NodeRowView: View {
    let l10n: L10n
    let node: NodeItem
    let tagLabel: String?
    let delayMs: Int?
    let isSelected: Bool
    let isBusy: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                if !node.flag.isEmpty {
                    Text(node.flag)
                        .font(.system(size: 13))
                        .frame(width: 18, alignment: .center)
                } else {
                    Image(systemName: "globe")
                        .font(ChakaFont.captionStrong)
                        .foregroundStyle(ChakaTheme.faint)
                        .frame(width: 18, alignment: .center)
                }

                HStack(spacing: 5) {
                    Text(node.displayTitle)
                        .font(isSelected ? ChakaFont.bodyStrong : ChakaFont.bodyMedium)
                        .foregroundStyle(isSelected ? ChakaTheme.porcelain : ChakaTheme.porcelain.opacity(0.92))
                        .lineLimit(1)

                    if node.isEncrypted {
                        Image(systemName: "lock.shield")
                            .font(ChakaFont.caption)
                            .foregroundStyle(ChakaTheme.faint)
                            .help(l10n.text(.enhancedEncryption))
                            .accessibilityLabel(l10n.text(.encrypted))
                    } else if let tagLabel, !tagLabel.isEmpty {
                        Text(tagLabel)
                            .font(ChakaFont.caption)
                            .foregroundStyle(ChakaTheme.faint)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                if let d = delayMs {
                    Text(d < 0 ? l10n.text(.timeout) : "\(d) ms")
                        .font(ChakaFont.caption.monospacedDigit())
                        .foregroundStyle(ChakaTheme.latencyColor(ms: d))
                        .fixedSize()
                }

                Image(systemName: "checkmark")
                    .font(ChakaFont.captionStrong)
                    .foregroundStyle(ChakaTheme.cobaltBright)
                    .opacity(isSelected ? 1 : 0)
                    .frame(width: 14, alignment: .center)
            }
            .padding(.horizontal, ChakaTheme.rowBleed)
            .frame(height: 30)
        }
        .buttonStyle(ChakaRowButtonStyle(selected: isSelected))
        .disabled(isBusy)
        .contextMenu {
            Button(l10n.text(.copyLineName)) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(node.name, forType: .string)
            }
        }
    }
}
