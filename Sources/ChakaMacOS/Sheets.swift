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

    private var canAdd: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !store.isBusy
    }

    var body: some View {
        ZStack {
            ChakaBackdrop()
            VStack(alignment: .leading, spacing: 12) {
                Text("Add Tailnet")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(ChakaTheme.porcelain)

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ChakaCard(padding: 12, cornerRadius: ChakaTheme.radiusCard) {
                            VStack(spacing: 9) {
                                fieldRow("Name", placeholder: "Home or Work", text: $name, field: .name)
                                fieldRow("Hostname", placeholder: "chaka-mac (optional)", text: $hostname, field: .hostname)
                                secureRow("Auth key", placeholder: "tskey-auth-... (optional)", text: $authKey, field: .authKey)
                                fieldRow("Server URL", placeholder: "Default or custom URL (optional)", text: $controlUrl, field: .controlUrl)
                                fieldRow("Exit node", placeholder: "IP or node name (optional)", text: $exitNode, field: .exitNode)

                                Rectangle()
                                    .fill(ChakaTheme.hairline)
                                    .frame(height: 1)
                                    .padding(.vertical, 2)

                                Toggle("Accept subnet routes", isOn: $acceptRoutes)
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
                    Button("Cancel") { dismiss() }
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
                            Text("Add")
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
            localError = "Enter a valid server URL (for example https://headscale.example.com)."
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

    var body: some View {
        ZStack {
            ChakaBackdrop()
            VStack(alignment: .leading, spacing: 12) {
                Text("Settings")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(ChakaTheme.porcelain)

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ChakaCard(padding: 12, cornerRadius: ChakaTheme.radiusCard) {
                            VStack(spacing: 10) {
                                // Diagnostics
                                HStack {
                                    Text("Connection check")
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
                                            Text("Check")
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
                                            Text(d.clientIp ?? "Unknown")
                                                .font(.system(size: 11).monospacedDigit())
                                                .foregroundStyle(ChakaTheme.muted)
                                                .textSelection(.enabled)
                                            Text(d.isExitIp ? "Protected" : "Direct")
                                                .font(.system(size: 11))
                                                .foregroundStyle(d.isExitIp ? ChakaTheme.positive : ChakaTheme.warning)
                                        } else {
                                            Text(d.errorMessage ?? "Check failed")
                                                .font(.system(size: 11))
                                                .foregroundStyle(ChakaTheme.danger)
                                                .textSelection(.enabled)
                                        }
                                        Spacer()
                                        if d.ok, let ip = d.clientIp {
                                            Button("Copy IP", systemImage: "doc.on.doc") {
                                                NSPasteboard.general.clearContents()
                                                NSPasteboard.general.setString(ip, forType: .string)
                                            }
                                            .labelStyle(.iconOnly)
                                            .font(.system(size: 10))
                                            .buttonStyle(ChakaIconButtonStyle(size: 20))
                                            .help("Copy IP address")
                                        }
                                    }
                                }

                                Divider().overlay(ChakaTheme.hairline)

                                // TUN / All-app routing
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("All-app routing")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(ChakaTheme.porcelain)
                                        Text((store.state?.isTunPrivileged ?? false) ? "Active" : "Needs one-time admin approval")
                                            .font(.system(size: 11))
                                            .foregroundStyle(ChakaTheme.faint)
                                    }
                                    Spacer()
                                    if store.state?.isTunPrivileged ?? false {
                                        Button("Remove…", role: .destructive) {
                                            confirmRemoveTUN = true
                                        }
                                        .buttonStyle(.plain)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(ChakaTheme.danger)
                                        .disabled(store.isBusy)
                                    } else {
                                        Button("Enable") {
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
                                        Text("Account")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(ChakaTheme.porcelain)
                                        Text(store.state?.account.displayName ?? "Signed out")
                                            .font(.system(size: 11))
                                            .foregroundStyle(ChakaTheme.faint)
                                    }
                                    Spacer()
                                    Button("Sign Out…", role: .destructive) {
                                        confirmSignOut = true
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(ChakaTheme.danger)
                                    .disabled(store.isBusy)
                                }

                                if let v = store.versionInfo {
                                    Divider().overlay(ChakaTheme.hairline)
                                    infoRow("Service", "cdn.asumi.xyz")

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
                                            Text("Details")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(ChakaTheme.faint)
                                            Spacer()
                                        }
                                        .contentShape(Rectangle())
                                        .padding(.vertical, 2)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Details")
                                    .accessibilityValue(showDetails ? "Expanded" : "Collapsed")

                                    if showDetails {
                                        VStack(spacing: 4) {
                                            infoRow("Core", v.coreVersion)
                                            infoRow("Mode", v.kernelMode)
                                            infoRow("Protocol", "v\(v.protocolVersion)")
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
                    Button("Done") { dismiss() }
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
        .frame(width: isPopover ? 336 : 352, height: 392)
        .onExitCommand { dismiss() }
        .confirmationDialog(
            "Sign out of \(store.state?.account.displayName ?? "this account")?",
            isPresented: $confirmSignOut,
            titleVisibility: .visible
        ) {
            Button("Sign Out", role: .destructive) {
                Task {
                    await store.unbindAccount()
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You will need your personal access pass to sign back in.")
        }
        .confirmationDialog(
            "Remove all-app routing service?",
            isPresented: $confirmRemoveTUN,
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive) {
                Task { await store.uninstallTUNService() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Chaka will switch back to System Proxy mode.")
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
