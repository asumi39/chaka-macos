import ChakaKit
import SwiftUI

/// Calibrated footer bar with strict 28pt height parity on BOTH Smart/Global and System/TUN controls.
struct ControlFooterBar: View {
    let store: AppStore
    let isPopover: Bool

    @Namespace private var modeNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var l10n: L10n { store.l10n }

    var body: some View {
        let mode = store.state?.mode ?? .rule
        let isTUN = store.state?.tunnelMode == .tun
        let isPrivileged = store.state?.isTunPrivileged ?? false

        HStack(spacing: 8) {
            HStack(spacing: 2) {
                modeChip(l10n.text(.smart), active: mode == .rule, help: l10n.text(.smartModeHelp)) {
                    Task { await store.setMode(.rule) }
                }
                modeChip(l10n.text(.global), active: mode == .global, help: l10n.text(.globalModeHelp)) {
                    Task { await store.setMode(.global) }
                }
            }
            .padding(2)
            .frame(height: ChakaTheme.controlHeight)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .fill(ChakaTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .strokeBorder(ChakaTheme.hairline, lineWidth: 1)
            )
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: mode)

            Spacer()

            Button {
                Task { await store.setTunnelMode(isTUN ? .systemProxy : .tun) }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: isTUN ? "shield.lefthalf.filled" : (isPrivileged ? "network" : "lock.fill"))
                        .font(ChakaFont.captionStrong)
                        .foregroundStyle(isTUN ? ChakaTheme.cobaltBright : ChakaTheme.muted)
                    Text(isTUN ? l10n.text(.tun) : l10n.text(.systemProxy))
                        .font(ChakaFont.metaMedium)
                        .foregroundStyle(isTUN ? ChakaTheme.porcelain : ChakaTheme.muted)
                }
            }
            .buttonStyle(
                ChakaSecondaryButtonStyle(
                    compact: true,
                    activeBorder: isTUN ? ChakaTheme.cobalt.opacity(0.45) : nil
                )
            )
            .disabled(store.isBusy)
            .help(
                isTUN
                    ? l10n.text(.tunSwitchToSystemHelp)
                    : (isPrivileged ? l10n.text(.tunSwitchToTunHelp) : l10n.text(.tunEnableAdminHelp))
            )
            .accessibilityLabel(isTUN ? l10n.text(.tunModeActiveA11y) : l10n.text(.systemModeActiveA11y))
        }
        .padding(.horizontal, ChakaTheme.pageMargin)
        .frame(height: isPopover ? 40 : 42)
        .background(ChakaTheme.canvas)
        .overlay(alignment: .top) {
            ChakaDivider()
        }
    }

    private func modeChip(_ title: String, active: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(active ? ChakaFont.metaStrong : ChakaFont.metaMedium)
                .foregroundStyle(active ? ChakaTheme.porcelain : ChakaTheme.muted)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background {
                    if active {
                        RoundedRectangle(cornerRadius: ChakaTheme.radiusInner)
                            .fill(ChakaTheme.surfaceHover)
                            .overlay(
                                RoundedRectangle(cornerRadius: ChakaTheme.radiusInner)
                                    .strokeBorder(ChakaTheme.hairlineStrong, lineWidth: 1)
                            )
                            .matchedGeometryEffect(id: "modeThumb", in: modeNamespace)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusInner))
        }
        .buttonStyle(.plain)
        .disabled(store.isBusy)
        .help(help)
    }
}
