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
        let isTUNPrivileged = store.state?.isTunPrivileged ?? false
        let profiles = store.state?.tailnets ?? []

        VStack(spacing: ChakaTheme.sectionGap) {
            // Card 1: All-app routing (TUN)
            ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(l10n.text(.allAppRouting))
                                .font(ChakaFont.metaStrong)
                                .foregroundStyle(ChakaTheme.porcelain)
                            StatusPill(
                                text: isTUNPrivileged ? l10n.text(.active) : l10n.text(.systemProxy),
                                tint: isTUNPrivileged ? ChakaTheme.positive : ChakaTheme.faint
                            )
                        }
                        Text(isTUNPrivileged ? l10n.text(.tunModeActiveA11y) : l10n.text(.needsAdminApproval))
                            .font(ChakaFont.caption)
                            .foregroundStyle(ChakaTheme.faint)
                    }
                    Spacer()
                    if isTUNPrivileged {
                        Button(l10n.text(.removeEllipsis), role: .destructive) {
                            confirmRemoveTUN = true
                        }
                        .buttonStyle(ChakaDestructiveTextButtonStyle())
                        .font(ChakaFont.metaStrong)
                        .disabled(store.isBusy)
                        .confirmationDialog(
                            l10n.text(.removeTunConfirmTitle),
                            isPresented: $confirmRemoveTUN,
                            titleVisibility: .visible
                        ) {
                            Button(l10n.text(.remove), role: .destructive) {
                                Task { await store.uninstallTUNService() }
                            }
                            Button(l10n.text(.cancel), role: .cancel) {}
                        } message: {
                            Text(l10n.text(.removeTunConfirmBody))
                        }
                    } else {
                        Button(l10n.text(.enable)) {
                            Task { await store.installTUNService() }
                        }
                        .buttonStyle(ChakaSecondaryButtonStyle(compact: true))
                        .disabled(store.isBusy)
                    }
                }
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
