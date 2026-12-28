import ChakaKit
import SwiftUI

struct SurfaceTopBar: View {
    let store: AppStore
    var isPopover: Bool = false
    var onOpenMainWindow: (() -> Void)? = nil
    var onOpenSettings: () -> Void
    var onQuit: (() -> Void)? = nil

    @State private var langHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var l10n: L10n { store.l10n }

    var body: some View {
        HStack(spacing: 6) {
            if let account = store.state?.account, account.bound {
                HStack(spacing: 6) {
                    Circle()
                        .fill(ChakaTheme.stateColor(for: store.trayState))
                        .frame(width: 6, height: 6)
                    Text(account.displayName)
                        .font(ChakaFont.metaMedium)
                        .foregroundStyle(ChakaTheme.muted)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(l10n.format(.accountA11y, account.displayName))
            }

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                if isPopover, let onOpenMainWindow {
                    Button(l10n.text(.openWindow), systemImage: "arrow.up.left.and.arrow.down.right", action: onOpenMainWindow)
                        .labelStyle(.iconOnly)
                        .font(ChakaFont.metaMedium)
                        .buttonStyle(ChakaIconButtonStyle(size: ChakaTheme.iconButtonSize))
                        .help(l10n.text(.openMainWindow))
                }

                if !store.isBound {
                    languageMenu
                }

                Button(l10n.text(.settings), systemImage: "gearshape", action: onOpenSettings)
                    .labelStyle(.iconOnly)
                    .font(ChakaFont.metaMedium)
                    .buttonStyle(ChakaIconButtonStyle(size: ChakaTheme.iconButtonSize))
                    .overlay(alignment: .topTrailing) {
                        if store.hasUpdateAttention {
                            Circle()
                                .fill(store.state?.update?.status == .updateRequired ? ChakaTheme.danger : ChakaTheme.cobaltBright)
                                .frame(width: 5, height: 5)
                                .offset(x: -4, y: 4)
                                .allowsHitTesting(false)
                        }
                    }
                    .help(l10n.text(.settingsHelp))

                if isPopover, let onQuit {
                    Button(l10n.text(.quitChaka), systemImage: "power", action: onQuit)
                        .labelStyle(.iconOnly)
                        .font(ChakaFont.metaMedium)
                        .buttonStyle(ChakaIconButtonStyle(size: ChakaTheme.iconButtonSize))
                        .help(l10n.text(.quitChaka))
                }
            }
        }
        .padding(.leading, isPopover ? ChakaTheme.pageMargin : 76)
        .padding(.trailing, ChakaTheme.pageMargin)
        .frame(height: isPopover ? 34 : 36)
        .background {
            if !isPopover {
                WindowDragArea()
            }
        }
    }

    private var languageMenu: some View {
        Menu {
            ForEach(AppLanguage.allCases) { lang in
                Button {
                    store.language = lang
                } label: {
                    HStack {
                        Text(lang.nativeLabel(in: store.locale))
                        if store.language == lang {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "globe")
                .font(ChakaFont.metaMedium)
                .foregroundStyle(langHovered ? ChakaTheme.porcelain : ChakaTheme.muted)
                .frame(width: ChakaTheme.iconButtonSize, height: ChakaTheme.iconButtonSize)
                .background(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                        .fill(langHovered ? ChakaTheme.surfaceHover : Color.clear)
                )
                .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusControl))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { langHovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: langHovered)
        .help(l10n.text(.menuLanguage))
        .accessibilityLabel(l10n.text(.menuLanguage))
    }
}
