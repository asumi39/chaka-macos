import ChakaKit
import SwiftUI

struct AddTailnetSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var hostname = ""
    @State private var authKey = ""
    @State private var controlUrl = ""
    @State private var acceptRoutes = true
    @State private var exitNode = ""

    var body: some View {
        ZStack {
            ChakaBackdrop(trayState: .proxyTailnet)
            VStack(alignment: .leading, spacing: 14) {
                Text("Add Tailnet")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(ChakaTheme.porcelain)

                ChakaCard(padding: 12, cornerRadius: 14) {
                    VStack(spacing: 10) {
                        fieldRow("Name", placeholder: "Home / Work", text: $name)
                        fieldRow("Hostname", placeholder: "chaka-mac (optional)", text: $hostname)
                        secureRow("Auth Key", placeholder: "tskey-auth-... (optional)", text: $authKey)
                        fieldRow("Headscale", placeholder: "Custom URL (optional)", text: $controlUrl)
                        fieldRow("Exit Node", placeholder: "IP or node (optional)", text: $exitNode)
                        Toggle("Accept subnet routes", isOn: $acceptRoutes)
                            .font(.system(size: 12.5))
                            .foregroundStyle(ChakaTheme.porcelain)
                            .toggleStyle(.switch)
                            .tint(ChakaTheme.glacier)
                    }
                }

                HStack {
                    Spacer()
                    Button("Cancel") { dismiss() }
                        .buttonStyle(.plain)
                        .foregroundStyle(ChakaTheme.muted)
                        .padding(.horizontal, 12)
                    Button("Add") {
                        let params = AddEmbeddedTailnetParams(
                            name: name,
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
                    .buttonStyle(.borderedProminent)
                    .tint(ChakaTheme.cobalt)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isBusy)
                }
            }
            .padding(20)
        }
        .preferredColorScheme(.dark)
        .frame(width: 370)
    }

    private func fieldRow(_ label: String, placeholder: String, text: Binding<String>) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(ChakaTheme.muted)
                .frame(width: 72, alignment: .leading)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(ChakaTheme.porcelain)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
        }
    }

    private func secureRow(_ label: String, placeholder: String, text: Binding<String>) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(ChakaTheme.muted)
                .frame(width: 72, alignment: .leading)
            SecureField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(ChakaTheme.porcelain)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
        }
    }

    private func opt(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? nil : s
    }
}

struct SettingsSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            ChakaBackdrop(trayState: store.trayState)
            VStack(alignment: .leading, spacing: 14) {
                Text("Settings")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(ChakaTheme.porcelain)

                ChakaCard(padding: 13, cornerRadius: 14) {
                    VStack(spacing: 12) {
                        HStack {
                            Text("Diagnostics")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(ChakaTheme.porcelain)
                            Spacer()
                            Button("Check Connection") {
                                Task { await store.runDiag() }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(!store.isBound || store.isBusy)
                        }

                        if let d = store.lastDiag {
                            HStack {
                                Circle()
                                    .fill(d.ok ? (d.isExitIp ? ChakaTheme.positive : ChakaTheme.warning) : ChakaTheme.danger)
                                    .frame(width: 6, height: 6)
                                Text(d.ok ? "\(d.rttMs) ms · \(d.clientIp ?? "?")" : (d.errorMessage ?? "Failed"))
                                    .font(.system(size: 11.5).monospacedDigit())
                                    .foregroundStyle(ChakaTheme.muted)
                                Spacer()
                            }
                        }

                        Divider().overlay(ChakaTheme.hairline)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("TUN Service")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(ChakaTheme.porcelain)
                                Text((store.state?.isTunPrivileged ?? false) ? "Installed (Privileged)" : "Required for system-wide TUN")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(ChakaTheme.faint)
                            }
                            Spacer()
                            if store.state?.isTunPrivileged ?? false {
                                Button("Remove", role: .destructive) {
                                    Task { await store.uninstallTUNService() }
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(ChakaTheme.danger)
                                .disabled(store.isBusy)
                            } else {
                                Button("Install") {
                                    Task { await store.installTUNService() }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(store.isBusy)
                            }
                        }

                        Divider().overlay(ChakaTheme.hairline)

                        HStack {
                            Text("Account")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(ChakaTheme.porcelain)
                            Spacer()
                            Button("Sign Out", role: .destructive) {
                                Task {
                                    await store.unbindAccount()
                                    dismiss()
                                }
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(ChakaTheme.danger)
                        }

                        if let v = store.versionInfo {
                            Divider().overlay(ChakaTheme.hairline)
                            infoRow("Service", "cdn.asumi.xyz")
                            infoRow("Engine", v.kernelMode)
                            infoRow("Protocol", "v\(v.protocolVersion)")
                        }
                    }
                }

                HStack {
                    Spacer()
                    Button("Done") { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .tint(ChakaTheme.cobalt)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
        }
        .preferredColorScheme(.dark)
        .frame(width: 350)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(ChakaTheme.faint)
            Spacer()
            Text(value)
                .font(.system(size: 11.5).monospacedDigit())
                .foregroundStyle(ChakaTheme.muted)
        }
    }
}
