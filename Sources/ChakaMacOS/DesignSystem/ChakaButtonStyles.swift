import SwiftUI

/// Ghost icon button with subtle hover surface and tactile press feedback.
struct ChakaIconButtonStyle: ButtonStyle {
    var size: CGFloat = ChakaTheme.iconButtonSize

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

/// Quiet inline text button with hover backing.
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
            .opacity(!isEnabled ? 0.45 : (configuration.isPressed ? 0.72 : 1.0))
            .onHover { isHovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
    }
}

/// Destructive text action styled strictly with `ChakaTheme.danger`.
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
                    .fill(isHovered && isEnabled ? ChakaTheme.danger.opacity(0.12) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusInner))
            .opacity(!isEnabled ? 0.45 : (configuration.isPressed ? 0.75 : 1.0))
            .onHover { isHovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
    }
}

/// Primary flat cobalt action button (strictly one filled CTA per screen).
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
            .font(compact ? ChakaFont.metaStrong : ChakaFont.bodyStrong)
            .foregroundStyle(ChakaTheme.porcelain)
            .padding(.horizontal, compact ? 12 : 16)
            .frame(height: compact ? ChakaTheme.controlHeight : 34)
            .frame(maxWidth: compact ? nil : .infinity)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .fill(isHovered && isEnabled ? ChakaTheme.cobaltFillHover : ChakaTheme.cobalt)
            )
            .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusControl))
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1.0)
            .opacity(isEnabled ? 1.0 : 0.42)
            .onHover { isHovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

/// Neutral flat surface button for secondary actions (`Disconnect`, `Save`, `Check`, `TUN`).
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
            .font(compact ? ChakaFont.metaStrong : ChakaFont.bodyStrong)
            .foregroundStyle(ChakaTheme.porcelain)
            .padding(.horizontal, compact ? 10 : 14)
            .frame(height: compact ? ChakaTheme.controlHeight : 34)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .fill(isHovered && isEnabled ? ChakaTheme.surfaceHover : ChakaTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .strokeBorder(activeBorder ?? ChakaTheme.hairlineStrong, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusControl))
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1.0)
            .opacity(isEnabled ? 1.0 : 0.45)
            .onHover { isHovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

/// Rounded pill row button for the flat Raycast/Apple-style node list.
/// No left accent bar and no full-bleed rectangle clipping.
struct ChakaRowButtonStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        ChakaRowButtonBody(configuration: configuration, selected: selected)
    }
}

private struct ChakaRowButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let selected: Bool
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fill: Color = selected
            ? (isHovered ? ChakaTheme.cobalt.opacity(0.20) : ChakaTheme.cobaltSoft)
            : (isHovered ? ChakaTheme.surface : Color.clear)

        configuration.label
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .fill(fill)
            )
            .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusControl))
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .onHover { isHovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
    }
}

/// Dedicated 24pt chip button style for the Tailnet strip (eliminates double-padding hover bug).
struct ChakaChipButtonStyle: ButtonStyle {
    var active: Bool
    var isOff: Bool = false
    var accentFill: Color = ChakaTheme.glacierSoft

    func makeBody(configuration: Configuration) -> some View {
        ChakaChipButtonBody(
            configuration: configuration,
            active: active,
            isOff: isOff,
            accentFill: accentFill
        )
    }
}

private struct ChakaChipButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let active: Bool
    let isOff: Bool
    let accentFill: Color
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fill: Color = {
            if active {
                return isOff ? ChakaTheme.surfaceHover : accentFill
            }
            return isHovered ? ChakaTheme.surface : Color.clear
        }()

        configuration.label
            .font(active ? ChakaFont.metaMedium : ChakaFont.meta)
            .foregroundStyle(active ? ChakaTheme.porcelain : (isHovered ? ChakaTheme.porcelain : ChakaTheme.muted))
            .padding(.horizontal, 8)
            .frame(height: ChakaTheme.chipHeight)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusInner)
                    .fill(fill)
            )
            .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusInner))
            .opacity(configuration.isPressed ? 0.78 : 1.0)
            .onHover { isHovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
    }
}
