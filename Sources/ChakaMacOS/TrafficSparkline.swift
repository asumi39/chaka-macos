import ChakaKit
import SwiftUI

/// Compact monthly quota card with smooth native 14-day traffic sparkline.
struct TrafficSparklineCard: View {
    let account: AccountInfo
    let isBusy: Bool
    let onRefresh: () -> Void

    var body: some View {
        let q = account.quota
        let series = account.dailyTraffic ?? []

        ChakaCard(padding: 13, cornerRadius: 15) {
            VStack(spacing: 9) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(q.usedLabel)
                                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                                .foregroundStyle(q.isOverQuota ? ChakaTheme.danger : ChakaTheme.porcelain)
                            Text("/ \(q.totalLabel)")
                                .font(.system(size: 12).monospacedDigit())
                                .foregroundStyle(ChakaTheme.muted)
                        }
                        Text(periodLabel(expiry: account.expiresAt))
                            .font(.system(size: 10.5))
                            .foregroundStyle(ChakaTheme.faint)
                    }

                    Spacer()

                    if !series.isEmpty {
                        SparklineGraph(points: series, tint: q.isOverQuota ? ChakaTheme.danger : ChakaTheme.cobalt)
                            .frame(width: 96, height: 28)
                    }

                    Button(action: onRefresh) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(ChakaTheme.muted)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color.white.opacity(0.05)))
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)
                    .help("Sync account")
                }

                if !q.isUnlimited {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.08))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: q.isOverQuota
                                            ? [ChakaTheme.danger, ChakaTheme.warning]
                                            : [ChakaTheme.cobalt, ChakaTheme.glacier],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(4, geo.size.width * q.fraction))
                        }
                    }
                    .frame(height: 4)
                }
            }
        }
    }

    private func periodLabel(expiry: String?) -> String {
        if let expiry, !expiry.isEmpty {
            return "Monthly UTC · Expires \(expiry)"
        }
        return "Monthly UTC usage"
    }
}

private struct SparklineGraph: View {
    let points: [DailyTrafficPoint]
    let tint: Color

    var body: some View {
        Canvas { context, size in
            let values = points.map { Double(max(0, $0.totalBytes)) }
            guard let peak = values.max(), peak > 0 else { return }

            let stepX = values.count > 1 ? size.width / CGFloat(values.count - 1) : size.width
            var line = Path()
            var area = Path()

            for (i, val) in values.enumerated() {
                let x = values.count > 1 ? CGFloat(i) * stepX : size.width * 0.5
                let norm = CGFloat(val / peak)
                let y = size.height - (norm * (size.height - 4)) - 2
                if i == 0 {
                    line.move(to: CGPoint(x: x, y: y))
                    area.move(to: CGPoint(x: x, y: size.height))
                    area.addLine(to: CGPoint(x: x, y: y))
                } else {
                    line.addLine(to: CGPoint(x: x, y: y))
                    area.addLine(to: CGPoint(x: x, y: y))
                }
            }
            if values.count == 1 {
                let y = size.height - CGFloat(values[0] / peak) * (size.height - 4) - 2
                line.addLine(to: CGPoint(x: size.width, y: y))
                area.addLine(to: CGPoint(x: size.width, y: y))
            }
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.closeSubpath()

            context.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [tint.opacity(0.32), tint.opacity(0.02)]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            context.stroke(line, with: .color(tint.opacity(0.95)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
    }
}
