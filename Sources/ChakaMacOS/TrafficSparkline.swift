import ChakaKit
import SwiftUI

/// Quiet, data-honest monthly quota card with a flat solid bar and scaled 14-day column strip.
struct TrafficSparklineCard: View {
    let account: AccountInfo
    let isBusy: Bool
    let onRefresh: () -> Void

    @State private var hoveredDayIndex: Int? = nil

    var body: some View {
        let q = account.quota
        let series = account.dailyTraffic ?? []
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

                    Text("/ \(q.totalLabel)")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(ChakaTheme.muted)

                    Spacer()

                    if !q.isUnlimited {
                        Text(q.percentLabel)
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundStyle(q.isOverQuota ? ChakaTheme.danger : ChakaTheme.faint)
                    }

                    Button("Refresh usage", systemImage: "arrow.clockwise", action: onRefresh)
                        .labelStyle(.iconOnly)
                        .font(.system(size: 11, weight: .medium))
                        .buttonStyle(ChakaIconButtonStyle(size: 22))
                        .disabled(isBusy)
                        .help("Refresh usage (⌘R)")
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
                        .accessibilityLabel("Monthly quota used")
                        .accessibilityValue("\(q.percentLabel), \(q.usedLabel) of \(q.totalLabel)")
                }

                // Honest 14-day activity columns with visible baseline & peak scale
                DailyActivityStrip(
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
            .accessibilityLabel("14-day traffic activity")
            .accessibilityValue(peak > 0 ? "Peak daily usage \(ByteFormat.human(peak))" : "No recent usage")

            HStack {
                Text(leftCaption(slots: slots))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(hoveredIndex != nil ? ChakaTheme.muted : ChakaTheme.faint)
                    .lineLimit(1)

                Spacer()

                Text(peak > 0 ? "Peak \(ByteFormat.human(peak))" : "No usage yet")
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
            return "No data"
        }
        if let expiry, !expiry.isEmpty {
            return "Resets \(expiry)"
        }
        return "This month"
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
