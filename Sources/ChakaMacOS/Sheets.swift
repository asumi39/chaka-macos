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
                        .font(ChakaFont.sheetTitle)
                        .foregroundStyle(ChakaTheme.porcelain)
                    Text(l10n.text(.tailnetOAuthSubtitle))
                        .font(ChakaFont.meta)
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
                                .font(ChakaFont.caption)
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
                    .font(ChakaFont.meta)

                    if pendingProfileID == nil {
                        Button {
                            submit()
                        } label: {
                            HStack(spacing: 5) {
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
            VStack(alignment: .leading, spacing: 10) {
                stackedField(l10n.text(.fieldName), placeholder: l10n.text(.fieldNameOptionalPlaceholder), text: $name, field: .name)

                ChakaDivider()

                Toggle(l10n.text(.acceptSubnetRoutes), isOn: $acceptRoutes)
                    .font(ChakaFont.meta)
                    .foregroundStyle(ChakaTheme.porcelain)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(ChakaTheme.cobalt)

                ChakaDivider()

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
                            .font(ChakaFont.captionStrong)
                            .foregroundStyle(ChakaTheme.faint)
                            .rotationEffect(.degrees(showAdvanced ? 90 : 0))
                        Text(l10n.text(.advancedOptions))
                            .font(ChakaFont.metaStrong)
                            .foregroundStyle(ChakaTheme.muted)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                    .padding(.vertical, 2)
                }
                .buttonStyle(ChakaTextButtonStyle())

                if showAdvanced {
                    VStack(alignment: .leading, spacing: 10) {
                        stackedField(l10n.text(.fieldHostname), placeholder: l10n.text(.fieldHostnamePlaceholder), text: $hostname, field: .hostname)
                        stackedField(l10n.text(.fieldExitNode), placeholder: l10n.text(.fieldExitNodePlaceholder), text: $exitNode, field: .exitNode)
                        stackedSecureField(l10n.text(.fieldAuthKey), placeholder: l10n.text(.fieldAuthKeyPlaceholder), text: $authKey, field: .authKey)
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
                        .font(ChakaFont.bodyStrong)
                        .foregroundStyle(ChakaTheme.porcelain)
                    Text(l10n.text(.waitingForTailscaleSignInBody))
                        .font(ChakaFont.meta)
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
                                    .font(ChakaFont.captionStrong)
                                Text(l10n.text(.openBrowser))
                            }
                        }
                        .buttonStyle(ChakaPrimaryButtonStyle(compact: true))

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
                                    .font(ChakaFont.captionStrong)
                                Text(copiedLink ? l10n.text(.copied) : l10n.text(.copyLink))
                            }
                        }
                        .buttonStyle(ChakaSecondaryButtonStyle(compact: true))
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

    private func stackedField(_ label: String, placeholder: String, text: Binding<String>, field: Field) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(ChakaFont.captionStrong)
                .foregroundStyle(ChakaTheme.muted)
            TextField(
                "",
                text: text,
                prompt: Text(placeholder).foregroundStyle(ChakaTheme.faint)
            )
            .textFieldStyle(.plain)
            .font(ChakaFont.meta)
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

    private func stackedSecureField(_ label: String, placeholder: String, text: Binding<String>, field: Field) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(ChakaFont.captionStrong)
                .foregroundStyle(ChakaTheme.muted)
            SecureField(
                "",
                text: text,
                prompt: Text(placeholder).foregroundStyle(ChakaTheme.faint)
            )
            .textFieldStyle(.plain)
            .font(ChakaFont.meta)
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
    @State private var showUpdateSource = false
    @State private var customFeedDraft = ""
    @State private var isCheckingDiag = false

    private var l10n: L10n { store.l10n }

    var body: some View {
        ZStack {
            ChakaBackdrop()
            VStack(alignment: .leading, spacing: 12) {
                Text(l10n.text(.settings))
                    .font(ChakaFont.sheetTitle)
                    .foregroundStyle(ChakaTheme.porcelain)

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        // Group 1: Connection & Routing
                        ChakaCard(padding: 12, cornerRadius: ChakaTheme.radiusCard) {
                            VStack(spacing: 10) {
                                HStack {
                                    Text(l10n.text(.language))
                                        .font(ChakaFont.metaStrong)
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

                                ChakaDivider()

                                Toggle(
                                    l10n.text(.launchAtLogin),
                                    isOn: Binding(
                                        get: { store.launchAtLogin },
                                        set: { store.launchAtLogin = $0 }
                                    )
                                )
                                .font(ChakaFont.metaStrong)
                                .foregroundStyle(ChakaTheme.porcelain)
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .tint(ChakaTheme.cobalt)

                                HStack(alignment: .center, spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(l10n.text(.silentLaunch))
                                            .font(ChakaFont.metaStrong)
                                            .foregroundStyle(ChakaTheme.porcelain)
                                        Text(l10n.text(.silentLaunchSubtitle))
                                            .font(ChakaFont.caption)
                                            .foregroundStyle(ChakaTheme.faint)
                                    }
                                    Spacer()
                                    Toggle(
                                        l10n.text(.silentLaunch),
                                        isOn: Binding(
                                            get: { store.silentLaunch },
                                            set: { store.silentLaunch = $0 }
                                        )
                                    )
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .controlSize(.small)
                                    .tint(ChakaTheme.cobalt)
                                }

                                ChakaDivider()

                                HStack {
                                    Text(l10n.text(.connectionCheck))
                                        .font(ChakaFont.metaStrong)
                                        .foregroundStyle(ChakaTheme.porcelain)
                                    Spacer()
                                    Button {
                                        isCheckingDiag = true
                                        Task {
                                            await store.runDiag()
                                            isCheckingDiag = false
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            if isCheckingDiag {
                                                ProgressView().controlSize(.mini).tint(ChakaTheme.muted)
                                            }
                                            Text(l10n.text(.check))
                                                .font(ChakaFont.meta)
                                        }
                                    }
                                    .buttonStyle(ChakaTextButtonStyle())
                                    .disabled(!store.isBound || isCheckingDiag || store.isBusy)
                                }

                                if let d = store.lastDiag {
                                    HStack(spacing: 6) {
                                        Image(systemName: d.ok ? (d.isExitIp ? "checkmark.circle.fill" : "exclamationmark.triangle.fill") : "xmark.circle.fill")
                                            .font(ChakaFont.caption)
                                            .foregroundStyle(d.ok ? (d.isExitIp ? ChakaTheme.positive : ChakaTheme.warning) : ChakaTheme.danger)
                                        if d.ok {
                                            Text("\(d.rttMs) ms")
                                                .font(ChakaFont.captionStrong.monospacedDigit())
                                                .foregroundStyle(ChakaTheme.porcelain)
                                            Text(d.clientIp ?? l10n.text(.unknown))
                                                .font(ChakaFont.caption.monospacedDigit())
                                                .foregroundStyle(ChakaTheme.muted)
                                                .textSelection(.enabled)
                                            Text(d.isExitIp ? l10n.text(.protected) : l10n.text(.direct))
                                                .font(ChakaFont.caption)
                                                .foregroundStyle(d.isExitIp ? ChakaTheme.positive : ChakaTheme.warning)
                                        } else {
                                            Text(d.errorMessage ?? l10n.text(.checkFailed))
                                                .font(ChakaFont.caption)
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
                                            .font(ChakaFont.caption)
                                            .buttonStyle(ChakaIconButtonStyle(size: 20))
                                            .help(l10n.text(.copyIP))
                                        }
                                    }
                                }

                                ChakaDivider()

                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(l10n.text(.allAppRouting))
                                            .font(ChakaFont.metaStrong)
                                            .foregroundStyle(ChakaTheme.porcelain)
                                        Text((store.state?.isTunPrivileged ?? false) ? l10n.text(.active) : l10n.text(.needsAdminApproval))
                                            .font(ChakaFont.caption)
                                            .foregroundStyle(ChakaTheme.faint)
                                    }
                                    Spacer()
                                    if store.state?.isTunPrivileged ?? false {
                                        Button(l10n.text(.removeEllipsis), role: .destructive) {
                                            confirmRemoveTUN = true
                                        }
                                        .buttonStyle(ChakaDestructiveTextButtonStyle())
                                        .font(ChakaFont.metaStrong)
                                        .disabled(store.isBusy)
                                    } else {
                                        Button(l10n.text(.enable)) {
                                            Task { await store.installTUNService() }
                                        }
                                        .buttonStyle(ChakaTextButtonStyle())
                                        .font(ChakaFont.metaStrong)
                                        .disabled(store.isBusy)
                                    }
                                }
                            }
                        }

                        // Group 2: Software Update
                        softwareUpdateCard

                        // Group 3: Account & Service
                        ChakaCard(padding: 12, cornerRadius: ChakaTheme.radiusCard) {
                            VStack(spacing: 10) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(l10n.text(.account))
                                            .font(ChakaFont.metaStrong)
                                            .foregroundStyle(ChakaTheme.porcelain)
                                        Text(store.state?.account.displayName ?? l10n.text(.signedOut))
                                            .font(ChakaFont.caption)
                                            .foregroundStyle(ChakaTheme.faint)
                                    }
                                    Spacer()
                                    Button(l10n.text(.signOutEllipsis), role: .destructive) {
                                        confirmSignOut = true
                                    }
                                    .buttonStyle(ChakaDestructiveTextButtonStyle())
                                    .font(ChakaFont.metaStrong)
                                    .disabled(store.isBusy)
                                }

                                if let v = store.versionInfo {
                                    ChakaDivider()
                                    infoRow(
                                        l10n.text(.service),
                                        store.state?.account.serviceHost ?? "Chaka"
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
                                                .font(ChakaFont.captionStrong)
                                                .foregroundStyle(ChakaTheme.faint)
                                                .rotationEffect(.degrees(showDetails ? 90 : 0))
                                            Text(l10n.text(.details))
                                                .font(ChakaFont.captionStrong)
                                                .foregroundStyle(ChakaTheme.faint)
                                            Spacer()
                                        }
                                        .contentShape(Rectangle())
                                        .padding(.vertical, 2)
                                    }
                                    .buttonStyle(ChakaTextButtonStyle())
                                    .accessibilityLabel(l10n.text(.details))
                                    .accessibilityValue(showDetails ? l10n.text(.detailsExpanded) : l10n.text(.detailsCollapsed))

                                    if showDetails {
                                        VStack(spacing: 4) {
                                            infoRow(l10n.text(.autoSync), store.autoSyncIntervalLabel)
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
                                .font(ChakaFont.caption)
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
                        .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(18)
        }
        .preferredColorScheme(.dark)
        .frame(width: isPopover ? 336 : 352, height: 432)
        .onAppear {
            customFeedDraft = store.updateInfo?.customFeedUrl ?? ""
        }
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

    private var softwareUpdateCard: some View {
        let info = store.updateInfo
        let autoCheckBinding = Binding<Bool>(
            get: { info?.autoCheck ?? true },
            set: { newVal in
                Task { await store.saveUpdateConfig(feedURL: nil, autoCheck: newVal) }
            }
        )
        let statusText: String = {
            let ver = l10n.format(.versionLabel, store.appVersion)
            guard let info else { return ver }
            switch info.status {
            case .upToDate:
                return "\(ver) · \(l10n.text(.upToDate))"
            case .updateAvailable:
                return "\(ver) · \(l10n.format(.updateAvailableBadge, info.displayLatestVersion))"
            case .updateRequired:
                return "\(ver) · \(l10n.format(.updateRequiredBadge, info.displayMinVersion.isEmpty ? info.displayLatestVersion : info.displayMinVersion))"
            case .error:
                return info.error ?? l10n.text(.checkFailed)
            case .unconfigured:
                return "\(ver) · \(l10n.text(.updateNotConfigured))"
            }
        }()
        let statusColor: Color = {
            guard let info else { return ChakaTheme.faint }
            switch info.status {
            case .updateRequired, .error: return ChakaTheme.danger
            case .updateAvailable: return ChakaTheme.glacier
            case .upToDate: return ChakaTheme.positive
            case .unconfigured: return ChakaTheme.faint
            }
        }()
        let sourceLabel: String = {
            switch info?.source {
            case "custom": return l10n.text(.updateSourceCustom)
            case "backend", "inline": return l10n.text(.updateSourceService)
            case "default": return l10n.text(.updateSourceDefault)
            default: return l10n.text(.updateSourceAuto)
            }
        }()

        return ChakaCard(padding: 12, cornerRadius: ChakaTheme.radiusCard) {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.text(.softwareUpdate))
                            .font(ChakaFont.metaStrong)
                            .foregroundStyle(ChakaTheme.porcelain)
                        Text(statusText)
                            .font(ChakaFont.caption)
                            .foregroundStyle(statusColor)
                            .lineLimit(2)
                    }
                    Spacer()
                    if let info, (info.status == .updateAvailable || info.status == .updateRequired), let url = info.actionURL {
                        Button(l10n.text(.downloadUpdate)) {
                            NSWorkspace.shared.open(url)
                        }
                        .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
                        .font(ChakaFont.captionStrong)
                    }
                    Button {
                        Task { await store.checkForUpdates(force: true) }
                    } label: {
                        HStack(spacing: 4) {
                            if store.isCheckingUpdate {
                                ProgressView().controlSize(.mini).tint(ChakaTheme.muted)
                            }
                            Text(store.isCheckingUpdate ? l10n.text(.checking) : l10n.text(.checkForUpdates))
                                .font(ChakaFont.meta)
                        }
                    }
                    .buttonStyle(ChakaTextButtonStyle())
                    .disabled(store.isCheckingUpdate)
                }

                ChakaDivider()

                Toggle(l10n.text(.autoCheckUpdates), isOn: autoCheckBinding)
                    .font(ChakaFont.meta)
                    .foregroundStyle(ChakaTheme.porcelain)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(ChakaTheme.cobalt)

                Button {
                    if reduceMotion {
                        showUpdateSource.toggle()
                    } else {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            showUpdateSource.toggle()
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.right")
                            .font(ChakaFont.captionStrong)
                            .foregroundStyle(ChakaTheme.faint)
                            .rotationEffect(.degrees(showUpdateSource ? 90 : 0))
                        Text(l10n.text(.updateSource))
                            .font(ChakaFont.captionStrong)
                            .foregroundStyle(ChakaTheme.faint)
                        Spacer()
                        Text(sourceLabel)
                            .font(ChakaFont.caption)
                            .foregroundStyle(ChakaTheme.muted)
                    }
                    .contentShape(Rectangle())
                    .padding(.vertical, 2)
                }
                .buttonStyle(ChakaTextButtonStyle())

                if showUpdateSource {
                    VStack(alignment: .leading, spacing: 6) {
                        TextField(
                            "",
                            text: $customFeedDraft,
                            prompt: Text(l10n.text(.updateSourcePlaceholder)).foregroundStyle(ChakaTheme.faint)
                        )
                        .textFieldStyle(.plain)
                        .font(ChakaFont.caption)
                        .foregroundStyle(ChakaTheme.porcelain)
                        .padding(.horizontal, 9)
                        .frame(height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                                .fill(ChakaTheme.canvas)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                                .strokeBorder(ChakaTheme.hairline, lineWidth: 1)
                        )

                        HStack(spacing: 8) {
                            Spacer()
                            if !(info?.customFeedUrl ?? "").isEmpty || !customFeedDraft.isEmpty {
                                Button(l10n.text(.clear)) {
                                    customFeedDraft = ""
                                    Task {
                                        if await store.saveUpdateConfig(feedURL: "", autoCheck: nil) {
                                            await store.checkForUpdates(force: true)
                                        }
                                    }
                                }
                                .buttonStyle(ChakaTextButtonStyle())
                                .font(ChakaFont.captionStrong)
                            }
                            Button(l10n.text(.save)) {
                                let trimmed = customFeedDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                                Task {
                                    if await store.saveUpdateConfig(feedURL: trimmed, autoCheck: nil) {
                                        await store.checkForUpdates(force: true)
                                    }
                                }
                            }
                            .buttonStyle(ChakaSecondaryButtonStyle(compact: true))
                            .font(ChakaFont.captionStrong)
                        }
                    }
                    .padding(.top, 2)
                }

                if let err = store.updateError, !err.isEmpty {
                    Text(err)
                        .font(ChakaFont.caption)
                        .foregroundStyle(ChakaTheme.danger)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(ChakaFont.caption)
                .foregroundStyle(ChakaTheme.faint)
            Spacer()
            Text(value)
                .font(ChakaFont.caption.monospacedDigit())
                .foregroundStyle(ChakaTheme.muted)
        }
    }
}
