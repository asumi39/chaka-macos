import ChakaKit
import SwiftUI

/// Obsidian Indigo design tokens derived directly from Chaka V2-2d brand master.
enum ChakaTheme {
    static let canvasTop = Color(red: 0.067, green: 0.094, blue: 0.161)     // #111829
    static let canvasBottom = Color(red: 0.035, green: 0.047, blue: 0.086)  // #090C16
    static let surface = Color.white.opacity(0.05)
    static let surfaceElevated = Color.white.opacity(0.085)
    static let hairline = Color.white.opacity(0.09)
    static let hairlineStrong = Color.white.opacity(0.16)

    static let porcelain = Color(red: 0.957, green: 0.969, blue: 0.988)     // #F4F7FC
    static let muted = Color(red: 0.569, green: 0.620, blue: 0.722)         // #919EB8
    static let faint = Color(red: 0.400, green: 0.447, blue: 0.545)         // #66728B

    static let cobalt = Color(red: 0.306, green: 0.467, blue: 0.808)        // #4E77CE
    static let cobaltSoft = Color(red: 0.306, green: 0.467, blue: 0.808).opacity(0.22)
    static let glacier = Color(red: 0.255, green: 0.820, blue: 0.878)       // #41D1E0
    static let positive = Color(red: 0.278, green: 0.820, blue: 0.588)      // #47D196
    static let warning = Color(red: 0.953, green: 0.686, blue: 0.298)       // #F3AF4C
    static let danger = Color(red: 0.941, green: 0.388, blue: 0.388)        // #F06363

    static func ambientGlow(for state: TrayState) -> Color {
        switch state {
        case .off: return Color(red: 0.16, green: 0.21, blue: 0.34).opacity(0.22)
        case .proxy: return cobalt.opacity(0.32)
        case .proxyTailnet: return glacier.opacity(0.24)
        }
    }
}

/// Atmospheric Obsidian Indigo backdrop that subtly breathes with connection state.
struct ChakaBackdrop: View {
    let trayState: TrayState

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [ChakaTheme.canvasTop, ChakaTheme.canvasBottom],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [ChakaTheme.ambientGlow(for: trayState), .clear],
                center: UnitPoint(x: 0.5, y: 0.16),
                startRadius: 8,
                endRadius: 280
            )
            .animation(.easeInOut(duration: 0.45), value: trayState)
        }
        .ignoresSafeArea()
    }
}

/// Glass-like Obsidian card container matching V2-2d craft.
struct ChakaCard<Content: View>: View {
    var padding: CGFloat = 14
    var cornerRadius: CGFloat = 16
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(ChakaTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [ChakaTheme.hairlineStrong, ChakaTheme.hairline.opacity(0.45)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
    }
}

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

/// Interactive rounded Chakana glyph that visually encodes off / proxy / proxy_tailnet.
struct ChakanaEmblem: View {
    let trayState: TrayState
    let size: CGFloat

    var body: some View {
        ZStack {
            if trayState == .off {
                ChakanaShape()
                    .stroke(ChakaTheme.muted.opacity(0.75), style: StrokeStyle(lineWidth: max(1.6, size * 0.085), lineJoin: .round))
                RoundedRectangle(cornerRadius: size * 0.08, style: .continuous)
                    .stroke(ChakaTheme.muted.opacity(0.65), lineWidth: max(1.4, size * 0.075))
                    .frame(width: size * 0.25, height: size * 0.25)
            } else {
                ChakanaShape()
                    .fill(
                        LinearGradient(
                            colors: [Color.white, Color(red: 0.85, green: 0.88, blue: 0.94)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                RoundedRectangle(cornerRadius: size * 0.07, style: .continuous)
                    .fill(ChakaTheme.canvasTop)
                    .frame(width: size * 0.27, height: size * 0.27)
                if trayState == .proxyTailnet {
                    Circle()
                        .fill(ChakaTheme.glacier)
                        .frame(width: size * 0.145, height: size * 0.145)
                        .shadow(color: ChakaTheme.glacier.opacity(0.9), radius: size * 0.10)
                }
            }
        }
        .frame(width: size, height: size)
        .animation(.spring(response: 0.34, dampingFraction: 0.78), value: trayState)
    }
}
