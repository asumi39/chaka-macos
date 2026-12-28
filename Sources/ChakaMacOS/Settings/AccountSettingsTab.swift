import AppKit
import ChakaKit
import SwiftUI

struct AccountSettingsTab: View {
    let store: AppStore
    let onOpenSignIn: () -> Void

    @State private var confirmSignOut = false
    @State private var copiedInfo = false
    @State private var copyTask: Task<Void, Never>? = nil

    private var l10n: L10n { store.l10n }

    var body: some View {
        VStack(spacing: ChakaTheme.sectionGap) {
            // Card 1: Account status & Sign Out
            ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                if store.isBound, let account = store.state?.account {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(account.displayName)
                                .font(ChakaFont.headline)
                                .foregroundStyle(ChakaTheme.porcelain)
                            if let host = account.serviceHost {
                                Text(host)
                                    .font(ChakaFont.caption)
                                    .foregroundStyle(ChakaTheme.muted)
                            }
                            if let exp = account.expiresAt, !exp.isEmpty {
                                Text(l10n.format(.expiresPrefix, exp))
                                    .font(ChakaFont.caption.monospacedDigit())
                                    .foregroundStyle(ChakaTheme.faint)
                            }
                        }
                        Spacer()
                        Button(l10n.text(.signOutEllipsis), role: .destructive) {
                            confirmSignOut = true
                        }
                        .buttonStyle(ChakaDestructiveTextButtonStyle())
                        .font(ChakaFont.metaStrong)
                        .disabled(store.isBusy)
                        .confirmationDialog(
                            l10n.format(.signOutConfirmTitle, account.displayName),
                            isPresented: $confirmSignOut,
                            titleVisibility: .visible
                        ) {
                            Button(l10n.text(.signOut), role: .destructive) {
                                Task { await store.unbindAccount() }
                            }
                            Button(l10n.text(.cancel), role: .cancel) {}
                        } message: {
                            Text(l10n.text(.signOutConfirmBody))
                        }
                    }
                } else {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(l10n.text(.signedOut))
                                .font(ChakaFont.metaStrong)
                                .foregroundStyle(ChakaTheme.porcelain)
                            Text(l10n.text(.signedOutSettingsPrompt))
                                .font(ChakaFont.caption)
                                .foregroundStyle(ChakaTheme.faint)
                        }
                        Spacer()
                        Button(l10n.text(.openSignIn), action: onOpenSignIn)
                            .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
                    }
                }
            }

            // Card 2: Service & Runtime Details (always visible, clean LabeledContent)
            ChakaCard(padding: 14, cornerRadius: ChakaTheme.radiusCard) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(l10n.text(.details))
                            .font(ChakaFont.metaStrong)
                            .foregroundStyle(ChakaTheme.porcelain)
                        Spacer()
                        Button {
                            copyDiagnostics()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: copiedInfo ? "checkmark" : "doc.on.doc")
                                    .font(ChakaFont.captionStrong)
                                Text(copiedInfo ? l10n.text(.copied) : l10n.text(.copyInfo))
                                    .font(ChakaFont.captionStrong)
                            }
                        }
                        .buttonStyle(ChakaTextButtonStyle())
                    }

                    ChakaDivider()

                    VStack(alignment: .leading, spacing: 8) {
                        detailRow(l10n.text(.service), store.state?.account.serviceHost ?? "Chaka")
                        detailRow(l10n.text(.autoSync), store.autoSyncIntervalLabel)
                        detailRow(l10n.text(.appVersionLabel), "v\(store.appVersion)")
                        if let v = store.versionInfo {
                            detailRow(l10n.text(.core), v.coreVersion)
                            detailRow(l10n.text(.mode), v.kernelMode)
                            detailRow(l10n.text(.protocolLabel), "v\(v.protocolVersion)")
                        }
                    }
                }
            }
        }
        .onDisappear {
            copyTask?.cancel()
        }
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(ChakaFont.meta)
                .foregroundStyle(ChakaTheme.faint)
            Spacer(minLength: 12)
            Text(value)
                .font(ChakaFont.meta.monospacedDigit())
                .foregroundStyle(ChakaTheme.muted)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func copyDiagnostics() {
        var lines = [
            "App: v\(store.appVersion)",
            "Service: \(store.state?.account.serviceHost ?? "none")",
            "Auto-sync: \(store.autoSyncIntervalLabel)",
        ]
        if let v = store.versionInfo {
            lines.append("Core: \(v.coreVersion)")
            lines.append("Mode: \(v.kernelMode)")
            lines.append("Protocol: v\(v.protocolVersion)")
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
        copiedInfo = true
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            copiedInfo = false
        }
    }
}
