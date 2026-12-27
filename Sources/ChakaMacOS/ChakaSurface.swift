import AppKit
import ChakaKit
import SwiftUI

/// Unified Chaka experience shared 1:1 between the Main Window and the
/// Menu Bar Popover (`.menuBarExtraStyle(.window)`).
struct ChakaSurface: View {
    let store: AppStore
    var isPopover: Bool = false
    var onOpenMainWindow: (() -> Void)? = nil
    var onQuit: (() -> Void)? = nil

    @State private var showAddTailnet = false
    @State private var showSettings = false
    @State private var tailnetToRemove: TailnetProfile? = nil

    var body: some View {
        ZStack {
            ChakaBackdrop()

            VStack(spacing: 0) {
                topBar
                    .padding(.leading, isPopover ? ChakaTheme.pageMargin : 78)
                    .padding(.trailing, ChakaTheme.pageMargin)
                    .frame(height: isPopover ? 34 : 30)
                    .padding(.top, isPopover ? 0 : 1)
                    .background(
                        Group {
                            if !isPopover {
                                WindowDragArea()
                            }
                        }
                    )

                contentBody
            }
            .ignoresSafeArea(.container, edges: isPopover ? [] : .top)
        }
        .preferredColorScheme(.dark)
        .onChange(of: store.settingsTrigger) { _, _ in
            if store.isBound {
                showSettings = true
            }
        }
        .sheet(isPresented: $showAddTailnet) {
            AddTailnetSheet(store: store, isPopover: isPopover)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(store: store, isPopover: isPopover)
        }
        .confirmationDialog(
            "Remove “\(tailnetToRemove?.name ?? "")”?",
            isPresented: Binding(
                get: { tailnetToRemove != nil },
                set: { if !$0 { tailnetToRemove = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive) {
                if let target = tailnetToRemove {
                    tailnetToRemove = nil
                    Task { await store.removeTailnet(id: target.id) }
                }
            }
            Button("Cancel", role: .cancel) {
                tailnetToRemove = nil
            }
        } message: {
            Text("This removes the saved tailnet configuration from Chaka.")
        }
    }

    // MARK: - Root State Routing

    @ViewBuilder
    private var contentBody: some View {
        switch store.bootstrapPhase {
        case .loading where store.state == nil:
            bootstrapLoadingView
        case .failed(let message) where store.state == nil:
            bootstrapErrorView(message)
        default:
            if store.isBound {
                dashboardView
            } else {
                SignInView(store: store)
            }
        }
    }

    private var bootstrapLoadingView: some View {
        VStack(spacing: 12) {
            Spacer()
            ChakanaEmblem(trayState: .off, size: 40)
            ProgressView()
                .controlSize(.small)
                .tint(ChakaTheme.muted)
            Text("Starting Chaka")
                .font(.system(size: 12))
                .foregroundStyle(ChakaTheme.muted)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func bootstrapErrorView(_ message: String) -> some View {
        VStack(spacing: 14) {
            Spacer()
            ChakanaEmblem(trayState: .off, size: 40)
            Text("Could not reach service")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ChakaTheme.porcelain)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(ChakaTheme.muted)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
                .padding(.horizontal, 28)
            Button("Retry") {
                Task { await store.start(force: true) }
            }
            .buttonStyle(ChakaPrimaryButtonStyle())
            .frame(width: 140)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Authenticated Dashboard

    private var dashboardView: some View {
        let gap: CGFloat = isPopover ? ChakaTheme.sectionGapCompact : ChakaTheme.sectionGap

        return VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: gap) {
                    HeroCoreView(
                        trayState: store.trayState,
                        title: store.statusTitle,
                        subtitle: store.statusSubtitle,
                        activeTailnetName: store.activeTailnetName,
                        modeLabel: store.activeModeLabel,
                        activeDelay: store.activeLineDelay,
                        isConnected: store.isConnected,
                        isBusy: store.isBusy || store.isBootstrapping
                    ) {
                        Task { await store.toggleConnection() }
                    }

                    if let err = store.visibleError {
                        errorStrip(err)
                    }

                    if let account = store.state?.account {
                        TrafficSparklineCard(account: account, isBusy: store.isBusy) {
                            Task { await store.refreshAccount() }
                        }
                    }

                    tailnetSection
                    nodeCards
                }
                .padding(.horizontal, ChakaTheme.pageMargin)
                .padding(.top, isPopover ? 4 : 6)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.automatic)

            footerBar
                .padding(.horizontal, ChakaTheme.pageMargin)
                .frame(height: isPopover ? 38 : 40)
                .background(ChakaTheme.canvas)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(ChakaTheme.hairline)
                        .frame(height: 1)
                }
        }
    }

    // MARK: - Integrated Top Bar

    private var topBar: some View {
        HStack(spacing: 6) {
            if let account = store.state?.account, account.bound {
                HStack(spacing: 6) {
                    Circle()
                        .fill(ChakaTheme.stateColor(for: store.trayState))
                        .frame(width: 6, height: 6)
                    Text(account.displayName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ChakaTheme.porcelain)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Account \(account.displayName)")
            } else {
                Text("Chaka")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ChakaTheme.porcelain)
            }

            Spacer(minLength: 8)

            if isPopover, let onOpenMainWindow {
                iconButton("Open window", systemImage: "arrow.up.left.and.arrow.down.right", help: "Open main window", action: onOpenMainWindow)
            }
            if store.isBound {
                iconButton("Settings", systemImage: "gearshape", help: "Settings (⌘,)") {
                    showSettings = true
                }
            }
            if isPopover, let onQuit {
                iconButton("Quit Chaka", systemImage: "power", help: "Quit Chaka", action: onQuit)
            }
        }
    }

    private func iconButton(_ label: String, systemImage: String, help: String, action: @escaping () -> Void) -> some View {
        Button(label, systemImage: systemImage, action: action)
            .labelStyle(.iconOnly)
            .font(.system(size: 12, weight: .medium))
            .buttonStyle(ChakaIconButtonStyle(size: 26))
            .help(help)
    }

    // MARK: - Smart Tailnet Row

    private var tailnetSection: some View {
        let profiles = store.state?.tailnets ?? []

        return Group {
            if profiles.isEmpty {
                // Single compact 30pt bar when no tailnets are configured
                HStack(spacing: 8) {
                    Text("Tailnet")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ChakaTheme.muted)

                    Text("None connected")
                        .font(.system(size: 12))
                        .foregroundStyle(ChakaTheme.faint)

                    Spacer()

                    Button {
                        showAddTailnet = true
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Add")
                                .font(.system(size: 12, weight: .medium))
                        }
                    }
                    .buttonStyle(ChakaTextButtonStyle())
                    .help("Add a tailnet profile")
                }
                .padding(.horizontal, 10)
                .frame(height: isPopover ? 28 : 30)
                .background(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusCard)
                        .fill(ChakaTheme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusCard)
                        .strokeBorder(ChakaTheme.hairline, lineWidth: 1)
                )
            } else {
                // Inline populated switcher row
                HStack(spacing: 8) {
                    Text("Tailnet")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ChakaTheme.muted)

                    ScrollView(.horizontal) {
                        HStack(spacing: 5) {
                            tailnetChip(
                                name: "Off",
                                isOff: true,
                                isSystem: false,
                                needsAuth: false,
                                active: store.state?.activeTailnetId == nil
                            ) {
                                Task { await store.switchTailnet(id: nil) }
                            }

                            ForEach(profiles) { ts in
                                tailnetChip(
                                    name: ts.name,
                                    isOff: false,
                                    isSystem: ts.driver == .system,
                                    needsAuth: (ts.authUrl?.isEmpty == false),
                                    active: ts.active
                                ) {
                                    Task { await store.switchTailnet(id: ts.id) }
                                }
                                .contextMenu {
                                    if let auth = ts.authUrl, let url = URL(string: auth) {
                                        Button("Authorize in Browser") {
                                            NSWorkspace.shared.open(url)
                                        }
                                    }
                                    if let ip = ts.ips?.first {
                                        Button("Copy IP (\(ip))") {
                                            NSPasteboard.general.clearContents()
                                            NSPasteboard.general.setString(ip, forType: .string)
                                        }
                                    }
                                    if ts.active {
                                        Button("Disconnect") {
                                            Task { await store.switchTailnet(id: nil) }
                                        }
                                    }
                                    if ts.driver == .embedded {
                                        Divider()
                                        Button("Remove…", role: .destructive) {
                                            tailnetToRemove = ts
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)

                    Button("Add tailnet", systemImage: "plus") {
                        showAddTailnet = true
                    }
                    .labelStyle(.iconOnly)
                    .font(.system(size: 11, weight: .semibold))
                    .buttonStyle(ChakaIconButtonStyle(size: 22))
                    .help("Add a tailnet profile")
                }
                .padding(.leading, 10)
                .padding(.trailing, 6)
                .frame(height: isPopover ? 32 : 34)
                .background(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusCard)
                        .fill(ChakaTheme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusCard)
                        .strokeBorder(ChakaTheme.hairline, lineWidth: 1)
                )
            }
        }
    }

    private func tailnetChip(
        name: String,
        isOff: Bool,
        isSystem: Bool,
        needsAuth: Bool,
        active: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let dotColor: Color = active
            ? (isOff ? ChakaTheme.muted : ChakaTheme.glacier)
            : Color.white.opacity(0.20)

        return Button(action: action) {
            HStack(spacing: 5) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 5, height: 5)
                Text(name)
                    .font(.system(size: 12, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? ChakaTheme.porcelain : ChakaTheme.muted)
                if isSystem {
                    Image(systemName: "laptopcomputer")
                        .font(.system(size: 10))
                        .foregroundStyle(active ? ChakaTheme.glacier : ChakaTheme.faint)
                        .help("System Tailscale")
                }
                if needsAuth {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(ChakaTheme.warning)
                        .help("Sign-in required — right-click to authorize")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(active ? (isOff ? ChakaTheme.surfaceHover : ChakaTheme.glacierSoft) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(
                        active ? (isOff ? ChakaTheme.hairlineStrong : ChakaTheme.glacier.opacity(0.45)) : ChakaTheme.hairline,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(store.isBusy)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    // MARK: - Compact Single-Line Region Cards

    private var nodeCards: some View {
        let groups = store.state?.groups ?? []

        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Lines")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(ChakaTheme.muted)

                Spacer()

                Button {
                    Task { await store.testDelays() }
                } label: {
                    if store.isTestingDelays {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(ChakaTheme.muted)
                            .padding(.horizontal, 6)
                    } else {
                        Text("Ping")
                            .font(.system(size: 12, weight: .medium))
                    }
                }
                .buttonStyle(ChakaTextButtonStyle())
                .disabled(!store.isConnected || store.isTestingDelays || groups.isEmpty)
                .help("Measure latency to all lines")
            }
            .frame(height: 20)

            if groups.isEmpty {
                ChakaCard(padding: 18) {
                    VStack(spacing: 6) {
                        Image(systemName: "network.slash")
                            .font(.system(size: 18))
                            .foregroundStyle(ChakaTheme.faint)
                        Text("No lines available")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(ChakaTheme.porcelain)
                        Text("Refresh your account to sync available lines.")
                            .font(.system(size: 11))
                            .foregroundStyle(ChakaTheme.faint)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                VStack(spacing: 8) {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(group.label)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(ChakaTheme.faint)
                                .padding(.horizontal, 2)

                            VStack(spacing: 0) {
                                ForEach(group.nodes) { node in
                                    nodeRow(node, groupLabel: group.label)
                                    if node.id != group.nodes.last?.id {
                                        Rectangle()
                                            .fill(ChakaTheme.hairline)
                                            .frame(height: 1)
                                            .padding(.leading, 36)
                                    }
                                }
                            }
                            .background(
                                RoundedRectangle(cornerRadius: ChakaTheme.radiusCard)
                                    .fill(ChakaTheme.surface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: ChakaTheme.radiusCard)
                                    .strokeBorder(ChakaTheme.hairline, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusCard))
                        }
                    }
                }
            }
        }
    }

    private func nodeRow(_ node: NodeItem, groupLabel: String) -> some View {
        let selected = store.state?.selectedNode == node.name
        let delay = store.delays[node.name] ?? node.delayMs
        let subtitle = node.cleanSubtitle
        let redundantTag = node.compactTag.map { tag in
            groupLabel.localizedCaseInsensitiveContains(tag)
        } ?? false

        return Button {
            Task { await store.selectNode(node.name) }
        } label: {
            HStack(spacing: 8) {
                if !node.flag.isEmpty {
                    Text(node.flag)
                        .font(.system(size: 14))
                        .frame(width: 18)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "globe")
                        .font(.system(size: 12))
                        .foregroundStyle(ChakaTheme.faint)
                        .frame(width: 18)
                        .accessibilityHidden(true)
                }

                HStack(spacing: 6) {
                    Text(node.displayTitle)
                        .font(.system(size: 13, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? ChakaTheme.porcelain : ChakaTheme.porcelain.opacity(0.88))
                        .lineLimit(1)

                    if let tag = node.compactTag, !redundantTag {
                        Text(tag)
                            .font(.system(size: 11))
                            .foregroundStyle(ChakaTheme.faint)
                            .lineLimit(1)
                    } else if node.compactTag == nil && !subtitle.isEmpty && subtitle.count <= 14 {
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(ChakaTheme.faint)
                            .lineLimit(1)
                    }

                    if node.isEncrypted {
                        Image(systemName: "lock.shield")
                            .font(.system(size: 11))
                            .foregroundStyle(ChakaTheme.faint)
                            .help("Enhanced encryption")
                            .accessibilityLabel("Encrypted")
                    }
                }

                Spacer(minLength: 4)

                // Fixed trailing numeric & check slots so latency digits never shift on selection
                Text((delay ?? 0) != 0 ? ((delay ?? 0) > 0 ? "\(delay!) ms" : "Timeout") : "")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle((delay ?? 0) != 0 ? ChakaTheme.latencyColor(for: delay!) : .clear)
                    .frame(minWidth: 46, alignment: .trailing)

                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(selected ? ChakaTheme.cobalt : .clear)
                    .frame(width: 12, alignment: .center)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .frame(height: 31)
            .overlay(alignment: .leading) {
                if selected {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(ChakaTheme.cobalt)
                        .frame(width: 2.5, height: 18)
                        .padding(.leading, 1)
                }
            }
        }
        .buttonStyle(ChakaRowButtonStyle(isSelected: selected))
        .disabled(store.isBusy)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .contextMenu {
            Button("Copy Line Name") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(node.name, forType: .string)
            }
        }
    }

    // MARK: - Error Strip & Footer

    private func errorStrip(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(ChakaTheme.warning)
            Text(message)
                .font(.system(size: 11.5))
                .foregroundStyle(ChakaTheme.porcelain.opacity(0.92))
                .lineLimit(2)
                .textSelection(.enabled)
            Spacer(minLength: 4)
            Button("Retry") {
                Task { await store.refreshAccount() }
            }
            .buttonStyle(ChakaTextButtonStyle())
            .font(.system(size: 11, weight: .medium))

            Button("Dismiss error", systemImage: "xmark") {
                store.errorMessage = nil
            }
            .labelStyle(.iconOnly)
            .font(.system(size: 10, weight: .semibold))
            .buttonStyle(ChakaIconButtonStyle(size: 22))
            .help("Dismiss error")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                .fill(ChakaTheme.warning.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                .strokeBorder(ChakaTheme.warning.opacity(0.28), lineWidth: 1)
        )
    }

    private var footerBar: some View {
        let isTUN = store.state?.tunnelMode == .tun
        let isPriv = store.state?.isTunPrivileged ?? false
        let tunDotColor = store.trayState == .proxyTailnet ? ChakaTheme.glacier : ChakaTheme.cobalt
        let tunHelp = isTUN
            ? "Switch to System Proxy mode"
            : (isPriv ? "Switch to all-app TUN mode" : "Enable TUN mode (one-time admin approval)")

        return HStack(spacing: 8) {
            // Calm segmented mode track
            HStack(spacing: 2) {
                modeChip("Smart", mode: .rule, help: "Route by smart rules (⌘1)")
                modeChip("Global", mode: .global, help: "Route all traffic (⌘2)")
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .fill(ChakaTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .strokeBorder(ChakaTheme.hairline, lineWidth: 1)
            )

            Spacer()

            Button {
                let next: TunnelMode = isTUN ? .systemProxy : .tun
                Task { await store.setTunnelMode(next) }
            } label: {
                HStack(spacing: 5) {
                    if isTUN {
                        Circle()
                            .fill(tunDotColor)
                            .frame(width: 6, height: 6)
                    } else if !isPriv {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10))
                    }
                    Text(isTUN ? "TUN" : "System")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(isTUN ? ChakaTheme.porcelain : ChakaTheme.muted)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                        .fill(isTUN ? ChakaTheme.surfaceHover : ChakaTheme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                        .strokeBorder(isTUN ? tunDotColor.opacity(0.45) : ChakaTheme.hairline, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .help(tunHelp)
            .disabled(store.isBusy)
            .accessibilityLabel(isTUN ? "TUN mode active" : "System Proxy mode active")
            .accessibilityHint(tunHelp)
        }
    }

    private func modeChip(_ label: String, mode: ProxyMode, help: String) -> some View {
        let active = (store.state?.mode ?? .rule) == mode
        return Button {
            Task { await store.setMode(mode) }
        } label: {
            Text(label)
                .font(.system(size: 12, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? ChakaTheme.porcelain : ChakaTheme.muted)
                .padding(.horizontal, 10)
                .frame(height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(active ? ChakaTheme.surfaceHover : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(active ? ChakaTheme.hairlineStrong : Color.clear, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(store.isBusy)
        .help(help)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
