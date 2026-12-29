import AppKit
import ChakaKit
import SwiftUI

struct NetworkSettingsTab: View {
    let store: AppStore
    let onOpenAddTailnet: () -> Void

    @State private var isCheckingDiag = false
    @State private var copiedIP = false
    @State private var copyFeedbackTask: Task<Void, Never>? = nil
    @State private var confirmRemoveTUN = false
    @State private var tailnetToRemove: TailnetProfile? = nil
    @State private var confirmRemoveTailnet = false

    private var l10n: L10n { store.l10n }

    var body: some View {
        let helper = store.helperInfo
        let helperInstalled = helper?.installed ?? (store.state?.isTunPrivileged ?? false)
        let helperNeedsUpgrade = helper?.needsUpgrade ?? false
        let isTUNPrivileged = store.state?.isTunPrivileged ?? false
        let profiles = store.state?.tailnets ?? []

        VStack(spacing: ChakaTheme.sectionGap) {
            // Card 1: All-app routing (decoupled privileged TUN kernel helper)
            ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(l10n.text(.allAppRouting))
                                .font(ChakaFont.metaStrong)
                                .foregroundStyle(ChakaTheme.porcelain)
                            StatusPill(
                                text: store.helperApprovalRequired
                                    ? l10n.text(.helperApprovalRequiredBadge)
                                    : helperStatusLabel(helper, fallbackPrivileged: isTUNPrivileged),
                                tint: store.helperApprovalRequired
                                    ? ChakaTheme.warning
                                    : helperStatusTint(helper, fallbackPrivileged: isTUNPrivileged)
                            )
                        }
                        Text(store.helperApprovalRequired
                             ? l10n.text(.helperApprovalNeededSubtitle)
                             : helperSubtitle(helper, fallbackPrivileged: isTUNPrivileged))
                            .font(ChakaFont.caption)
                            .foregroundStyle(ChakaTheme.faint)
                    }
                    Spacer()
                    if store.helperApprovalRequired {
                        HStack(spacing: 8) {
                            Button(l10n.text(.openLoginItemsSettings)) {
                                store.openLoginItemsSettings()
                            }
                            .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
                            .disabled(store.isBusy || store.isUpgradingHelper)

                            Button(l10n.text(.removeEllipsis), role: .destructive) {
                                confirmRemoveTUN = true
                            }
                            .buttonStyle(ChakaDestructiveTextButtonStyle())
                            .font(ChakaFont.metaStrong)
                            .disabled(store.isBusy || store.isUpgradingHelper)
                        }
                    } else if helperNeedsUpgrade {
                        HStack(spacing: 8) {
                            Button {
                                Task { await store.upgradeTUNService() }
                            } label: {
                                HStack(spacing: 5) {
                                    if store.isUpgradingHelper {
                                        ProgressView().controlSize(.mini).tint(ChakaTheme.porcelain)
                                    }
                                    Text(l10n.text(.updateService))
                                }
                            }
                            .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
                            .disabled(store.isBusy || store.isUpgradingHelper)

                            Button(l10n.text(.removeEllipsis), role: .destructive) {
                                confirmRemoveTUN = true
                            }
                            .buttonStyle(ChakaDestructiveTextButtonStyle())
                            .font(ChakaFont.metaStrong)
                            .disabled(store.isBusy || store.isUpgradingHelper)
                        }
                    } else if helperInstalled {
                        Button(role: .destructive) {
                            confirmRemoveTUN = true
                        } label: {
                            HStack(spacing: 5) {
                                if store.isUpgradingHelper {
                                    ProgressView().controlSize(.mini).tint(ChakaTheme.danger)
                                }
                                Text(l10n.text(.removeEllipsis))
                            }
                        }
                        .buttonStyle(ChakaDestructiveTextButtonStyle())
                        .font(ChakaFont.metaStrong)
                        .disabled(store.isBusy || store.isUpgradingHelper)
                    } else {
                        Button {
                            Task { await store.installTUNService() }
                        } label: {
                            HStack(spacing: 5) {
                                if store.isUpgradingHelper {
                                    ProgressView().controlSize(.mini).tint(ChakaTheme.muted)
                                }
                                Text(l10n.text(.enable))
                            }
                        }
                        .buttonStyle(ChakaSecondaryButtonStyle(compact: true))
                        .disabled(store.isBusy || store.isUpgradingHelper)
                    }
                }
            }
            .confirmationDialog(
                l10n.text(.removeTunConfirmTitle),
                isPresented: $confirmRemoveTUN,
                titleVisibility: .visible
            ) {
                Button(l10n.text(.remove), role: .destructive) {
                    // Let AppKit finish dismissing the confirmation sheet before SecurityAgent opens.
                    Task {
                        try? await Task.sleep(for: .milliseconds(150))
                        await store.uninstallTUNService()
                    }
                }
                Button(l10n.text(.cancel), role: .cancel) {}
            } message: {
                Text(l10n.text(.removeTunConfirmBody))
            }

            // Card 2: Connection check (full width so IPv6 never clips)
            ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(l10n.text(.connectionCheck))
                            .font(ChakaFont.metaStrong)
                            .foregroundStyle(ChakaTheme.porcelain)
                        Spacer()
                        Button {
                            runCheck()
                        } label: {
                            HStack(spacing: 5) {
                                if isCheckingDiag {
                                    ProgressView().controlSize(.mini).tint(ChakaTheme.muted)
                                }
                                Text(l10n.text(.check))
                            }
                        }
                        .buttonStyle(ChakaSecondaryButtonStyle(compact: true))
                        .disabled(!store.isBound || isCheckingDiag || store.isBusy)
                    }

                    if let d = store.lastDiag {
                        diagResultBox(d)
                    }
                }
            }

            // Card 3: Tailnet management (explicit actions, no right-click mystery)
            ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(l10n.text(.manageTailnets))
                            .font(ChakaFont.metaStrong)
                            .foregroundStyle(ChakaTheme.porcelain)
                        Spacer()
                        Button {
                            onOpenAddTailnet()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(ChakaFont.captionStrong)
                                Text(l10n.text(.add))
                                    .font(ChakaFont.metaMedium)
                            }
                        }
                        .buttonStyle(ChakaSecondaryButtonStyle(compact: true))
                    }

                    if profiles.isEmpty {
                        Text(l10n.text(.tailnetEmptySettings))
                            .font(ChakaFont.caption)
                            .foregroundStyle(ChakaTheme.faint)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 2)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(profiles) { ts in
                                tailnetRow(ts)
                            }
                        }
                    }
                }
            }
            .confirmationDialog(
                l10n.format(.removeTailnetConfirmTitle, tailnetToRemove?.name ?? ""),
                isPresented: $confirmRemoveTailnet,
                titleVisibility: .visible,
                presenting: tailnetToRemove
            ) { target in
                Button(l10n.text(.remove), role: .destructive) {
                    tailnetToRemove = nil
                    Task { await store.removeTailnet(id: target.id) }
                }
                Button(l10n.text(.cancel), role: .cancel) {
                    tailnetToRemove = nil
                }
            } message: { _ in
                Text(l10n.text(.removeTailnetConfirmBody))
            }

            if let err = store.errorMessage, !err.isEmpty {
                Text(err)
                    .font(ChakaFont.caption)
                    .foregroundStyle(ChakaTheme.danger)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onDisappear {
            copyFeedbackTask?.cancel()
        }
    }

    private func diagResultBox(_ d: DiagResult) -> some View {
        let icon = d.ok ? (d.isExitIp ? "checkmark.circle.fill" : "exclamationmark.triangle.fill") : "xmark.circle.fill"
        let tint: Color = d.ok ? (d.isExitIp ? ChakaTheme.positive : ChakaTheme.warning) : ChakaTheme.danger

        return HStack(spacing: 8) {
            Image(systemName: icon)
                .font(ChakaFont.meta)
                .foregroundStyle(tint)

            if d.ok {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(d.isExitIp ? l10n.text(.protected) : l10n.text(.direct))
                            .font(ChakaFont.metaStrong)
                            .foregroundStyle(tint)
                        Text("\(d.rttMs) ms")
                            .font(ChakaFont.captionStrong.monospacedDigit())
                            .foregroundStyle(ChakaTheme.muted)
                    }
                    Text(d.clientIp ?? l10n.text(.unknown))
                        .font(ChakaFont.caption.monospacedDigit())
                        .foregroundStyle(ChakaTheme.porcelain)
                        .textSelection(.enabled)
                }
                Spacer()
                if let ip = d.clientIp, !ip.isEmpty {
                    Button(l10n.text(.copyIP), systemImage: copiedIP ? "checkmark" : "doc.on.doc") {
                        copyText(ip)
                    }
                    .labelStyle(.iconOnly)
                    .font(ChakaFont.captionStrong)
                    .buttonStyle(ChakaIconButtonStyle(size: 26))
                    .help(l10n.text(.copyIP))
                }
            } else {
                Text(d.errorMessage ?? l10n.text(.checkFailed))
                    .font(ChakaFont.caption)
                    .foregroundStyle(ChakaTheme.danger)
                    .textSelection(.enabled)
                Spacer()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                .fill(ChakaTheme.canvas)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                .strokeBorder(ChakaTheme.hairline, lineWidth: 1)
        )
    }

    private func tailnetRow(_ ts: TailnetProfile) -> some View {
        let isPending = ts.status == "starting" || ts.status == "needs_auth"
        let dotColor: Color = ts.active
            ? ChakaTheme.glacier
            : (isPending ? ChakaTheme.warning : ChakaTheme.faint.opacity(0.6))

        return HStack(spacing: 8) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(ts.name)
                        .font(ChakaFont.metaStrong)
                        .foregroundStyle(ChakaTheme.porcelain)
                    if ts.driver == .system {
                        StatusPill(text: l10n.text(.systemTailscale), tint: ChakaTheme.faint)
                    }
                }
                if let ip = ts.ips?.first, !ip.isEmpty {
                    Text(ip)
                        .font(ChakaFont.caption.monospacedDigit())
                        .foregroundStyle(ChakaTheme.faint)
                        .textSelection(.enabled)
                }
            }

            Spacer()

            if ts.status == "needs_auth", let auth = ts.authUrl, let url = URL(string: auth) {
                Button(l10n.text(.authorizeInBrowser)) {
                    NSWorkspace.shared.open(url)
                }
                .buttonStyle(ChakaTextButtonStyle())
                .font(ChakaFont.captionStrong)
            }

            if isPending {
                Button(l10n.text(.cancel)) {
                    Task { await store.cancelTailnetLogin(id: ts.id) }
                }
                .buttonStyle(ChakaDestructiveTextButtonStyle())
                .font(ChakaFont.captionStrong)
            } else if ts.driver == .embedded {
                Button(l10n.text(.remove), role: .destructive) {
                    tailnetToRemove = ts
                    confirmRemoveTailnet = true
                }
                .buttonStyle(ChakaDestructiveTextButtonStyle())
                .font(ChakaFont.captionStrong)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                .fill(ChakaTheme.canvas)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                .strokeBorder(ChakaTheme.hairline, lineWidth: 1)
        )
    }

    private func helperStatusLabel(_ helper: HelperInfo?, fallbackPrivileged: Bool) -> String {
        guard let helper else {
            return fallbackPrivileged ? l10n.text(.active) : l10n.text(.systemProxy)
        }
        switch helper.status {
        case .ready:
            return l10n.text(.active)
        case .outdated:
            return l10n.text(.helperUpdateAvailable)
        case .incompatible, .legacy:
            return l10n.text(.helperUpgradeNeeded)
        case .notInstalled:
            return l10n.text(.systemProxy)
        }
    }

    private func helperStatusTint(_ helper: HelperInfo?, fallbackPrivileged: Bool) -> Color {
        guard let helper else {
            return fallbackPrivileged ? ChakaTheme.positive : ChakaTheme.faint
        }
        switch helper.status {
        case .ready:
            return ChakaTheme.positive
        case .outdated:
            return ChakaTheme.warning
        case .incompatible, .legacy:
            return ChakaTheme.danger
        case .notInstalled:
            return ChakaTheme.faint
        }
    }

    private func helperSubtitle(_ helper: HelperInfo?, fallbackPrivileged: Bool) -> String {
        guard let helper else {
            return fallbackPrivileged ? l10n.text(.tunModeActiveA11y) : l10n.text(.needsAdminApproval)
        }
        switch helper.status {
        case .ready:
            if let mv = helper.mihomoVersion, !mv.isEmpty {
                return l10n.format(.helperCoreLabel, mv)
            }
            return l10n.text(.tunModeActiveA11y)
        case .outdated:
            return l10n.text(.helperOutdatedBanner)
        case .legacy:
            return l10n.text(.helperLegacyBanner)
        case .incompatible:
            return l10n.text(.helperIncompatibleBanner)
        case .notInstalled:
            return l10n.text(.needsAdminApproval)
        }
    }

    private func runCheck() {
        isCheckingDiag = true
        Task {
            await store.runDiag()
            isCheckingDiag = false
        }
    }

    private func copyText(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedIP = true
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            copiedIP = false
        }
    }
}
