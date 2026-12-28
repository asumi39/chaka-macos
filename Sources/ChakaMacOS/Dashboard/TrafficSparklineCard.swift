import ChakaKit
import SwiftUI

/// De-boxed flat monthly quota & 14-day telemetry band sitting directly on `ChakaTheme.canvas`.
struct TrafficSparklineCard: View {
    let l10n: L10n
    let account: AccountInfo
    let isBusy: Bool
    let onRefresh: () -> Void

    @State private var hoveredSlotID: Int? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let q = account.quota
        let series = account.dailyTraffic ?? []
        let totalLabel = q.isUnlimited ? l10n.text(.unlimited) : q.totalLabel
        let barColor: Color = q.isOverQuota
            ? ChakaTheme.danger
            : (q.fraction >= 0.85 ? ChakaTheme.warning : ChakaTheme.cobalt)

        VStack(spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(q.usedLabel)
                    .font(ChakaFont.kpi.monospacedDigit())
                    .foregroundStyle(q.isOverQuota ? ChakaTheme.danger : ChakaTheme.porcelain)

                Text("/ \(totalLabel)")
                    .font(ChakaFont.meta.monospacedDigit())
                    .foregroundStyle(ChakaTheme.muted)

                if !q.isUnlimited {
                    Text(q.percentLabel)
                        .font(ChakaFont.captionStrong.monospacedDigit())
                        .foregroundStyle(q.isOverQuota ? ChakaTheme.danger : ChakaTheme.faint)
                }

                Spacer()

                Button(l10n.text(.refreshUsage), systemImage: "arrow.clockwise", action: onRefresh)
                    .labelStyle(.iconOnly)
                    .font(ChakaFont.captionStrong)
                    .buttonStyle(ChakaIconButtonStyle(size: 22))
                    .disabled(isBusy)
                    .help(l10n.text(.refreshUsageHelp))
            }

            if !q.isUnlimited {
                Capsule()
                    .fill(ChakaTheme.hairline)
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
                hoveredSlotID: $hoveredSlotID
            )
            .padding(.top, 1)
        }
    }
}
