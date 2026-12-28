import AppKit
import ChakaKit
import SwiftUI

/// Dedicated native utility window for official Tailscale browser OAuth (or auth key).
/// Hosting this outside `MenuBarExtra` prevents macOS from canceling OAuth when Safari takes focus.
struct AddTailnetView: View {
    let store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var hostname = ""
    @State private var authKey = ""
    @State private var acceptRoutes = true
    @State private var exitNode = ""
    @State private var showAdvanced = false
    @State private var localError: String? = nil

    @State private var pendingProfileID: String? = nil
    @State private var pendingAuthURL: String? = nil
    @State private var didComplete = false

    private var l10n: L10n { store.l10n }

    private var usingAuthKey: Bool {
        !authKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var canSubmit: Bool {
        guard !store.isBusy else { return false }
        if usingAuthKey {
            return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return true
    }

    private var pendingProfile: TailnetProfile? {
        guard let id = pendingProfileID else { return nil }
        return store.state?.tailnets.first { $0.id == id }
    }

    private var liveAuthURL: String? {
        if let u = pendingProfile?.authUrl, !u.isEmpty { return u }
        return pendingAuthURL
    }

    var body: some View {
        ZStack {
            ChakaBackdrop()

            VStack(spacing: 0) {
                headerBar
                    .padding(.leading, 76)
                    .padding(.trailing, ChakaTheme.pageMargin)
                    .frame(height: 36)
                    .background(WindowDragArea())

                ChakaDivider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(l10n.text(.tailnetOAuthSubtitle))
                            .font(ChakaFont.meta)
                            .foregroundStyle(ChakaTheme.muted)

                        if pendingProfileID != nil {
                            TailnetWaitingCard(l10n: l10n, authURL: liveAuthURL)
                        } else {
                            TailnetFormCard(
                                l10n: l10n,
                                name: $name,
                                hostname: $hostname,
                                authKey: $authKey,
                                exitNode: $exitNode,
                                acceptRoutes: $acceptRoutes,
                                showAdvanced: $showAdvanced
                            )
                        }

                        if let err = localError ?? pendingProfile?.error ?? store.errorMessage, !err.isEmpty {
                            ChakaInlineBanner(
                                systemImage: "exclamationmark.triangle.fill",
                                accent: ChakaTheme.danger,
                                message: err
                            )
                        }
                    }
                    .padding(ChakaTheme.pageMargin)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.automatic)

                ChakaDivider()

                HStack(spacing: 8) {
                    Spacer()
                    Button(l10n.text(.cancel)) {
                        cancelAndDismiss()
                    }
                    .buttonStyle(ChakaTextButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .font(ChakaFont.metaMedium)

                    if pendingProfileID == nil {
                        Button {
                            submit()
                        } label: {
                            HStack(spacing: 6) {
                                if store.isBusy {
                                    ProgressView().controlSize(.mini).tint(ChakaTheme.porcelain)
                                }
                                Text(usingAuthKey ? l10n.text(.add) : l10n.text(.signInWithTailscale))
                            }
                        }
                        .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canSubmit)
                    }
                }
                .padding(.horizontal, ChakaTheme.pageMargin)
                .frame(height: 46)
            }
            .ignoresSafeArea(.container, edges: .top)
        }
        .preferredColorScheme(.dark)
        .onExitCommand { cancelAndDismiss() }
        .onChange(of: store.state?.tailnets) { _, tailnets in
            guard let id = pendingProfileID,
                  let prof = tailnets?.first(where: { $0.id == id }) else { return }
            if let auth = prof.authUrl, !auth.isEmpty {
                pendingAuthURL = auth
            }
            if prof.status == "error", let err = prof.error, !err.isEmpty {
                localError = err
                return
            }
            if prof.active || prof.status == "connected" || prof.status == "idle" {
                didComplete = true
                dismiss()
            }
        }
        .onDisappear {
            if let id = pendingProfileID, !didComplete {
                Task { await store.cancelTailnetLogin(id: id) }
            }
        }
    }

    private var headerBar: some View {
        HStack {
            Text(l10n.text(.addTailnetTitle))
                .font(ChakaFont.headline)
                .foregroundStyle(ChakaTheme.porcelain)
            Spacer()
        }
    }

    private func submit() {
        localError = nil
        if usingAuthKey {
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty else {
                localError = l10n.text(.tailnetNameRequiredForKey)
                return
            }
            let params = AddEmbeddedTailnetParams(
                name: trimmedName,
                hostname: opt(hostname),
                authKey: opt(authKey),
                controlUrl: nil,
                acceptRoutes: acceptRoutes,
                exitNode: opt(exitNode)
            )
            Task {
                if await store.addEmbeddedTailnet(params) {
                    didComplete = true
                    dismiss()
                }
            }
            return
        }

        let params = StartTailnetLoginParams(
            name: opt(name),
            hostname: opt(hostname),
            acceptRoutes: acceptRoutes,
            exitNode: opt(exitNode)
        )
        Task {
            if let prof = await store.startTailnetLogin(params) {
                pendingProfileID = prof.id
                pendingAuthURL = prof.authUrl
                if prof.active || prof.status == "connected" || prof.status == "idle" {
                    didComplete = true
                    dismiss()
                }
            }
        }
    }

    private func cancelAndDismiss() {
        if let id = pendingProfileID, !didComplete {
            pendingProfileID = nil
            Task {
                await store.cancelTailnetLogin(id: id)
                dismiss()
            }
            return
        }
        dismiss()
    }

    private func opt(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? nil : s
    }
}
