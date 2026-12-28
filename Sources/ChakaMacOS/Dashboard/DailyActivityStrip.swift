import ChakaKit
import SwiftUI

struct DailySlot: Identifiable, Sendable {
    let id: Int
    let point: DailyTrafficPoint?
}

struct DailyActivityStrip: View {
    let l10n: L10n
    let points: [DailyTrafficPoint]
    let expiry: String?
    let tint: Color
    @Binding var hoveredSlotID: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let peak = points.map { max(0, $0.totalBytes) }.max() ?? 0
        let slots = normalizedSlots(points)

        VStack(spacing: 3) {
            ZStack(alignment: .bottom) {
                Rectangle()
                    .fill(ChakaTheme.hairline)
                    .frame(height: 1)

                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(slots) { slot in
                        let bytes = max(0, slot.point?.totalBytes ?? 0)
                        let ratio = peak > 0 ? CGFloat(Double(bytes) / Double(peak)) : 0
                        let barHeight = bytes > 0 ? max(2, 11 * ratio) : 1
                        let isHovered = hoveredSlotID == slot.id

                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            UnevenRoundedRectangle(
                                topLeadingRadius: bytes > 0 ? 1.5 : 0,
                                bottomLeadingRadius: 0,
                                bottomTrailingRadius: 0,
                                topTrailingRadius: bytes > 0 ? 1.5 : 0
                            )
                            .fill(
                                bytes > 0
                                    ? (isHovered ? tint : tint.opacity(0.72))
                                    : (isHovered ? ChakaTheme.barEmptyHover : ChakaTheme.barEmpty)
                            )
                            .frame(height: barHeight)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: isHovered)
                        }
                        .frame(maxWidth: .infinity, maxHeight: 12)
                        .contentShape(Rectangle())
                        .onHover { hovering in
                            if hovering {
                                hoveredSlotID = slot.id
                            } else if hoveredSlotID == slot.id {
                                hoveredSlotID = nil
                            }
                        }
                    }
                }
                .frame(height: 12)
            }
            .frame(height: 12)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(l10n.text(.traffic14dA11y))
            .accessibilityValue(
                peak > 0
                    ? l10n.format(.peakDailyUsageA11y, ByteFormat.human(peak))
                    : l10n.text(.noRecentUsage)
            )

            HStack {
                if let sid = hoveredSlotID, let slot = slots.first(where: { $0.id == sid }) {
                    if let point = slot.point {
                        HStack(spacing: 6) {
                            Text(shortDateLabel(point.day))
                                .font(ChakaFont.caption.monospacedDigit())
                                .foregroundStyle(ChakaTheme.faint)
                            Text(ByteFormat.human(point.totalBytes))
                                .font(ChakaFont.captionStrong.monospacedDigit())
                                .foregroundStyle(ChakaTheme.porcelain)
                        }
                    } else {
                        Text(l10n.text(.noData))
                            .font(ChakaFont.caption)
                            .foregroundStyle(ChakaTheme.muted)
                    }
                } else {
                    Text(expiry.flatMap { $0.isEmpty ? nil : l10n.format(.expiresPrefix, $0) } ?? l10n.text(.thisMonth))
                        .font(ChakaFont.caption.monospacedDigit())
                        .foregroundStyle(ChakaTheme.faint)
                        .lineLimit(1)
                }

                Spacer()

                Text(peak > 0 ? l10n.format(.peakPrefix, ByteFormat.human(peak)) : l10n.text(.noUsageYet))
                    .font(ChakaFont.caption.monospacedDigit())
                    .foregroundStyle(ChakaTheme.faint)
                    .lineLimit(1)
            }
        }
    }

    private func normalizedSlots(_ raw: [DailyTrafficPoint]) -> [DailySlot] {
        let count = 14
        let padded: [DailyTrafficPoint?]
        if raw.count >= count {
            padded = Array(raw.suffix(count)).map { Optional($0) }
        } else {
            padded = Array<DailyTrafficPoint?>(repeating: nil, count: count - raw.count) + raw.map { Optional($0) }
        }
        return padded.enumerated().map { DailySlot(id: $0.offset, point: $0.element) }
    }

    private func shortDateLabel(_ raw: String) -> String {
        let parts = raw.split(separator: "-")
        return parts.count == 3 ? "\(parts[1])-\(parts[2])" : raw
    }
}
