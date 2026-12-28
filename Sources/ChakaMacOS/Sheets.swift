import AppKit
import ChakaKit
import SwiftUI

struct AddTailnetSheet: View {
    let store: AppStore
    var isPopover: Bool = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var name = ""
    @State private var hostname = ""
    @State private var authKey = ""
    @State private var acceptRoutes = true
    @State private var exitNode = ""
    @State private var showAdvanced = false
    @State private var localError: String? = nil

    @State private var pendingProfileID: String? = nil
    @State private var pendingAuthURL: String? = nil
    @State private var copiedLink = false
    @State private var didComplete = false

    private enum Field: Hashable {
        case name, hostname, authKey, exitNode
    }
    @FocusState private var focused: Field?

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
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(l10n.text(.addTailnetTitle))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(ChakaTheme.porcelain)
                    Text(l10n.text(.tailnetOAuthSubtitle))
                        .font(.system(size: 11.5))
                        .foregroundStyle(ChakaTheme.muted)
                        .lineLimit(2)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if pendingProfileID != nil {
                            waitingCard
                        } else {
                            formCard
                        }

                        if let err = localError ?? pendingProfile?.error ?? store.errorMessage, !err.isEmpty {
                            Text(err)
                                .font(.system(size: 11))
                                .foregroundStyle(ChakaTheme.danger)
                                .textSelection(.enabled)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.automatic)

                HStack(spacing: 8) {
                    Spacer()
                    Button(l10n.text(.cancel)) {
                        cancelAndDismiss()
                    }
                    .buttonStyle(ChakaTextButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .font(.system(size: 12))

                    if pendingProfileID == nil {
                        Button {
                            submit()
                        } label: {
                            HStack(spacing: 5) {
                                if store.isBusy {
                                    ProgressView().controlSize(.mini).tint(.white)
                                }
                                Text(usingAuthKey ? l10n.text(.add) : l10n.text(.signInWithTailscale))
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                                    .fill(canSubmit ? ChakaTheme.cobaltFill : ChakaTheme.surfaceHover)
                            )
                            .foregroundStyle(canSubmit ? Color.white : ChakaTheme.faint)
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canSubmit)
                    }
                }
            }
            .padding(18)
        }
        .preferredColorScheme(.dark)
        .frame(width: isPopover ? 336 : 368, height: 344)
        .onAppear { focused = .name }
        .onExitCommand { cancelAndDismiss() }
        .onChange(of: store.state?.tailnets) { _, tailnets in
            guard let id = pendingProfileID else { return }
            guard let prof = tailnets?.first(where: { $0.id == id }) else { return }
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

    private var formCard: some View {
        ChakaCard(padding: 12, cornerRadius: ChakaTheme.radiusCard) {
            VStack(spacing: 9) {
                fieldRow(l10n.text(.fieldName), placeholder: l10n.text(.fieldNameOptionalPlaceholder), text: $name, field: .name)

                Rectangle()
                    .fill(ChakaTheme.hairline)
                    .frame(height: 1)
                    .padding(.vertical, 1)

                Toggle(l10n.text(.acceptSubnetRoutes), isOn: $acceptRoutes)
                    .font(.system(size: 12))
                    .foregroundStyle(ChakaTheme.porcelain)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(ChakaTheme.glacier)

                Rectangle()
                    .fill(ChakaTheme.hairline)
                    .frame(height: 1)
                    .padding(.vertical, 1)

                Button {
                    if reduceMotion {
                        showAdvanced.toggle()
                    } else {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            showAdvanced.toggle()
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(ChakaTheme.faint)
                            .rotationEffect(.degrees(showAdvanced ? 90 : 0))
                        Text(l10n.text(.advancedOptions))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(ChakaTheme.muted)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                    .padding(.vertical, 2)
                }
                .buttonStyle(.plain)

                if showAdvanced {
                    VStack(spacing: 9) {
                        fieldRow(l10n.text(.fieldHostname), placeholder: l10n.text(.fieldHostnamePlaceholder), text: $hostname, field: .hostname)
                        fieldRow(l10n.text(.fieldExitNode), placeholder: l10n.text(.fieldExitNodePlaceholder), text: $exitNode, field: .exitNode)
                        secureRow(l10n.text(.fieldAuthKey), placeholder: l10n.text(.fieldAuthKeyPlaceholder), text: $authKey, field: .authKey)
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    private var waitingCard: some View {
        ChakaCard(padding: 16, cornerRadius: ChakaTheme.radiusCard) {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.small)
                    .tint(ChakaTheme.glacier)

                VStack(spacing: 4) {
                    Text(l10n.text(.waitingForTailscaleSignIn))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ChakaTheme.porcelain)
                    Text(l10n.text(.waitingForTailscaleSignInBody))
                        .font(.system(size: 11.5))
                        .foregroundStyle(ChakaTheme.muted)
                        .multilineTextAlignment(.center)
                }

                if let auth = liveAuthURL, let url = URL(string: auth) {
                    HStack(spacing: 8) {
                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.up.right.square")
                                    .font(.system(size: 11))
                                Text(l10n.text(.openBrowser))
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                                    .fill(ChakaTheme.cobaltFill)
                            )
                            .foregroundStyle(Color.white)
                        }
                        .buttonStyle(.plain)

                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(auth, forType: .string)
                            copiedLink = true
                            Task {
                                try? await Task.sleep(for: .seconds(2))
                                copiedLink = false
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: copiedLink ? "checkmark" : "doc.on.doc")
                                    .font(.system(size: 10.5))
                                Text(copiedLink ? l10n.text(.copied) : l10n.text(.copyLink))
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .padding(.horizontal, 11)
                            .frame(height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                                    .fill(ChakaTheme.surfaceHover)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                                    .strokeBorder(ChakaTheme.hairlineStrong, lineWidth: 1)
                            )
                            .foregroundStyle(ChakaTheme.porcelain)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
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

    private func fieldRow(_ label: String, placeholder: String, text: Binding<String>, field: Field) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(ChakaTheme.muted)
                .frame(width: 72, alignment: .leading)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(ChakaTheme.porcelain)
                .focused($focused, equals: field)
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                        .fill(ChakaTheme.canvas)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                        .strokeBorder(focused == field ? ChakaTheme.cobalt : ChakaTheme.hairline, lineWidth: 1)
                )
        }
    }

    private func secureRow(_ label: String, placeholder: String, text: Binding<String>, field: Field) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(ChakaTheme.muted)
                .frame(width: 72, alignment: .leading)
            SecureField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(ChakaTheme.porcelain)
                .focused($focused, equals: field)
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                        .fill(ChakaTheme.canvas)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                        .strokeBorder(focused == field ? ChakaTheme.cobalt : ChakaTheme.hairline, lineWidth: 1)
                )
        }
    }

    private func opt(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? nil : s
    }
}

struct SettingsSheet: View {
    let store: AppStore
    var isPopover: Bool = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var confirmSignOut = false
    @State private var confirmRemoveTUN = false
    @State private var showDetails = false

    private var l10n: L10n { store.l10n }

    var body: some View {
        ZStack {
            ChakaBackdrop()
            VStack(alignment: .leading, spacing: 12) {
                Text(l10n.text(.settings))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(ChakaTheme.porcelain)

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ChakaCard(padding: 12, cornerRadius: ChakaTheme.radiusCard) {
                            VStack(spacing: 10) {
                                // Language
                                HStack {
                                    Text(l10n.text(.language))
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(ChakaTheme.porcelain)
                                    Spacer()
                                    Picker(
                                        l10n.text(.language),
                                        selection: Binding(
                                            get: { store.language },
                                            set: { store.language = $0 }
                                        )
                                    ) {
                                        ForEach(AppLanguage.allCases) { lang in
                                            Text(lang.nativeLabel(in: store.locale))
                                                .tag(lang)
                                        }
                                    }
                                    .labelsHidden()
                                    .pickerStyle(.menu)
                                    .controlSize(.small)
                                    .frame(maxWidth: 150, alignment: .trailing)
                                }

                                Divider().overlay(ChakaTheme.hairline)

                                // Diagnostics
                                HStack {
                                    Text(l10n.text(.connectionCheck))
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(ChakaTheme.porcelain)
                                    Spacer()
                                    Button {
                                        Task { await store.runDiag() }
                                    } label: {
                                        HStack(spacing: 4) {
                                            if store.isBusy {
                                                ProgressView().controlSize(.mini).tint(ChakaTheme.muted)
                                            }
                                            Text(l10n.text(.check))
                                                .font(.system(size: 12))
                                        }
                                    }
                                    .buttonStyle(ChakaTextButtonStyle())
                                    .disabled(!store.isBound || store.isBusy)
                                }

                                if let d = store.lastDiag {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(d.ok ? (d.isExitIp ? ChakaTheme.positive : ChakaTheme.warning) : ChakaTheme.danger)
                                            .frame(width: 6, height: 6)
                                        if d.ok {
                                            Text("\(d.rttMs) ms")
                                                .font(.system(size: 11, weight: .medium).monospacedDigit())
                                                .foregroundStyle(ChakaTheme.porcelain)
                                            Text(d.clientIp ?? l10n.text(.unknown))
                                                .font(.system(size: 11).monospacedDigit())
                                                .foregroundStyle(ChakaTheme.muted)
                                                .textSelection(.enabled)
                                            Text(d.isExitIp ? l10n.text(.protected) : l10n.text(.direct))
                                                .font(.system(size: 11))
                                                .foregroundStyle(d.isExitIp ? ChakaTheme.positive : ChakaTheme.warning)
                                        } else {
                                            Text(d.errorMessage ?? l10n.text(.checkFailed))
                                                .font(.system(size: 11))
                                                .foregroundStyle(ChakaTheme.danger)
                                                .textSelection(.enabled)
                                        }
                                        Spacer()
                                        if d.ok, let ip = d.clientIp {
                                            Button(l10n.text(.copyIP), systemImage: "doc.on.doc") {
                                                NSPasteboard.general.clearContents()
                                                NSPasteboard.general.setString(ip, forType: .string)
                                            }
                                            .labelStyle(.iconOnly)
                                            .font(.system(size: 10))
                                            .buttonStyle(ChakaIconButtonStyle(size: 20))
                                            .help(l10n.text(.copyIP))
                                        }
                                    }
                                }

                                Divider().overlay(ChakaTheme.hairline)

                                // TUN / All-app routing
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(l10n.text(.allAppRouting))
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(ChakaTheme.porcelain)
                                        Text((store.state?.isTunPrivileged ?? false) ? l10n.text(.active) : l10n.text(.needsAdminApproval))
                                            .font(.system(size: 11))
                                            .foregroundStyle(ChakaTheme.faint)
                                    }
                                    Spacer()
                                    if store.state?.isTunPrivileged ?? false {
                                        Button(l10n.text(.removeEllipsis), role: .destructive) {
                                            confirmRemoveTUN = true
                                        }
                                        .buttonStyle(.plain)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(ChakaTheme.danger)
                                        .disabled(store.isBusy)
                                    } else {
                                        Button(l10n.text(.enable)) {
                                            Task { await store.installTUNService() }
                                        }
                                        .buttonStyle(ChakaTextButtonStyle())
                                        .font(.system(size: 12, weight: .medium))
                                        .disabled(store.isBusy)
                                    }
                                }

                                Divider().overlay(ChakaTheme.hairline)

                                // Account
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(l10n.text(.account))
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(ChakaTheme.porcelain)
                                        Text(store.state?.account.displayName ?? l10n.text(.signedOut))
                                            .font(.system(size: 11))
                                            .foregroundStyle(ChakaTheme.faint)
                                    }
                                    Spacer()
                                    Button(l10n.text(.signOutEllipsis), role: .destructive) {
                                        confirmSignOut = true
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(ChakaTheme.danger)
                                    .disabled(store.isBusy)
                                }

                                if let v = store.versionInfo {
                                    Divider().overlay(ChakaTheme.hairline)
                                    infoRow(
                                        l10n.text(.service),
                                        store.state?.account.serviceHost.map { "Chaka · \($0)" } ?? "Chaka"
                                    )

                                    Button {
                                        if reduceMotion {
                                            showDetails.toggle()
                                        } else {
                                            withAnimation(.easeInOut(duration: 0.18)) {
                                                showDetails.toggle()
                                            }
                                        }
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 9.5, weight: .semibold))
                                                .foregroundStyle(ChakaTheme.faint)
                                                .rotationEffect(.degrees(showDetails ? 90 : 0))
                                            Text(l10n.text(.details))
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(ChakaTheme.faint)
                                            Spacer()
                                        }
                                        .contentShape(Rectangle())
                                        .padding(.vertical, 2)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(l10n.text(.details))
                                    .accessibilityValue(showDetails ? l10n.text(.detailsExpanded) : l10n.text(.detailsCollapsed))

                                    if showDetails {
                                        VStack(spacing: 4) {
                                            infoRow(l10n.text(.core), v.coreVersion)
                                            infoRow(l10n.text(.mode), v.kernelMode)
                                            infoRow(l10n.text(.protocolLabel), "v\(v.protocolVersion)")
                                        }
                                        .padding(.top, 2)
                                    }
                                }
                            }
                        }

                        if let err = store.errorMessage, !err.isEmpty {
                            Text(err)
                                .font(.system(size: 11))
                                .foregroundStyle(ChakaTheme.danger)
                                .textSelection(.enabled)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.automatic)

                HStack {
                    Spacer()
                    Button(l10n.text(.done)) { dismiss() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                                .fill(ChakaTheme.cobaltFill)
                        )
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(18)
        }
        .preferredColorScheme(.dark)
        .frame(width: isPopover ? 336 : 352, height: 432)
        .onExitCommand { dismiss() }
        .confirmationDialog(
            l10n.format(.signOutConfirmTitle, store.state?.account.displayName ?? ""),
            isPresented: $confirmSignOut,
            titleVisibility: .visible
        ) {
            Button(l10n.text(.signOut), role: .destructive) {
                Task {
                    await store.unbindAccount()
                    dismiss()
                }
            }
            Button(l10n.text(.cancel), role: .cancel) {}
        } message: {
            Text(l10n.text(.signOutConfirmBody))
        }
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
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(ChakaTheme.faint)
            Spacer()
            Text(value)
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(ChakaTheme.muted)
        }
    }
}
