import AppKit
import ChakaKit
import SwiftUI

struct UpdatesSettingsTab: View {
    let store: AppStore

    @State private var autoCheckDraft = true
    @State private var customFeedDraft = ""
    @State private var isSavingFeed = false

    private var l10n: L10n { store.l10n }

    private var savedCustomFeed: String {
        store.updateInfo?.customFeedUrl ?? ""
    }

    private var trimmedDraft: String {
        customFeedDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isFeedDirty: Bool {
        trimmedDraft != savedCustomFeed
    }

    var body: some View {
        let info = store.updateInfo
        let hasUpdate = info?.status == .updateAvailable || info?.status == .updateRequired

        VStack(spacing: ChakaTheme.sectionGap) {
            // Card 1: Version & Status (two clean rows; zero 3-way horizontal collision)
            ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        ChakanaEmblem(trayState: .proxy, size: 24)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 8) {
                                Text("Chaka v\(store.appVersion)")
                                    .font(ChakaFont.metaStrong.monospacedDigit())
                                    .foregroundStyle(ChakaTheme.porcelain)
                                StatusPill(text: statusBadgeText(info), tint: statusTint(info))
                            }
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

            // Card 2: Preferences & Source (always visible, zero nested disclosure)
            ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                VStack(alignment: .leading, spacing: 12) {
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

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(l10n.text(.updateSource))
                                .font(ChakaFont.metaStrong)
                                .foregroundStyle(ChakaTheme.porcelain)
                            Spacer()
                            StatusPill(text: sourceLabel(info?.source), tint: ChakaTheme.muted)
                        }

                        InsetTextField(
                            label: l10n.text(.updateSource),
                            placeholder: l10n.text(.updateSourcePlaceholder),
                            text: $customFeedDraft
                        )
                        .labelsHidden()

                        HStack(spacing: 8) {
                            Spacer()
                            if !savedCustomFeed.isEmpty || !customFeedDraft.isEmpty {
                                Button(l10n.text(.clear)) {
                                    clearFeed()
                                }
                                .buttonStyle(ChakaTextButtonStyle())
                                .font(ChakaFont.metaMedium)
                                .disabled(isSavingFeed)
                            }
                            Button(l10n.text(.save)) {
                                saveFeed()
                            }
                            .buttonStyle(ChakaSecondaryButtonStyle(compact: true))
                            .disabled(!isFeedDirty || isSavingFeed)
                        }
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
            customFeedDraft = savedCustomFeed
        }
        .onChange(of: store.updateInfo?.autoCheck) { _, newVal in
            let target = newVal ?? true
            if autoCheckDraft != target {
                autoCheckDraft = target
            }
        }
        .onChange(of: store.updateInfo?.customFeedUrl) { _, newVal in
            let target = newVal ?? ""
            if customFeedDraft != target && !isSavingFeed {
                customFeedDraft = target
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

    private func sourceLabel(_ source: String?) -> String {
        switch source {
        case "custom": return l10n.text(.updateSourceCustom)
        case "backend", "inline": return l10n.text(.updateSourceService)
        case "default": return l10n.text(.updateSourceDefault)
        default: return l10n.text(.updateSourceAuto)
        }
    }

    private func saveFeed() {
        isSavingFeed = true
        let target = trimmedDraft
        Task {
            let ok = await store.saveUpdateConfig(feedURL: target, autoCheck: nil)
            if ok {
                await store.checkForUpdates(force: true)
            }
            isSavingFeed = false
        }
    }

    private func clearFeed() {
        customFeedDraft = ""
        isSavingFeed = true
        Task {
            let ok = await store.saveUpdateConfig(feedURL: "", autoCheck: nil)
            if ok {
                await store.checkForUpdates(force: true)
            }
            isSavingFeed = false
        }
    }
}
