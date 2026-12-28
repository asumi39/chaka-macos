import SwiftUI

/// Compact semantic inline banner used across Dashboard priority slot and Sign-In.
struct ChakaInlineBanner: View {
    let systemImage: String
    let accent: Color
    let message: String
    var detail: String? = nil
    var actionTitle: String? = nil
    var actionIsPrimary: Bool = false
    var onAction: (() -> Void)? = nil
    var dismissLabel: String? = nil
    var onDismiss: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(ChakaFont.captionStrong)
                .foregroundStyle(accent)

            VStack(alignment: .leading, spacing: 1) {
                Text(message)
                    .font(ChakaFont.captionStrong)
                    .foregroundStyle(ChakaTheme.porcelain)
                    .lineLimit(2)
                    .textSelection(.enabled)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(ChakaFont.caption)
                        .foregroundStyle(ChakaTheme.muted)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 4)

            if let actionTitle, let onAction {
                if actionIsPrimary {
                    Button(actionTitle, action: onAction)
                        .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
                        .font(ChakaFont.captionStrong)
                } else {
                    Button(actionTitle, action: onAction)
                        .buttonStyle(ChakaTextButtonStyle())
                        .font(ChakaFont.captionStrong)
                }
            }

            if let dismissLabel, let onDismiss {
                Button(dismissLabel, systemImage: "xmark", action: onDismiss)
                    .labelStyle(.iconOnly)
                    .font(ChakaFont.captionStrong)
                    .buttonStyle(ChakaIconButtonStyle(size: 20))
                    .help(dismissLabel)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                .fill(accent.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                .strokeBorder(accent.opacity(0.32), lineWidth: 1)
        )
    }
}

/// Compact semantic status pill (20pt tall, pale tint + matching ink).
struct StatusPill: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(ChakaFont.captionStrong)
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(
                Capsule()
                    .fill(tint.opacity(0.14))
            )
            .fixedSize()
    }
}

/// Uniform toggle row for Settings (title + optional subtitle + trailing switch).
struct SettingsToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(ChakaFont.metaStrong)
                    .foregroundStyle(ChakaTheme.porcelain)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(ChakaFont.caption)
                        .foregroundStyle(ChakaTheme.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(ChakaTheme.cobalt)
        }
    }
}

/// Stacked label-above-input field with obsidian canvas well and cobalt focus border.
struct InsetTextField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(ChakaFont.captionStrong)
                .foregroundStyle(ChakaTheme.muted)
            TextField(
                "",
                text: $text,
                prompt: Text(placeholder).foregroundStyle(ChakaTheme.faint)
            )
            .textFieldStyle(.plain)
            .font(ChakaFont.meta)
            .foregroundStyle(ChakaTheme.porcelain)
            .focused($isFocused)
            .padding(.horizontal, 9)
            .frame(height: ChakaTheme.controlHeight)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .fill(ChakaTheme.canvas)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .strokeBorder(isFocused ? ChakaTheme.cobalt : ChakaTheme.hairlineStrong, lineWidth: 1)
            )
        }
    }
}

/// Stacked label-above-secure-input field with obsidian canvas well and cobalt focus border.
struct InsetSecureField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(ChakaFont.captionStrong)
                .foregroundStyle(ChakaTheme.muted)
            SecureField(
                "",
                text: $text,
                prompt: Text(placeholder).foregroundStyle(ChakaTheme.faint)
            )
            .textFieldStyle(.plain)
            .font(ChakaFont.meta)
            .foregroundStyle(ChakaTheme.porcelain)
            .focused($isFocused)
            .padding(.horizontal, 9)
            .frame(height: ChakaTheme.controlHeight)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .fill(ChakaTheme.canvas)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .strokeBorder(isFocused ? ChakaTheme.cobalt : ChakaTheme.hairlineStrong, lineWidth: 1)
            )
        }
    }
}
