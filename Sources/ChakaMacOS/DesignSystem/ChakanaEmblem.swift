import ChakaKit
import SwiftUI

/// Exact D4-symmetric rounded 2-step Chakana vector path drawn natively in SwiftUI.
struct ChakanaShape: Shape {
    var armRatio: CGFloat = 0.30
    var cornerRatio: CGFloat = 0.11

    func path(in rect: CGRect) -> Path {
        let size = min(rect.width, rect.height)
        let cx = rect.midX
        let cy = rect.midY
        let h = size * 0.44
        let a = h * armRatio
        let step = (h - a) / 2.0
        let m = a + step
        let pts: [CGPoint] = [
            CGPoint(x: cx - a, y: cy - h), CGPoint(x: cx + a, y: cy - h),
            CGPoint(x: cx + a, y: cy - m), CGPoint(x: cx + m, y: cy - m),
            CGPoint(x: cx + m, y: cy - a), CGPoint(x: cx + h, y: cy - a),
            CGPoint(x: cx + h, y: cy + a), CGPoint(x: cx + m, y: cy + a),
            CGPoint(x: cx + m, y: cy + m), CGPoint(x: cx + a, y: cy + m),
            CGPoint(x: cx + a, y: cy + h), CGPoint(x: cx - a, y: cy + h),
            CGPoint(x: cx - a, y: cy + m), CGPoint(x: cx - m, y: cy + m),
            CGPoint(x: cx - m, y: cy + a), CGPoint(x: cx - h, y: cy + a),
            CGPoint(x: cx - h, y: cy - a), CGPoint(x: cx - m, y: cy - a),
            CGPoint(x: cx - m, y: cy - m), CGPoint(x: cx - a, y: cy - m),
        ]
        let r = min(step * 0.45, size * cornerRatio)
        var path = Path()
        for i in 0..<pts.count {
            let prev = pts[(i - 1 + pts.count) % pts.count]
            let curr = pts[i]
            let next = pts[(i + 1) % pts.count]
            let d1 = hypot(prev.x - curr.x, prev.y - curr.y)
            let d2 = hypot(next.x - curr.x, next.y - curr.y)
            let p1 = CGPoint(x: curr.x + (prev.x - curr.x) / d1 * r, y: curr.y + (prev.y - curr.y) / d1 * r)
            let p2 = CGPoint(x: curr.x + (next.x - curr.x) / d2 * r, y: curr.y + (next.y - curr.y) / d2 * r)
            if i == 0 {
                path.move(to: p1)
            } else {
                path.addLine(to: p1)
            }
            path.addQuadCurve(to: p2, control: curr)
        }
        path.closeSubpath()
        return path
    }
}

/// Interactive rounded Chakana brand emblem. Keeps consistent view hierarchy for smooth
/// opacity transitions and respects Reduce Motion without neon shadow glows.
struct ChakanaEmblem: View {
    let trayState: TrayState
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isActive = trayState != .off
        ZStack {
            // Inactive outline layer
            ZStack {
                ChakanaShape()
                    .stroke(
                        ChakaTheme.muted.opacity(0.85),
                        style: StrokeStyle(lineWidth: max(1.4, size * 0.085), lineJoin: .round)
                    )
                RoundedRectangle(cornerRadius: size * 0.075)
                    .stroke(ChakaTheme.muted.opacity(0.75), lineWidth: max(1.2, size * 0.07))
                    .frame(width: size * 0.25, height: size * 0.25)
            }
            .opacity(isActive ? 0 : 1)

            // Active satin porcelain fill layer
            ZStack {
                ChakanaShape()
                    .fill(
                        LinearGradient(
                            colors: [ChakaTheme.porcelain, Color(red: 0.855, green: 0.886, blue: 0.945)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                RoundedRectangle(cornerRadius: size * 0.068)
                    .fill(ChakaTheme.canvas)
                    .frame(width: size * 0.27, height: size * 0.27)
                Circle()
                    .fill(ChakaTheme.glacier)
                    .frame(width: size * 0.145, height: size * 0.145)
                    .opacity(trayState == .proxyTailnet ? 1 : 0)
            }
            .opacity(isActive ? 1 : 0)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: trayState)
    }
}
