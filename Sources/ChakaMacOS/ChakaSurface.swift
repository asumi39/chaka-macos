import ChakaKit
import SwiftUI

/// Unified Chaka experience shared 1:1 between the Main Window and the
/// Menu Bar Popover (`.menuBarExtraStyle(.window)`).
struct ChakaSurface: View {
    @Bindable var store: AppStore
    var isPopover: Bool = false
    var onOpenMainWindow: (() -> Void)? = nil
    var onQuit: (() -> Void)? = nil

    @State private var showAddTailnet = false
    @State private var showSettings = false

    var body: some View {
        ZStack {
            ChakaBackdrop(trayState: store.trayState)

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 16)
                    .padding(.top, isPopover ? 12 : 14)
                    .padding(.bottom, 6)

                if store.isBound {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 14) {
                            HeroCoreView(
                                trayState: store.trayState,
                                title: store.statusTitle,
                                subtitle: store.statusSubtitle,
                                isBusy: store.isBusy || store.isBootstrapping
                            ) {
                                Task { await store.toggleConnection() }
                            }

                            if let err = store.errorMessage, !err.isEmpty {
                                errorStrip(err)
                            }

                            if let account = store.state?.account {
                                TrafficSparklineCard(account: account, isBusy: store.isBusy) {
                                    Task { await store.refreshAccount() }
                                }
                            }

                            tailnetStrip
                            nodeCards
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                        .padding(.bottom, 16)
                    }

                    footerBar
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.18))
                        .overlay(alignment: .top) {
                            Rectangle()
                                .fill(ChakaTheme.hairline)
                                .frame(height: 1)
                        }
                } else {
                    SignInView(store: store)
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showAddTailnet) {
            AddTailnetSheet(store: store)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(store: store)
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 8) {
            if let account = store.state?.account, account.bound {
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 6, height: 6)
                    Text(account.displayName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ChakaTheme.porcelain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.06)))
                .overlay(Capsule().strokeBorder(ChakaTheme.hairline, lineWidth: 1))
            } else {
                Text("Chaka")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(ChakaTheme.muted)
            }

            Spacer()

            if isPopover, let onOpenMainWindow {
                iconButton("arrow.up.left.and.arrow.down.right", help: "Open Window", action: onOpenMainWindow)
            }
            if store.isBound {
                iconButton("gearshape", help: "Settings") { showSettings = true }
            }
            if isPopover, let onQuit {
                iconButton("power", help: "Quit Chaka", action: onQuit)
            }
        }
    }

    private var statusDotColor: Color {
        switch store.trayState {
        case .off: return ChakaTheme.faint
        case .proxy: return ChakaTheme.positive
        case .proxyTailnet: return ChakaTheme.glacier
        }
    }

    private func iconButton(_ systemName: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(ChakaTheme.muted)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.white.opacity(0.05)))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - Tailnet Bridge Strip

    private var tailnetStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("TAILNET")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(ChakaTheme.faint)
                Spacer()
                Button {
                    showAddTailnet = true
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "plus")
                        Text("Add")
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(ChakaTheme.muted)
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    tailnetPill(name: "Off", isSystem: false, active: store.state?.activeTailnetId == nil) {
                        Task { await store.switchTailnet(id: nil) }
                    }
                    ForEach(store.state?.tailnets ?? []) { ts in
                        tailnetPill(name: ts.name, isSystem: ts.driver == .system, active: ts.active) {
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

    private func tailnetPill(name: String, isSystem: Bool, active: Bool, action: @escaping () -> Void) -> some View {
        let isOffPill = (name == "Off")
        let dotColor: Color = active ? (isOffPill ? ChakaTheme.muted : ChakaTheme.glacier) : Color.white.opacity(0.18)
        return Button(action: action) {
            HStack(spacing: 6) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6, height: 6)
                Text(name)
                    .font(.system(size: 12, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? ChakaTheme.porcelain : ChakaTheme.muted)
                if isSystem {
                    Text("SYS")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(ChakaTheme.glacier)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(ChakaTheme.glacier.opacity(0.15)))
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(active ? (isOffPill ? Color.white.opacity(0.09) : ChakaTheme.glacier.opacity(0.16)) : ChakaTheme.surface)
            )
            .overlay(
                Capsule().strokeBorder(
                    active ? (isOffPill ? ChakaTheme.hairlineStrong : ChakaTheme.glacier.opacity(0.50)) : ChakaTheme.hairline,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(.plain)
        .disabled(store.isBusy)
    }

    // MARK: - Structured Region Node Cards

    private var nodeCards: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("LINES")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(ChakaTheme.faint)
                Spacer()
                Button {
                    Task { await store.testDelays() }
                } label: {
                    if store.isTestingDelays {
                        ProgressView().controlSize(.mini).tint(ChakaTheme.muted)
                    } else {
                        Text("Ping")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(ChakaTheme.muted)
                    }
                }
                .buttonStyle(.plain)
                .disabled(!store.isConnected || store.isTestingDelays)
            }

            ForEach(store.state?.groups ?? []) { group in
                VStack(alignment: .leading, spacing: 5) {
                    Text(group.label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(ChakaTheme.muted)
                        .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        ForEach(Array(group.nodes.enumerated()), id: \.element.id) { idx, node in
                            nodeRow(node)
                            if idx < group.nodes.count - 1 {
                                Rectangle()
                                    .fill(ChakaTheme.hairline.opacity(0.6))
                                    .frame(height: 1)
                                    .padding(.leading, 40)
                            }
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(ChakaTheme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(ChakaTheme.hairline, lineWidth: 1)
                    )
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
            HStack(spacing: 10) {
                Text(node.flag.isEmpty ? "🌐" : node.flag)
                    .font(.system(size: 14))
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(node.displayTitle)
                            .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? ChakaTheme.porcelain : ChakaTheme.porcelain.opacity(0.86))
                        if node.isEncrypted {
                            Text("PQC")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(ChakaTheme.glacier)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(ChakaTheme.glacier.opacity(0.14)))
                        }
                    }
                    if !node.displaySubtitle.isEmpty {
                        Text(node.displaySubtitle)
                            .font(.system(size: 10))
                            .foregroundStyle(ChakaTheme.faint)
                            .lineLimit(1)
                    }
                }

                Spacer()

                if let delay, delay != 0 {
                    Text(delay > 0 ? "\(delay) ms" : "timeout")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(delay > 0 ? (delay < 200 ? ChakaTheme.positive : ChakaTheme.warning) : ChakaTheme.danger)
                }

                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(ChakaTheme.cobalt)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(selected ? ChakaTheme.cobaltSoft.opacity(0.55) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Error Strip & Footer

    private func errorStrip(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(ChakaTheme.warning)
            Text(message)
                .font(.system(size: 11.5))
                .foregroundStyle(ChakaTheme.porcelain.opacity(0.9))
                .lineLimit(2)
            Spacer()
            Button {
                store.errorMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10))
                    .foregroundStyle(ChakaTheme.muted)
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(ChakaTheme.warning.opacity(0.14))
        )
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            // Custom segmented Smart | Global pill
            HStack(spacing: 2) {
                modeChip("Smart", mode: .rule)
                modeChip("Global", mode: .global)
            }
            .padding(2)
            .background(Capsule().fill(Color.white.opacity(0.06)))

            Spacer()

            Button {
                let next: TunnelMode = (store.state?.tunnelMode == .tun) ? .systemProxy : .tun
                Task { await store.setTunnelMode(next) }
            } label: {
                let isTUN = store.state?.tunnelMode == .tun
                let isPriv = store.state?.isTunPrivileged ?? false
                HStack(spacing: 4) {
                    if !isTUN && !isPriv {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 8.5))
                    } else if isTUN {
                        Circle()
                            .fill(ChakaTheme.glacier)
                            .frame(width: 5, height: 5)
                    }
                    Text(isTUN ? "TUN" : "System")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(isTUN ? ChakaTheme.glacier : ChakaTheme.muted)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(isTUN ? ChakaTheme.glacier.opacity(0.14) : Color.white.opacity(0.06)))
                .overlay(Capsule().strokeBorder(isTUN ? ChakaTheme.glacier.opacity(0.4) : Color.clear, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help((store.state?.isTunPrivileged ?? false) ? "Toggle System Proxy / TUN" : "Enable TUN (prompts for admin password once)")
            .disabled(store.isBusy)
        }
    }

    private func modeChip(_ label: String, mode: ProxyMode) -> some View {
        let active = (store.state?.mode ?? .rule) == mode
        return Button {
            Task { await store.setMode(mode) }
        } label: {
            Text(label)
                .font(.system(size: 11, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? ChakaTheme.porcelain : ChakaTheme.muted)
                .padding(.horizontal, 11)
                .padding(.vertical, 4)
                .background(Capsule().fill(active ? ChakaTheme.cobalt.opacity(0.85) : Color.clear))
        }
        .buttonStyle(.plain)
        .disabled(store.isBusy)
    }
}
