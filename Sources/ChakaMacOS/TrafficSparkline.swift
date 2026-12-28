import ChakaKit
import SwiftUI

/// Quiet, data-honest monthly quota card with a flat solid bar and scaled 14-day column strip.
struct TrafficSparklineCard: View {
    let l10n: L10n
    let account: AccountInfo
    let isBusy: Bool
    let onRefresh: () -> Void

    @State private var hoveredDayIndex: Int? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let q = account.quota
        let series = account.dailyTraffic ?? []
        let totalLabel = q.isUnlimited ? l10n.text(.unlimited) : q.totalLabel
        let barColor: Color = q.isOverQuota
            ? ChakaTheme.danger
            : (q.fraction >= 0.85 ? ChakaTheme.warning : ChakaTheme.cobalt)

        ChakaCard(padding: 10, cornerRadius: ChakaTheme.radiusCard) {
            VStack(spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(q.usedLabel)
                        .font(ChakaFont.headline.monospacedDigit())
                        .foregroundStyle(q.isOverQuota ? ChakaTheme.danger : ChakaTheme.porcelain)

                    Text("/ \(totalLabel)")
                        .font(ChakaFont.meta.monospacedDigit())
                        .foregroundStyle(ChakaTheme.muted)

                    Spacer()

                    if !q.isUnlimited {
                        Text(q.percentLabel)
                            .font(ChakaFont.captionStrong.monospacedDigit())
                            .foregroundStyle(q.isOverQuota ? ChakaTheme.danger : ChakaTheme.faint)
                    }

                    Button(l10n.text(.refreshUsage), systemImage: "arrow.clockwise", action: onRefresh)
                        .labelStyle(.iconOnly)
                        .font(ChakaFont.captionStrong)
                        .buttonStyle(ChakaIconButtonStyle(size: 22))
                        .disabled(isBusy)
                        .help(l10n.text(.refreshUsageHelp))
                }

                if !q.isUnlimited {
                    Capsule()
                        .fill(ChakaTheme.trackMuted)
                        .frame(height: 3)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(barColor)
                                .scaleEffect(x: q.usedBytes == 0 ? 0 : max(0.004, q.fraction), y: 1, anchor: .leading)
                                .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: q.fraction)
                        }
                        .clipShape(Capsule())
                        .accessibilityElement()
                        .accessibilityLabel(l10n.text(.monthlyQuotaUsed))
                        .accessibilityValue("\(q.percentLabel), \(q.usedLabel) / \(totalLabel)")
                }

                DailyActivityStrip(
                    l10n: l10n,
                    points: series,
                    expiry: account.expiresAt,
                    tint: q.isOverQuota ? ChakaTheme.danger : ChakaTheme.cobalt,
                    hoveredIndex: $hoveredDayIndex
                )
                .padding(.top, 2)
            }
        }
    }
}

private struct DailyActivityStrip: View {
    let l10n: L10n
    let points: [DailyTrafficPoint]
    let expiry: String?
    let tint: Color
    @Binding var hoveredIndex: Int?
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
                    ForEach(Array(slots.enumerated()), id: \.offset) { idx, item in
                        let bytes = max(0, item?.totalBytes ?? 0)
                        let ratio = peak > 0 ? CGFloat(Double(bytes) / Double(peak)) : 0
                        let barHeight = bytes > 0 ? max(2, 13 * ratio) : 1
                        let isHovered = hoveredIndex == idx

                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            UnevenRoundedRectangle(
                                topLeadingRadius: bytes > 0 ? 2 : 0,
                                bottomLeadingRadius: 0,
                                bottomTrailingRadius: 0,
                                topTrailingRadius: bytes > 0 ? 2 : 0
                            )
                            .fill(
                                bytes > 0
                                    ? (isHovered ? tint : tint.opacity(0.68))
                                    : (isHovered ? ChakaTheme.barEmptyHover : ChakaTheme.barEmpty)
                            )
                            .frame(height: barHeight)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: isHovered)
                        }
                        .frame(maxWidth: .infinity, maxHeight: 14)
                        .contentShape(Rectangle())
                        .onHover { hovering in
                            if hovering {
                                hoveredIndex = idx
                            } else if hoveredIndex == idx {
                                hoveredIndex = nil
                            }
                        }
                    }
                }
                .frame(height: 14)
            }
            .frame(height: 14)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(l10n.text(.traffic14dA11y))
            .accessibilityValue(
                peak > 0
                    ? l10n.format(.peakDailyUsageA11y, ByteFormat.human(peak))
                    : l10n.text(.noRecentUsage)
            )

            HStack {
                if let idx = hoveredIndex, idx >= 0, idx < slots.count {
                    if let point = slots[idx] {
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

    private func normalizedSlots(_ raw: [DailyTrafficPoint]) -> [DailyTrafficPoint?] {
        let count = 14
        if raw.count >= count {
            return Array(raw.suffix(count)).map { Optional($0) }
        }
        let pad = Array<DailyTrafficPoint?>(repeating: nil, count: count - raw.count)
        return pad + raw.map { Optional($0) }
    }

    private func shortDateLabel(_ raw: String) -> String {
        let parts = raw.split(separator: "-")
        if parts.count == 3 {
            return "\(parts[1])-\(parts[2])"
        }
        return raw
    }
}
