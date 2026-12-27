import AppKit
import ChakaKit
import SwiftUI

/// Obsidian Indigo architectural design tokens derived from the Chaka V2-2d brand master.
/// Flat surfaces, 1px hairline separation, color reserved for state and data.
enum ChakaTheme {
    // Surfaces (flat elevation by lightness steps)
    static let canvas = Color(red: 0.055, green: 0.075, blue: 0.125)          // #0E1320
    static let surface = Color(red: 0.086, green: 0.114, blue: 0.180)         // #161D2E
    static let surfaceHover = Color(red: 0.118, green: 0.153, blue: 0.235)    // #1E273C
    static let hairline = Color.white.opacity(0.08)
    static let hairlineStrong = Color.white.opacity(0.16)

    // Ink (all tiers >= 4.5:1 WCAG AA on surface #161D2E and canvas #0E1320)
    static let porcelain = Color(red: 0.957, green: 0.969, blue: 0.988)       // #F4F7FC
    static let muted = Color(red: 0.651, green: 0.698, blue: 0.784)           // #A6B2C8
    static let faint = Color(red: 0.502, green: 0.549, blue: 0.651)           // #808CA6

    // Brand & semantic colors (strictly <= 5% visual budget)
    static let cobalt = Color(red: 0.306, green: 0.467, blue: 0.808)          // #4E77CE
    static let cobaltFill = Color(red: 0.227, green: 0.376, blue: 0.710)      // #3A60B5 (5.7:1 w/ white)
    static let cobaltSoft = Color(red: 0.306, green: 0.467, blue: 0.808).opacity(0.14)
    static let glacier = Color(red: 0.255, green: 0.820, blue: 0.878)         // #41D1E0 (Tailnet only)
    static let glacierSoft = Color(red: 0.255, green: 0.820, blue: 0.878).opacity(0.14)
    static let positive = Color(red: 0.278, green: 0.820, blue: 0.588)        // #47D196
    static let warning = Color(red: 0.953, green: 0.686, blue: 0.298)         // #F3AF4C
    static let danger = Color(red: 0.941, green: 0.388, blue: 0.388)          // #F06363

    // Radii
    static let radiusCard: CGFloat = 10
    static let radiusControl: CGFloat = 8

    // Spacing
    static let pageMargin: CGFloat = 14
    static let sectionGap: CGFloat = 8
    static let sectionGapCompact: CGFloat = 6

    static func stateColor(for trayState: TrayState) -> Color {
        switch trayState {
        case .off: return faint
        case .proxy: return cobalt
        case .proxyTailnet: return glacier
        }
    }

    static func latencyColor(for delayMs: Int) -> Color {
        if delayMs <= 0 { return danger }
        if delayMs < 180 { return positive }
        if delayMs < 400 { return warning }
        return danger
    }
}

/// Flat Obsidian Indigo ground with zero decorative blur or ambient fog.
struct ChakaBackdrop: View {
    var body: some View {
        ChakaTheme.canvas
            .ignoresSafeArea()
    }
}

/// Flat Obsidian card container with crisp 1px hairline border.
struct ChakaCard<Content: View>: View {
    var padding: CGFloat = 12
    var cornerRadius: CGFloat = ChakaTheme.radiusCard
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(ChakaTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(ChakaTheme.hairline, lineWidth: 1)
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
            Group {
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

            // Active satin porcelain fill layer (the single brand mark sheen)
            Group {
                ChakanaShape()
                    .fill(
                        LinearGradient(
                            colors: [Color.white, Color(red: 0.86, green: 0.89, blue: 0.95)],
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

// MARK: - Native macOS Reusable Button Styles

/// Ghost icon button with subtle hover surface and tactile press feedback.
struct ChakaIconButtonStyle: ButtonStyle {
    var size: CGFloat = 26

    func makeBody(configuration: Configuration) -> some View {
        ChakaIconButtonBody(configuration: configuration, size: size)
    }
}

private struct ChakaIconButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let size: CGFloat
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .foregroundStyle(isHovered && isEnabled ? ChakaTheme.porcelain : ChakaTheme.muted)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .fill(isHovered && isEnabled ? ChakaTheme.surfaceHover : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusControl))
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.93 : 1.0)
            .opacity(isEnabled ? 1.0 : 0.45)
            .onHover { isHovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

/// Subtle text action button (`Ping`, `+ Add`, `Paste`).
struct ChakaTextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ChakaTextButtonBody(configuration: configuration)
    }
}

private struct ChakaTextButtonBody: View {
    let configuration: ButtonStyle.Configuration
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .foregroundStyle(isHovered && isEnabled ? ChakaTheme.porcelain : ChakaTheme.muted)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isHovered && isEnabled ? ChakaTheme.surfaceHover : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6))
            .opacity(isEnabled ? (configuration.isPressed ? 0.72 : 1.0) : 0.42)
            .onHover { isHovered = $0 }
    }
}

/// Primary filled action button with WCAG AA contrast and clear disabled state.
struct ChakaPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ChakaPrimaryButtonBody(configuration: configuration)
    }
}

private struct ChakaPrimaryButtonBody: View {
    let configuration: ButtonStyle.Configuration
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .foregroundStyle(isEnabled ? Color.white : ChakaTheme.faint)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .fill(isEnabled ? (isHovered ? ChakaTheme.cobalt : ChakaTheme.cobaltFill) : ChakaTheme.surfaceHover)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .strokeBorder(isEnabled ? Color.clear : ChakaTheme.hairline, lineWidth: 1)
            )
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.985 : 1.0)
            .onHover { isHovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
    }
}

/// Full-width row highlight style for selectable node rows.
struct ChakaRowButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        ChakaRowButtonBody(configuration: configuration, isSelected: isSelected)
    }
}

private struct ChakaRowButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let isSelected: Bool
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let fill: Color = {
            if isSelected {
                return isHovered && isEnabled ? ChakaTheme.cobalt.opacity(0.20) : ChakaTheme.cobaltSoft
            }
            if configuration.isPressed && isEnabled {
                return ChakaTheme.surfaceHover
            }
            return isHovered && isEnabled ? ChakaTheme.surfaceHover.opacity(0.75) : Color.clear
        }()

        configuration.label
            .background(fill)
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }
}

/// Native macOS 14-compatible drag region for custom integrated `.hiddenTitleBar` headers.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DraggableView {
        DraggableView()
    }

    func updateNSView(_ nsView: DraggableView, context: Context) {}

    final class DraggableView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
    }
}
