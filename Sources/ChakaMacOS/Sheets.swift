import AppKit
import ChakaKit
import SwiftUI

struct AddTailnetSheet: View {
    let store: AppStore
    var isPopover: Bool = false
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var hostname = ""
    @State private var authKey = ""
    @State private var controlUrl = ""
    @State private var acceptRoutes = true
    @State private var exitNode = ""
    @State private var localError: String? = nil

    private enum Field: Hashable {
        case name, hostname, authKey, controlUrl, exitNode
    }
    @FocusState private var focused: Field?

    private var l10n: L10n { store.l10n }

    private var canAdd: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !store.isBusy
    }

    var body: some View {
        ZStack {
            ChakaBackdrop()
            VStack(alignment: .leading, spacing: 12) {
                Text(l10n.text(.addTailnetTitle))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(ChakaTheme.porcelain)

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ChakaCard(padding: 12, cornerRadius: ChakaTheme.radiusCard) {
                            VStack(spacing: 9) {
                                fieldRow(l10n.text(.fieldName), placeholder: l10n.text(.fieldNamePlaceholder), text: $name, field: .name)
                                fieldRow(l10n.text(.fieldHostname), placeholder: l10n.text(.fieldHostnamePlaceholder), text: $hostname, field: .hostname)
                                secureRow(l10n.text(.fieldAuthKey), placeholder: l10n.text(.fieldAuthKeyPlaceholder), text: $authKey, field: .authKey)
                                fieldRow(l10n.text(.fieldServerURL), placeholder: l10n.text(.fieldServerURLPlaceholder), text: $controlUrl, field: .controlUrl)
                                fieldRow(l10n.text(.fieldExitNode), placeholder: l10n.text(.fieldExitNodePlaceholder), text: $exitNode, field: .exitNode)

                                Rectangle()
                                    .fill(ChakaTheme.hairline)
                                    .frame(height: 1)
                                    .padding(.vertical, 2)

                                Toggle(l10n.text(.acceptSubnetRoutes), isOn: $acceptRoutes)
                                    .font(.system(size: 12))
                                    .foregroundStyle(ChakaTheme.porcelain)
                                    .toggleStyle(.switch)
                                    .controlSize(.small)
                                    .tint(ChakaTheme.glacier)
                            }
                        }

                        if let err = localError ?? store.errorMessage, !err.isEmpty {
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
                    Button(l10n.text(.cancel)) { dismiss() }
                        .buttonStyle(ChakaTextButtonStyle())
                        .keyboardShortcut(.cancelAction)
                        .font(.system(size: 12))

                    Button {
                        submit()
                    } label: {
                        HStack(spacing: 5) {
                            if store.isBusy {
                                ProgressView().controlSize(.mini).tint(.white)
                            }
                            Text(l10n.text(.add))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                                .fill(canAdd ? ChakaTheme.cobaltFill : ChakaTheme.surfaceHover)
                        )
                        .foregroundStyle(canAdd ? Color.white : ChakaTheme.faint)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canAdd)
                }
            }
            .padding(18)
        }
        .preferredColorScheme(.dark)
        .frame(width: isPopover ? 336 : 368, height: 356)
        .onAppear { focused = .name }
        .onExitCommand { dismiss() }
    }

    private func submit() {
        localError = nil
        if let rawURL = opt(controlUrl), let parsed = URL(string: rawURL), parsed.scheme == nil || parsed.host == nil {
            localError = l10n.text(.invalidServerURL)
            return
        }
        let params = AddEmbeddedTailnetParams(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            hostname: opt(hostname),
            authKey: opt(authKey),
            controlUrl: opt(controlUrl),
            acceptRoutes: acceptRoutes,
            exitNode: opt(exitNode)
        )
        Task {
            if await store.addEmbeddedTailnet(params) {
                dismiss()
            }
        }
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
                                    infoRow(l10n.text(.service), "Chaka · cdn.asumi.xyz")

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
