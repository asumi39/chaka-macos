import AppKit
import ChakaKit
import SwiftUI

struct UpdatesSettingsTab: View {
    let store: AppStore

    @State private var autoCheckDraft = true

    private var l10n: L10n { store.l10n }

    var body: some View {
        let info = store.updateInfo
        let hasUpdate = info?.status == .updateAvailable || info?.status == .updateRequired

        VStack(spacing: ChakaTheme.sectionGap) {
            // Card 1: Version & Status (update source driven strictly by backend runtime JSON)
            ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        ChakanaEmblem(trayState: .proxy, size: 24)

                        HStack(spacing: 8) {
                            Text("Chaka v\(store.appVersion)")
                                .font(ChakaFont.metaStrong.monospacedDigit())
                                .foregroundStyle(ChakaTheme.porcelain)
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
                        .disabled(store.isCheckingUpdate)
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

                            HStack(spacing: 10) {
                                if let url = info.actionURL {
                                    Button(l10n.text(.downloadUpdate)) {
                                        NSWorkspace.shared.open(url)
                                    }
                                    .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
                                }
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

            // Card 2: Automatic check toggle
            ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                SettingsToggleRow(
                    title: l10n.text(.autoCheckUpdates),
                    isOn: $autoCheckDraft
                )
                .onChange(of: autoCheckDraft) { _, newVal in
                    let current = store.updateInfo?.autoCheck ?? true
                    guard newVal != current else { return }
                    Task { await store.setAutoCheckUpdates(newVal) }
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
        }
        .onChange(of: store.updateInfo?.autoCheck) { _, newVal in
            let target = newVal ?? true
            if autoCheckDraft != target {
                autoCheckDraft = target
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
}
