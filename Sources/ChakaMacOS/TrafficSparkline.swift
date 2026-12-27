import ChakaKit
import SwiftUI

/// Quiet, data-honest monthly quota card with a flat solid bar and scaled 14-day column strip.
struct TrafficSparklineCard: View {
    let l10n: L10n
    let account: AccountInfo
    let isBusy: Bool
    let onRefresh: () -> Void

    @State private var hoveredDayIndex: Int? = nil

    var body: some View {
        let q = account.quota
        let series = account.dailyTraffic ?? []
        let totalLabel = q.isUnlimited ? l10n.text(.unlimited) : q.totalLabel
        let barColor: Color = q.isOverQuota
            ? ChakaTheme.danger
            : (q.fraction >= 0.85 ? ChakaTheme.warning : ChakaTheme.cobalt)

        ChakaCard(padding: 10, cornerRadius: ChakaTheme.radiusCard) {
            VStack(spacing: 6) {
                // Quota headline row
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(q.usedLabel)
                        .font(.system(size: 15, weight: .semibold).monospacedDigit())
                        .foregroundStyle(q.isOverQuota ? ChakaTheme.danger : ChakaTheme.porcelain)

                    Text("/ \(totalLabel)")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(ChakaTheme.muted)

                    Spacer()

                    if !q.isUnlimited {
                        Text(q.percentLabel)
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundStyle(q.isOverQuota ? ChakaTheme.danger : ChakaTheme.faint)
                    }

                    Button(l10n.text(.refreshUsage), systemImage: "arrow.clockwise", action: onRefresh)
                        .labelStyle(.iconOnly)
                        .font(.system(size: 11, weight: .medium))
                        .buttonStyle(ChakaIconButtonStyle(size: 22))
                        .disabled(isBusy)
                        .help(l10n.text(.refreshUsageHelp))
                }

                // Flat solid progress bar (zero width when usedBytes == 0, no GeometryReader)
                if !q.isUnlimited {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 3)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(barColor)
                                .scaleEffect(x: q.usedBytes == 0 ? 0 : max(0.004, q.fraction), y: 1, anchor: .leading)
                        }
                        .clipShape(Capsule())
                        .accessibilityElement()
                        .accessibilityLabel(l10n.text(.monthlyQuotaUsed))
                        .accessibilityValue("\(q.percentLabel), \(q.usedLabel) / \(totalLabel)")
                }

                // Honest 14-day activity columns with visible baseline & peak scale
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

    var body: some View {
        let peak = points.map { max(0, $0.totalBytes) }.max() ?? 0
        let slots = normalizedSlots(points)

        VStack(spacing: 3) {
            ZStack(alignment: .bottom) {
                // Visible zero baseline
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
                                topLeadingRadius: bytes > 0 ? 1.5 : 0,
                                bottomLeadingRadius: 0,
                                bottomTrailingRadius: 0,
                                topTrailingRadius: bytes > 0 ? 1.5 : 0
                            )
                            .fill(
                                bytes > 0
                                    ? (isHovered ? tint : tint.opacity(0.68))
                                    : Color.white.opacity(isHovered ? 0.25 : 0.08)
                            )
                            .frame(height: barHeight)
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
                Text(leftCaption(slots: slots))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(hoveredIndex != nil ? ChakaTheme.muted : ChakaTheme.faint)
                    .lineLimit(1)

                Spacer()

                Text(peak > 0 ? l10n.format(.peakPrefix, ByteFormat.human(peak)) : l10n.text(.noUsageYet))
                    .font(.system(size: 11).monospacedDigit())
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

    private func leftCaption(slots: [DailyTrafficPoint?]) -> String {
        if let idx = hoveredIndex, idx >= 0, idx < slots.count {
            if let point = slots[idx] {
                let shortDay = shortDateLabel(point.day)
                return "\(shortDay)  \(ByteFormat.human(point.totalBytes))"
            }
            return l10n.text(.noData)
        }
        if let expiry, !expiry.isEmpty {
            return l10n.format(.expiresPrefix, expiry)
        }
        return l10n.text(.thisMonth)
    }

    private func shortDateLabel(_ raw: String) -> String {
        // Expects YYYY-MM-DD; gracefully falls back to raw string.
        let parts = raw.split(separator: "-")
        if parts.count == 3 {
            return "\(parts[1])-\(parts[2])"
        }
        return raw
    }
}
