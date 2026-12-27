import ChakaKit
import SwiftUI

struct MainView: View {
    @Bindable var store: AppStore
    @State private var showBindSheet = false
    @State private var showAddTailnet = false
    @State private var showSettings = false

    private let accentIndigo = Color(red: 0.28, green: 0.42, blue: 0.72)

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    statusCard
                    if let err = store.errorMessage, !err.isEmpty {
                        errorBanner(err)
                    }
                    tailnetSection
                    if store.isBound {
                        nodesSection
                    } else {
                        bindPromptCard
                    }
                }
                .padding(18)
            }

            Divider()
            footerBar
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(.bar)
        }
        .sheet(isPresented: $showBindSheet) {
            BindAccountSheet(store: store)
        }
        .sheet(isPresented: $showAddTailnet) {
            AddTailnetSheet(store: store)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(store: store, onRebind: { showBindSheet = true })
        }
    }

    // MARK: - Connection & Quota Card

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(store.isConnected ? accentIndigo.opacity(0.20) : Color.secondary.opacity(0.12))
                        .frame(width: 42, height: 42)
                    Image(nsImage: TrayIconLoader.image(for: store.trayState))
                        .renderingMode(.template)
                        .foregroundStyle(store.isConnected ? accentIndigo : .secondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Chaka")
                        .font(.headline)
                    Text(store.statusSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { store.isConnected },
                    set: { _ in Task { await store.toggleConnection() } }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(accentIndigo)
                .disabled(!store.isBound || store.isBusy || store.isBootstrapping)
            }

            if let account = store.state?.account, account.bound {
                let q = account.quota
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("\(q.usedLabel) / \(q.totalLabel)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(q.isOverQuota ? .red : .secondary)
                        Spacer()
                        Button {
                            Task { await store.refreshAccount() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Refresh subscription")
                        .disabled(store.isBusy)
                    }

                    if !q.isUnlimited {
                        ProgressView(value: q.fraction)
                            .progressViewStyle(.linear)
                            .tint(q.isOverQuota ? .red : accentIndigo)
                    }
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    // MARK: - Tailnet One-Tap Switcher

    private var tailnetSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("TAILNET")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    showAddTailnet = true
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Add embedded Tailnet")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    tailnetPill(title: "Off", subtitle: nil, active: store.state?.activeTailnetId == nil) {
                        Task { await store.switchTailnet(id: nil) }
                    }

                    ForEach(store.state?.tailnets ?? []) { ts in
                        tailnetPill(
                            title: ts.name,
                            subtitle: ts.driver == .system ? "SYS" : nil,
                            active: ts.active
                        ) {
                            Task { await store.switchTailnet(id: ts.id) }
                        }
                        .contextMenu {
                            if ts.driver == .embedded {
                                Button("Remove", role: .destructive) {
                                    Task { await store.removeTailnet(id: ts.id) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func tailnetPill(title: String, subtitle: String?, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Circle()
                    .fill(active ? Color.teal : Color.secondary.opacity(0.35))
                    .frame(width: 6, height: 6)
                Text(title)
                    .font(.subheadline.weight(active ? .medium : .regular))
                if let subtitle {
                    Text(subtitle)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.secondary.opacity(0.18)))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(active ? accentIndigo.opacity(0.20) : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                Capsule().strokeBorder(active ? accentIndigo.opacity(0.55) : Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(store.isBusy)
    }

    // MARK: - Grouped Node Selector

    private var nodesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("NODES")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    Task { await store.testDelays() }
                } label: {
                    if store.isTestingDelays {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("Test")
                            .font(.caption)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .disabled(!store.isConnected || store.isTestingDelays)
            }

            if let groups = store.state?.groups, !groups.isEmpty {
                VStack(spacing: 10) {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(group.label)
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 4)

                            VStack(spacing: 1) {
                                ForEach(group.nodes) { node in
                                    nodeRow(node)
                                }
                            }
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color(nsColor: .controlBackgroundColor))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
                            )
                        }
                    }
                }
            }
        }
    }

    private func nodeRow(_ node: NodeItem) -> some View {
        let selected = store.state?.selectedNode == node.name
        let delay = store.delays[node.name] ?? node.delayMs
        return Button {
            Task { await store.selectNode(node.name) }
        } label: {
            HStack {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.subheadline)
                    .foregroundStyle(selected ? accentIndigo : Color.secondary.opacity(0.4))
                Text(node.name)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                Spacer()
                if let delay, delay != 0 {
                    Text(delay > 0 ? "\(delay) ms" : "timeout")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(delay > 0 ? (delay < 200 ? .green : .orange) : .red)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Unbound Prompt

    private var bindPromptCard: some View {
        VStack(spacing: 10) {
            Text("Connect your subscription")
                .font(.subheadline.weight(.medium))
            Text("Paste your cdn.asumi.xyz link, alias URL, or token to load nodes and monthly quota.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Bind Subscription") {
                showBindSheet = true
            }
            .buttonStyle(.borderedProminent)
            .tint(accentIndigo)
        }
        .frame(maxWidth: .infinity)
        .padding(22)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer()
            Button {
                store.errorMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.12))
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            Picker("Mode", selection: Binding(
                get: { store.state?.mode ?? .rule },
                set: { mode in Task { await store.setMode(mode) } }
            )) {
                Text("Rule").tag(ProxyMode.rule)
                Text("Global").tag(ProxyMode.global)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 140)
            .disabled(!store.isBound || store.isBusy)

            Spacer()

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.subheadline)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Settings")
        }
    }
}
