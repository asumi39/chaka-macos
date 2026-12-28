import AppKit
import ChakaKit
import SwiftUI

/// Obsidian Indigo architectural design tokens derived from the Chaka V2-2d brand master,
/// calibrated with Raycast-grade dark surface tactility and Mercury-grade restraint.
/// Every ink/surface/hover/disabled pair meets WCAG AA (>= 4.5:1 normal text).
enum ChakaTheme {
    // Surfaces (flat value-step elevation, zero pure #000/#fff)
    static let canvas = Color(red: 0.055, green: 0.075, blue: 0.125)          // #0E1320
    static let surface = Color(red: 0.086, green: 0.114, blue: 0.180)         // #161D2E
    static let surfaceHover = Color(red: 0.118, green: 0.153, blue: 0.235)    // #1E273C

    // Ink (all tiers >= 4.5:1 WCAG AA on canvas, surface, surfaceHover, and selected cobaltSoft)
    static let porcelain = Color(red: 0.957, green: 0.969, blue: 0.988)       // #F4F7FC
    static let muted = Color(red: 0.651, green: 0.698, blue: 0.784)           // #A6B2C8
    static let faint = Color(red: 0.541, green: 0.592, blue: 0.698)           // #8A97B2 (5.72:1 on surface, 4.86:1 on selected)

    // Semantic translucent layers (no scattered Color.white.opacity magic alphas)
    static let hairline = porcelain.opacity(0.08)
    static let hairlineSubtle = porcelain.opacity(0.05)
    static let hairlineStrong = porcelain.opacity(0.16)
    static let wellRecessed = porcelain.opacity(0.04)
    static let trackMuted = porcelain.opacity(0.08)
    static let barEmpty = porcelain.opacity(0.09)
    static let barEmptyHover = porcelain.opacity(0.24)
    static let topHighlight = porcelain.opacity(0.06)

    // Brand & semantic colors (strictly <= 5% visual budget, HSL saturation < 80%)
    static let cobalt = Color(red: 0.306, green: 0.467, blue: 0.808)          // #4E77CE
    static let cobaltBright = Color(red: 0.431, green: 0.588, blue: 0.910)    // #6E96E8 (>= 4.5:1 checkmark on selected)
    static let cobaltFill = Color(red: 0.227, green: 0.376, blue: 0.710)      // #3A60B5 (5.7:1 w/ porcelain)
    static let cobaltFillHover = Color(red: 0.267, green: 0.420, blue: 0.761) // #446BC2 (4.74:1 w/ porcelain)
    static let cobaltSoft = Color(red: 0.306, green: 0.467, blue: 0.808).opacity(0.14)
    static let glacier = Color(red: 0.255, green: 0.820, blue: 0.878)         // #41D1E0 (Tailnet bridge state ONLY)
    static let glacierSoft = Color(red: 0.255, green: 0.820, blue: 0.878).opacity(0.14)
    static let positive = Color(red: 0.278, green: 0.820, blue: 0.588)        // #47D196
    static let warning = Color(red: 0.898, green: 0.667, blue: 0.345)         // #E5AA58 (S=73.1%)
    static let danger = Color(red: 0.890, green: 0.420, blue: 0.420)          // #E36B6B (S=68.2%)

    // Locked 3-tier + inner nested corner radius scale
    static let radiusCard: CGFloat = 10
    static let radiusControl: CGFloat = 8
    static let radiusInner: CGFloat = 6 // radiusControl - 2 for nested chips / thumbs / tags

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

/// Centralized typography tokens (strict integer sizes >= 11pt across the entire client).
enum ChakaFont {
    static let display = Font.system(size: 22, weight: .semibold)
    static let sheetTitle = Font.system(size: 16, weight: .semibold)
    static let headline = Font.system(size: 15, weight: .semibold)
    static let body = Font.system(size: 13, weight: .medium)
    static let bodyStrong = Font.system(size: 13, weight: .semibold)
    static let meta = Font.system(size: 12, weight: .regular)
    static let metaStrong = Font.system(size: 12, weight: .medium)
    static let metaBold = Font.system(size: 12, weight: .semibold)
    static let caption = Font.system(size: 11, weight: .regular)
    static let captionStrong = Font.system(size: 11, weight: .medium)
    static let captionBold = Font.system(size: 11, weight: .bold)
    static let monoBadge = Font.system(size: 11, weight: .medium, design: .monospaced)
}

/// Flat Obsidian Indigo ground with zero decorative blur or ambient fog.
struct ChakaBackdrop: View {
    var body: some View {
        ChakaTheme.canvas
            .ignoresSafeArea()
    }
}

/// Unified 1px hairline divider shared across all surfaces and sheets.
struct ChakaDivider: View {
    var leadingInset: CGFloat = 0
    var subtle: Bool = false

    var body: some View {
        Rectangle()
            .fill(subtle ? ChakaTheme.hairlineSubtle : ChakaTheme.hairline)
            .frame(height: 1)
            .padding(.leading, leadingInset)
    }
}

/// Flat Obsidian card container with 1px hairline border and subtle Raycast-style top-lip highlight.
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
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(ChakaTheme.topHighlight)
                    .frame(height: 1)
                    .padding(.horizontal, cornerRadius * 0.65)
            }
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

/// Subtle text action button (`Ping`, `+ Add`, `Paste`, `Cancel`).
struct ChakaTextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ChakaTextButtonBody(configuration: configuration)
    }
}

private struct ChakaTextButtonBody: View {
    let configuration: ButtonStyle.Configuration
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .foregroundStyle(isHovered && isEnabled ? ChakaTheme.porcelain : ChakaTheme.muted)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusInner)
                    .fill(isHovered && isEnabled ? ChakaTheme.surfaceHover : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusInner))
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1.0)
            .opacity(isEnabled ? (configuration.isPressed ? 0.80 : 1.0) : 0.42)
            .onHover { isHovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

/// Destructive text action button with subtle tinted hover pill.
struct ChakaDestructiveTextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ChakaDestructiveTextButtonBody(configuration: configuration)
    }
}

private struct ChakaDestructiveTextButtonBody: View {
    let configuration: ButtonStyle.Configuration
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .foregroundStyle(ChakaTheme.danger)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusInner)
                    .fill(isHovered && isEnabled ? ChakaTheme.danger.opacity(0.14) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusInner))
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1.0)
            .opacity(isEnabled ? 1.0 : 0.42)
            .onHover { isHovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

/// Primary filled cobalt action button with WCAG AA contrast in rest, hover, and disabled states.
struct ChakaPrimaryButtonStyle: ButtonStyle {
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        ChakaPrimaryButtonBody(configuration: configuration, compact: compact)
    }
}

private struct ChakaPrimaryButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let compact: Bool
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .font(compact ? ChakaFont.metaBold : ChakaFont.bodyStrong)
            .foregroundStyle(isEnabled ? ChakaTheme.porcelain : ChakaTheme.faint)
            .padding(.horizontal, compact ? 13 : 16)
            .frame(maxWidth: compact ? nil : .infinity)
            .frame(height: compact ? 28 : 36)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .fill(isEnabled ? (isHovered ? ChakaTheme.cobaltFillHover : ChakaTheme.cobaltFill) : ChakaTheme.surfaceHover)
            )
            .overlay(alignment: .top) {
                if isEnabled {
                    Rectangle()
                        .fill(ChakaTheme.porcelain.opacity(0.14))
                        .frame(height: 1)
                        .padding(.horizontal, 6)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .strokeBorder(isEnabled ? ChakaTheme.porcelain.opacity(0.10) : ChakaTheme.hairline, lineWidth: 1)
            )
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.975 : 1.0)
            .onHover { isHovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

/// Raycast-style neutral key-cap button for secondary actions (`Disconnect`, `Copy Link`, `TUN/System`).
struct ChakaSecondaryButtonStyle: ButtonStyle {
    var compact: Bool = true
    var activeBorder: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        ChakaSecondaryButtonBody(configuration: configuration, compact: compact, activeBorder: activeBorder)
    }
}

private struct ChakaSecondaryButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let compact: Bool
    let activeBorder: Color?
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .font(compact ? ChakaFont.metaStrong : ChakaFont.body)
            .foregroundStyle(isEnabled ? (activeBorder != nil || isHovered ? ChakaTheme.porcelain : ChakaTheme.muted) : ChakaTheme.faint)
            .padding(.horizontal, compact ? 11 : 14)
            .frame(height: compact ? 28 : 34)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .fill(isHovered && isEnabled ? ChakaTheme.porcelain.opacity(0.10) : ChakaTheme.surfaceHover)
            )
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(ChakaTheme.topHighlight)
                    .frame(height: 1)
                    .padding(.horizontal, 6)
            }
            .overlay(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .strokeBorder(activeBorder ?? (isHovered && isEnabled ? ChakaTheme.hairlineStrong : ChakaTheme.hairline), lineWidth: 1)
            )
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.975 : 1.0)
            .opacity(isEnabled ? 1.0 : 0.45)
            .onHover { isHovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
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
