import AppKit
import ChakaKit
import SwiftUI

struct UpdatesSettingsTab: View {
    let store: AppStore

    @Environment(\.openWindow) private var openWindow
    @State private var autoCheckDraft = true
    @State private var autoInstallDraft = true
    @State private var versionTapTimestamps: [Date] = []

    private var l10n: L10n { store.l10n }

    var body: some View {
        let info = store.updateInfo
        let hasUpdate = info?.status == .updateAvailable || info?.status == .updateRequired

        VStack(spacing: ChakaTheme.sectionGap) {
            // Card 1: Version, status, and in-app auto-updater actions
            ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        ChakanaEmblem(trayState: .proxy, size: 24)
                            .onTapGesture { handleVersionTap() }

                        HStack(spacing: 8) {
                            Text("Chaka v\(store.appVersion)")
                                .font(ChakaFont.metaStrong.monospacedDigit())
                                .foregroundStyle(ChakaTheme.porcelain)
                                .onTapGesture { handleVersionTap() }
                            StatusPill(text: statusBadgeText(info), tint: statusTint(info))
                        }

                        Spacer()

                        Button {
                            Task { await store.checkForUpdates(force: true) }
                        } label: {
                            HStack(spacing: 5) {
                                if store.isCheckingUpdate {
                                    ProgressView().controlSize(.mini).tint(ChakaTheme.muted)
                                }
                                Text(store.isCheckingUpdate ? l10n.text(.checking) : l10n.text(.checkForUpdates))
                            }
                        }
                        .buttonStyle(ChakaSecondaryButtonStyle(compact: true))
                        .disabled(store.isCheckingUpdate || isTransferring)
                    }

                    if let info, hasUpdate {
                        ChakaDivider()

                        VStack(alignment: .leading, spacing: 10) {
                            if let notes = info.releaseNotes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                                Text(notes)
                                    .font(ChakaFont.caption)
                                    .foregroundStyle(ChakaTheme.muted)
                                    .lineLimit(4)
                                    .textSelection(.enabled)
                            }

                            phaseProgressView

                            HStack(spacing: 10) {
                                primaryActionButton(info)

                                if let notesRaw = info.notesUrl,
                                   let notesURL = URL(string: notesRaw),
                                   notesURL != info.actionURL {
                                    Button(l10n.text(.releaseNotes)) {
                                        NSWorkspace.shared.open(notesURL)
                                    }
                                    .buttonStyle(ChakaTextButtonStyle())
                                    .font(ChakaFont.metaMedium)
                                }
                                Spacer()
                            }
                        }
                    }
                }
            }

            // Card 2: Automatic check & background auto-download toggles
            ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                VStack(spacing: 12) {
                    SettingsToggleRow(
                        title: l10n.text(.autoCheckUpdates),
                        isOn: $autoCheckDraft
                    )
                    .onChange(of: autoCheckDraft) { _, newVal in
                        let current = store.updateInfo?.autoCheck ?? true
                        guard newVal != current else { return }
                        Task { await store.setAutoCheckUpdates(newVal) }
                    }

                    ChakaDivider()

                    SettingsToggleRow(
                        title: l10n.text(.autoInstallUpdates),
                        subtitle: l10n.text(.autoInstallUpdatesSubtitle),
                        isOn: $autoInstallDraft
                    )
                    .onChange(of: autoInstallDraft) { _, newVal in
                        guard newVal != store.autoInstallUpdates else { return }
                        store.autoInstallUpdates = newVal
                    }
                }
            }

            if let err = store.updateError ?? (info?.status == .error ? info?.error : nil), !err.isEmpty {
                ChakaInlineBanner(
                    systemImage: "exclamationmark.triangle.fill",
                    accent: ChakaTheme.danger,
                    message: err
                )
            }
        }
        .onAppear {
            autoCheckDraft = store.updateInfo?.autoCheck ?? true
            autoInstallDraft = store.autoInstallUpdates
        }
        .onChange(of: store.updateInfo?.autoCheck) { _, newVal in
            let target = newVal ?? true
            if autoCheckDraft != target {
                autoCheckDraft = target
            }
        }
        .onChange(of: store.autoInstallUpdates) { _, newVal in
            if autoInstallDraft != newVal {
                autoInstallDraft = newVal
            }
        }
    }

    private var isTransferring: Bool {
        switch store.appUpdatePhase {
        case .downloading, .verifying, .installing:
            return true
        default:
            return false
        }
    }

    @ViewBuilder
    private var phaseProgressView: some View {
        switch store.appUpdatePhase {
        case .downloading(let frac):
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: min(1.0, max(0.0, frac)))
                    .tint(ChakaTheme.cobaltBright)
                Text(l10n.format(.downloadingUpdate, "\(Int((frac * 100).rounded()))%"))
                    .font(ChakaFont.caption.monospacedDigit())
                    .foregroundStyle(ChakaTheme.muted)
            }
        case .verifying:
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini).tint(ChakaTheme.cobaltBright)
                Text(l10n.text(.verifyingUpdate))
                    .font(ChakaFont.caption)
                    .foregroundStyle(ChakaTheme.muted)
            }
        case .installing:
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini).tint(ChakaTheme.cobaltBright)
                Text(l10n.text(.installingUpdate))
                    .font(ChakaFont.caption)
                    .foregroundStyle(ChakaTheme.muted)
            }
        case .readyToRestart(let ver, _):
            Text(l10n.format(.updateReadyToRestart, "v\(ver)"))
                .font(ChakaFont.caption)
                .foregroundStyle(ChakaTheme.positive)
        case .failed(let msg):
            Text(msg)
                .font(ChakaFont.caption)
                .foregroundStyle(ChakaTheme.danger)
                .textSelection(.enabled)
        case .idle:
            EmptyView()
        }
    }

    @ViewBuilder
    private func primaryActionButton(_ info: UpdateInfo) -> some View {
        switch store.appUpdatePhase {
        case .readyToRestart:
            Button(l10n.text(.restartToUpdate)) {
                store.restartToApplyUpdate()
            }
            .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
        case .downloading, .verifying, .installing:
            EmptyView()
        default:
            if store.canSelfUpdateCurrentOffer {
                Button(l10n.text(.updateNow)) {
                    store.installOrApplyAppUpdate()
                }
                .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
            } else if info.actionURL != nil {
                Button(l10n.text(.downloadUpdate)) {
                    store.installOrApplyAppUpdate()
                }
                .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
            }
        }
    }

    private func statusBadgeText(_ info: UpdateInfo?) -> String {
        guard let info else { return l10n.text(.updateNotConfigured) }
        switch info.status {
        case .upToDate:
            return l10n.text(.upToDate)
        case .updateAvailable:
            return l10n.format(.updateAvailableBadge, info.displayLatestVersion)
        case .updateRequired:
            return l10n.format(.updateRequiredBadge, info.displayMinVersion.isEmpty ? info.displayLatestVersion : info.displayMinVersion)
        case .error:
            return l10n.text(.checkFailed)
        case .unconfigured:
            return l10n.text(.updateNotConfigured)
        }
    }

    private func statusTint(_ info: UpdateInfo?) -> Color {
        guard let info else { return ChakaTheme.faint }
        switch info.status {
        case .updateRequired, .error: return ChakaTheme.danger
        case .updateAvailable: return ChakaTheme.cobaltBright
        case .upToDate: return ChakaTheme.positive
        case .unconfigured: return ChakaTheme.faint
        }
    }

    private func handleVersionTap() {
        let now = Date()
        versionTapTimestamps = versionTapTimestamps.filter { now.timeIntervalSince($0) <= 3.0 }
        versionTapTimestamps.append(now)
        if versionTapTimestamps.count >= 5 {
            versionTapTimestamps.removeAll()
            openWindow(id: "debug-console")
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
