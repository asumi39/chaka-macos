import ChakaKit
import SwiftUI

/// Chaka V2-2d Obsidian Indigo design tokens.
/// Flat value-step elevation, strict 3-tier WCAG AA ink ladder, and zero blurs or glows.
enum ChakaTheme {
    // 3-tier dark surfaces (Level 0 canvas -> Level 1 surface -> Level 2 surfaceHover)
    static let canvas       = Color(hex: 0x0E1320)
    static let surface      = Color(hex: 0x161D2E)
    static let surfaceHover = Color(hex: 0x1E273C)

    // Borders & subtle dividers
    static let hairline       = porcelain.opacity(0.08)
    static let hairlineStrong = porcelain.opacity(0.16)
    static let barEmpty       = porcelain.opacity(0.09)
    static let barEmptyHover  = porcelain.opacity(0.24)

    // Brand accents
    // `cobalt` (#4E77CE) for solid fills and graphical strokes (>= 3:1).
    // `cobaltBright` (#6E96E8) for small text and icons on dark surfaces (>= 5.2:1).
    static let cobalt          = Color(hex: 0x4E77CE)
    static let cobaltFillHover = Color(hex: 0x5E86DA)
    static let cobaltBright    = Color(hex: 0x6E96E8)
    static let cobaltSoft      = Color(hex: 0x4E77CE).opacity(0.14)
    static let glacier         = Color(hex: 0x41D1E0)
    static let glacierSoft     = Color(hex: 0x41D1E0).opacity(0.14)

    // 3-tier WCAG AA ink ladder
    static let porcelain = Color(hex: 0xF4F7FC) // 17.3:1 canvas
    static let muted     = Color(hex: 0xABB7CD) // 9.2:1 canvas
    static let faint     = Color(hex: 0x808CA6) // 5.5:1 canvas, distinct from muted

    // Semantic status hues
    static let positive = Color(hex: 0x3ECF8E)
    static let warning  = Color(hex: 0xF0B429)
    static let slow     = Color(hex: 0xF0883E)
    static let danger   = Color(hex: 0xEF7A82)

    // Standardized spacing & geometry (4pt/8pt grid)
    static let radiusCard: CGFloat        = 10
    static let radiusControl: CGFloat     = 8
    static let radiusInner: CGFloat       = 6
    static let pageMargin: CGFloat        = 16
    static let rowBleed: CGFloat          = 8
    static let controlHeight: CGFloat     = 28
    static let chipHeight: CGFloat        = 24
    static let iconButtonSize: CGFloat    = 26
    static let sectionGap: CGFloat        = 12
    static let sectionGapCompact: CGFloat = 10

    static func stateColor(for state: TrayState) -> Color {
        switch state {
        case .off:          return faint
        case .proxy:        return cobaltBright
        case .proxyTailnet: return glacier
        }
    }

    static func latencyColor(ms: Int) -> Color {
        // Calibrated for real-world HTTPS URL-test RTTs (not raw ICMP ping).
        if ms < 0 { return danger }
        if ms < 300 { return positive }
        if ms < 700 { return warning }
        if ms < 1200 { return slow }
        return danger
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}
