import ChakaKit
import SwiftUI

struct BindAccountSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Bind Subscription")
                .font(.headline)
            Text("Accepts /sub/<token>, alias URL, asumi://bind link, or raw token.")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("https://cdn.asumi.xyz/sub/...", text: $input)
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Bind") {
                    Task {
                        if await store.bindAccount(input) {
                            dismiss()
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isBusy)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}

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
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Embedded Tailnet")
                .font(.headline)

            Form {
                TextField("Name", text: $name, prompt: Text("Home / Work"))
                TextField("Hostname", text: $hostname, prompt: Text("chaka-mac (optional)"))
                SecureField("Auth Key", text: $authKey, prompt: Text("Optional tskey-auth-..."))
                TextField("Control URL", text: $controlUrl, prompt: Text("Headscale URL (optional)"))
                TextField("Exit Node", text: $exitNode, prompt: Text("Optional IP or node"))
                Toggle("Accept subnet routes", isOn: $acceptRoutes)
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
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
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isBusy)
            }
        }
        .padding(18)
        .frame(width: 390, height: 340)
    }

    private func opt(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? nil : s
    }
}

struct SettingsSheet: View {
    @Bindable var store: AppStore
    var onRebind: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Settings")
                .font(.headline)

            Form {
                Section("Capture Mode") {
                    Picker("Traffic", selection: Binding(
                        get: { store.state?.tunnelMode ?? .systemProxy },
                        set: { mode in Task { await store.setTunnelMode(mode) } }
                    )) {
                        Text("System Proxy").tag(TunnelMode.systemProxy)
                        Text("TUN (Daemon)").tag(TunnelMode.tun)
                    }
                    .pickerStyle(.segmented)
                }

                Section("Diagnostics") {
                    HStack {
                        Button("Run /diag/ping") {
                            Task { await store.runDiag() }
                        }
                        .disabled(!store.isBound || store.isBusy)
                        Spacer()
                        if let d = store.lastDiag {
                            Text(d.ok ? "\(d.rttMs) ms · \(d.clientIp ?? "?")" : (d.errorMessage ?? "Failed"))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(d.ok ? (d.isExitIp ? .green : .orange) : .red)
                        }
                    }
                }

                Section("Account") {
                    HStack {
                        Button("Rebind Subscription") {
                            dismiss()
                            onRebind()
                        }
                        Spacer()
                        if store.isBound {
                            Button("Unbind", role: .destructive) {
                                Task { await store.unbindAccount() }
                            }
                        }
                    }
                }

                if let v = store.versionInfo {
                    Section("Core") {
                        LabeledContent("Engine", value: v.kernelMode)
                        LabeledContent("Protocol", value: "v\(v.protocolVersion)")
                        LabeledContent("Chaka Core", value: v.coreVersion)
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 390, height: 380)
    }
}
