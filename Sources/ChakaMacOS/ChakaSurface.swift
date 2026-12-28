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
    @State private var langHovered = false
    @State private var bootPulse = false
    @Namespace private var modeNamespace
    @Namespace private var lineNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var l10n: L10n { store.l10n }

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
            l10n.format(.removeTailnetConfirmTitle, tailnetToRemove?.name ?? ""),
            isPresented: Binding(
                get: { tailnetToRemove != nil },
                set: { if !$0 { tailnetToRemove = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(l10n.text(.remove), role: .destructive) {
                if let target = tailnetToRemove {
                    tailnetToRemove = nil
                    Task { await store.removeTailnet(id: target.id) }
                }
            }
            Button(l10n.text(.cancel), role: .cancel) {
                tailnetToRemove = nil
            }
        } message: {
            Text(l10n.text(.removeTailnetConfirmBody))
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
                .opacity(reduceMotion ? 0.85 : (bootPulse ? 1.0 : 0.45))
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                        bootPulse = true
                    }
                }
            Text(l10n.text(.startingChaka))
                .font(ChakaFont.meta)
                .foregroundStyle(ChakaTheme.muted)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func bootstrapErrorView(_ message: String) -> some View {
        VStack(spacing: 14) {
            Spacer()
            ChakanaEmblem(trayState: .off, size: 40)
            Text(l10n.text(.couldNotReachService))
                .font(ChakaFont.headline)
                .foregroundStyle(ChakaTheme.porcelain)
            Text(message)
                .font(ChakaFont.meta)
                .foregroundStyle(ChakaTheme.muted)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
                .padding(.horizontal, 28)
            Button(l10n.text(.retry)) {
                Task { await store.start(force: true) }
            }
            .buttonStyle(ChakaPrimaryButtonStyle(compact: false))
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
                        l10n: l10n,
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

                    if let update = store.visibleUpdateBanner {
                        updateBanner(update)
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                    }

                    if let err = store.visibleError {
                        errorStrip(err)
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                    }

                    if let account = store.state?.account {
                        TrafficSparklineCard(l10n: l10n, account: account, isBusy: store.isBusy) {
                            Task { await store.refreshAccount() }
                        }
                    }

                    tailnetSection
                    nodeCards
                }
                .padding(.horizontal, ChakaTheme.pageMargin)
                .padding(.top, isPopover ? 4 : 6)
                .padding(.bottom, 8)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: store.visibleError != nil)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: store.visibleUpdateBanner != nil)
            }
            .scrollIndicators(.automatic)

            footerBar
                .padding(.horizontal, ChakaTheme.pageMargin)
                .frame(height: isPopover ? 38 : 40)
                .background(ChakaTheme.canvas)
                .overlay(alignment: .top) {
                    ChakaDivider()
                }
        }
    }

    private func updateBanner(_ info: UpdateInfo) -> some View {
        let required = info.status == .updateRequired
        let accent = required ? ChakaTheme.danger : ChakaTheme.cobalt
        let title = required
            ? l10n.format(.updateRequiredTitle, info.displayMinVersion.isEmpty ? info.displayLatestVersion : info.displayMinVersion)
            : l10n.format(.updateAvailableTitle, info.displayLatestVersion)

        return HStack(spacing: 8) {
            Image(systemName: required ? "exclamationmark.triangle.fill" : "arrow.down.circle.fill")
                .font(ChakaFont.captionStrong)
                .foregroundStyle(accent)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(ChakaFont.captionStrong)
                    .foregroundStyle(ChakaTheme.porcelain)
                    .lineLimit(1)
                if required {
                    Text(l10n.text(.updateRequiredBody))
                        .font(ChakaFont.caption)
                        .foregroundStyle(ChakaTheme.muted)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 4)

            if let url = info.actionURL {
                Button(l10n.text(.downloadUpdate)) {
                    NSWorkspace.shared.open(url)
                }
                .buttonStyle(ChakaPrimaryButtonStyle(compact: true))
                .font(ChakaFont.captionStrong)
            }

            if !required {
                Button(l10n.text(.dismiss), systemImage: "xmark") {
                    store.dismissOptionalUpdate()
                }
                .labelStyle(.iconOnly)
                .font(ChakaFont.captionStrong)
                .buttonStyle(ChakaIconButtonStyle(size: 20))
                .help(l10n.text(.dismiss))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: ChakaTheme.radiusCard)
                .fill(ChakaTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ChakaTheme.radiusCard)
                .strokeBorder(accent.opacity(0.45), lineWidth: 1)
        )
    }

    // MARK: - Integrated Top Bar

    private var topBar: some View {
        HStack(spacing: 6) {
            if let account = store.state?.account, account.bound {
                HStack(spacing: 5) {
                    Image(systemName: "person.crop.circle")
                        .font(ChakaFont.captionStrong)
                        .foregroundStyle(ChakaTheme.faint)
                    Text(account.displayName)
                        .font(ChakaFont.metaBold)
                        .foregroundStyle(ChakaTheme.porcelain)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(l10n.format(.accountA11y, account.displayName))
            } else {
                Text("Chaka")
                    .font(ChakaFont.bodyStrong)
                    .foregroundStyle(ChakaTheme.porcelain)
            }

            Spacer(minLength: 8)

            if isPopover, let onOpenMainWindow {
                iconButton(
                    l10n.text(.openWindow),
                    systemImage: "arrow.up.left.and.arrow.down.right",
                    help: l10n.text(.openMainWindow),
                    action: onOpenMainWindow
                )
            }
            if store.isBound {
                iconButton(l10n.text(.settings), systemImage: "gearshape", help: l10n.text(.settingsHelp)) {
                    showSettings = true
                }
            } else {
                languageMenuButton
            }
            if isPopover, let onQuit {
                iconButton(l10n.text(.quitChaka), systemImage: "power", help: l10n.text(.quitChaka), action: onQuit)
            }
        }
    }

    private var languageMenuButton: some View {
        Menu {
            ForEach(AppLanguage.allCases) { lang in
                Button {
                    store.language = lang
                } label: {
                    HStack {
                        Text(lang.nativeLabel(in: store.locale))
                        if store.language == lang {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "globe")
                .font(ChakaFont.metaStrong)
                .foregroundStyle(langHovered ? ChakaTheme.porcelain : ChakaTheme.muted)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                        .fill(langHovered ? ChakaTheme.surfaceHover : Color.clear)
                )
                .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusControl))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { langHovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: langHovered)
        .help(l10n.text(.menuLanguage))
        .accessibilityLabel(l10n.text(.menuLanguage))
    }

    private func iconButton(_ label: String, systemImage: String, help: String, action: @escaping () -> Void) -> some View {
        Button(label, systemImage: systemImage, action: action)
            .labelStyle(.iconOnly)
            .font(ChakaFont.metaStrong)
            .buttonStyle(ChakaIconButtonStyle(size: 26))
            .help(help)
    }

    // MARK: - De-Caged Tailnet Strip

    private var tailnetSection: some View {
        let profiles = store.state?.tailnets ?? []

        return Group {
            if profiles.isEmpty {
                HStack(spacing: 8) {
                    Text(l10n.text(.tailnet))
                        .font(ChakaFont.metaStrong)
                        .foregroundStyle(ChakaTheme.muted)

                    Text(l10n.text(.tailnetNoneConnected))
                        .font(ChakaFont.meta)
                        .foregroundStyle(ChakaTheme.faint)

                    Spacer()

                    Button {
                        showAddTailnet = true
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "plus")
                                .font(ChakaFont.captionBold)
                            Text(l10n.text(.add))
                                .font(ChakaFont.metaStrong)
                        }
                    }
                    .buttonStyle(ChakaTextButtonStyle())
                    .help(l10n.text(.addTailnetProfileHelp))
                }
                .padding(.horizontal, 10)
                .frame(height: isPopover ? 28 : 30)
                .background(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusCard)
                        .fill(ChakaTheme.surface.opacity(0.60))
                )
            } else {
                HStack(spacing: 8) {
                    Text(l10n.text(.tailnet))
                        .font(ChakaFont.metaStrong)
                        .foregroundStyle(ChakaTheme.muted)

                    ScrollView(.horizontal) {
                        HStack(spacing: 5) {
                            tailnetChip(
                                name: l10n.text(.off),
                                isOff: true,
                                isSystem: false,
                                isPending: false,
                                needsAuth: false,
                                active: store.state?.activeTailnetId == nil
                            ) {
                                Task { await store.switchTailnet(id: nil) }
                            }

                            ForEach(profiles) { ts in
                                let isPending = (ts.status == "starting" || ts.status == "needs_auth")
                                tailnetChip(
                                    name: ts.name,
                                    isOff: false,
                                    isSystem: ts.driver == .system,
                                    isPending: isPending,
                                    needsAuth: (ts.authUrl?.isEmpty == false),
                                    active: ts.active
                                ) {
                                    if ts.status == "needs_auth", let auth = ts.authUrl, let url = URL(string: auth) {
                                        NSWorkspace.shared.open(url)
                                    } else if ts.status == "starting" {
                                        return
                                    } else {
                                        Task { await store.switchTailnet(id: ts.id) }
                                    }
                                }
                                .contextMenu {
                                    if let auth = ts.authUrl, let url = URL(string: auth) {
                                        Button(l10n.text(.authorizeInBrowser)) {
                                            NSWorkspace.shared.open(url)
                                        }
                                    }
                                    if isPending {
                                        Button(l10n.text(.cancelSignIn), role: .destructive) {
                                            Task { await store.cancelTailnetLogin(id: ts.id) }
                                        }
                                    }
                                    if let ip = ts.ips?.first {
                                        Button(l10n.format(.copyIPFormat, ip)) {
                                            NSPasteboard.general.clearContents()
                                            NSPasteboard.general.setString(ip, forType: .string)
                                        }
                                    }
                                    if ts.active {
                                        Button(l10n.text(.disconnect)) {
                                            Task { await store.switchTailnet(id: nil) }
                                        }
                                    }
                                    if ts.driver == .embedded && !isPending {
                                        Divider()
                                        Button(l10n.text(.removeEllipsis), role: .destructive) {
                                            tailnetToRemove = ts
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)

                    Button(l10n.text(.addTailnetTitle), systemImage: "plus") {
                        showAddTailnet = true
                    }
                    .labelStyle(.iconOnly)
                    .font(ChakaFont.captionBold)
                    .buttonStyle(ChakaIconButtonStyle(size: 22))
                    .help(l10n.text(.addTailnetProfileHelp))
                }
                .padding(.leading, 10)
                .padding(.trailing, 6)
                .frame(height: isPopover ? 32 : 34)
                .background(
                    RoundedRectangle(cornerRadius: ChakaTheme.radiusCard)
                        .fill(ChakaTheme.surface.opacity(0.60))
                )
            }
        }
    }

    private func tailnetChip(
        name: String,
        isOff: Bool,
        isSystem: Bool,
        isPending: Bool,
        needsAuth: Bool,
        active: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if isPending {
                    Image(systemName: needsAuth ? "exclamationmark.circle.fill" : "clock")
                        .font(ChakaFont.caption)
                        .foregroundStyle(ChakaTheme.warning)
                        .help(l10n.text(.tailnetNeedsAuthHelp))
                } else if active && !isOff {
                    Circle()
                        .fill(ChakaTheme.glacier)
                        .frame(width: 5, height: 5)
                }

                Text(name)
                    .font(active ? ChakaFont.metaBold : ChakaFont.meta)
                    .foregroundStyle(active ? ChakaTheme.porcelain : ChakaTheme.muted)

                if isSystem {
                    Image(systemName: "laptopcomputer")
                        .font(ChakaFont.caption)
                        .foregroundStyle(active ? ChakaTheme.glacier : ChakaTheme.faint)
                        .help(l10n.text(.systemTailscale))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusInner)
                    .fill(active ? (isOff ? ChakaTheme.surfaceHover : ChakaTheme.glacierSoft) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusInner)
                    .strokeBorder(
                        active ? (isOff ? ChakaTheme.hairlineStrong : ChakaTheme.glacier.opacity(0.42)) : Color.clear,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(ChakaTextButtonStyle())
        .disabled(store.isBusy)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    // MARK: - Compact Single-Line Region Cards

    private var nodeCards: some View {
        let groups = store.state?.groups ?? []

        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(l10n.text(.lines))
                    .font(ChakaFont.metaStrong)
                    .foregroundStyle(ChakaTheme.muted)

                Spacer()

                Button {
                    Task { await store.testDelays() }
                } label: {
                    HStack(spacing: 4) {
                        if store.isTestingDelays {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(ChakaTheme.muted)
                        }
                        Text(l10n.text(.ping))
                            .font(ChakaFont.metaStrong)
                    }
                }
                .buttonStyle(ChakaTextButtonStyle())
                .disabled(!store.isConnected || store.isTestingDelays || groups.isEmpty)
                .help(l10n.text(.pingHelp))
            }
            .frame(height: 20)

            if groups.isEmpty {
                ChakaCard(padding: 18) {
                    VStack(spacing: 6) {
                        Image(systemName: "network.slash")
                            .font(.system(size: 18))
                            .foregroundStyle(ChakaTheme.faint)
                        Text(l10n.text(.noLinesAvailable))
                            .font(ChakaFont.body)
                            .foregroundStyle(ChakaTheme.porcelain)
                        Text(l10n.text(.refreshToSyncLines))
                            .font(ChakaFont.caption)
                            .foregroundStyle(ChakaTheme.faint)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                VStack(spacing: 8) {
                    ForEach(groups) { group in
                        let displayGroupLabel = l10n.groupLabel(id: group.id, fallback: group.label)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(displayGroupLabel)
                                .font(ChakaFont.captionStrong)
                                .foregroundStyle(ChakaTheme.faint)
                                .padding(.horizontal, 2)

                            VStack(spacing: 0) {
                                ForEach(group.nodes) { node in
                                    nodeRow(node, rawGroupLabel: group.label, displayGroupLabel: displayGroupLabel)
                                    if node.id != group.nodes.last?.id {
                                        ChakaDivider(leadingInset: 36, subtle: true)
                                    }
                                }
                            }
                            .background(
                                RoundedRectangle(cornerRadius: ChakaTheme.radiusCard)
                                    .fill(ChakaTheme.surface)
                            )
                            .overlay(alignment: .top) {
                                Rectangle()
                                    .fill(ChakaTheme.topHighlight)
                                    .frame(height: 1)
                                    .padding(.horizontal, 6)
                            }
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

    private func nodeRow(_ node: NodeItem, rawGroupLabel: String, displayGroupLabel: String) -> some View {
        let selected = store.state?.selectedNode == node.name
        let delay = store.delays[node.name] ?? node.delayMs
        let subtitle = l10n.nodeSubtitle(protocol: node.protocol, cleanSubtitle: node.cleanSubtitle)
        let localizedTag = l10n.compactTag(node.compactTag)
        let redundantTag: Bool = {
            guard let raw = node.compactTag else { return false }
            let loc = localizedTag ?? ""
            return rawGroupLabel.localizedCaseInsensitiveContains(raw)
                || (!loc.isEmpty && displayGroupLabel.localizedCaseInsensitiveContains(loc))
        }()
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
                        .font(ChakaFont.meta)
                        .foregroundStyle(ChakaTheme.faint)
                        .frame(width: 18)
                        .accessibilityHidden(true)
                }

                HStack(spacing: 6) {
                    Text(node.displayTitle)
                        .font(selected ? ChakaFont.bodyStrong : ChakaFont.body)
                        .foregroundStyle(selected ? ChakaTheme.porcelain : ChakaTheme.porcelain.opacity(0.88))
                        .lineLimit(1)

                    if let tag = localizedTag, !redundantTag {
                        Text(tag)
                            .font(ChakaFont.caption)
                            .foregroundStyle(selected ? ChakaTheme.muted : ChakaTheme.faint)
                            .lineLimit(1)
                    } else if node.compactTag == nil && !subtitle.isEmpty && subtitle.count <= 16 {
                        Text(subtitle)
                            .font(ChakaFont.caption)
                            .foregroundStyle(selected ? ChakaTheme.muted : ChakaTheme.faint)
                            .lineLimit(1)
                    }

                    if node.isEncrypted {
                        Image(systemName: "lock.shield")
                            .font(ChakaFont.caption)
                            .foregroundStyle(selected ? ChakaTheme.muted : ChakaTheme.faint)
                            .help(l10n.text(.enhancedEncryption))
                            .accessibilityLabel(l10n.text(.encrypted))
                    }
                }

                Spacer(minLength: 4)

                if let delay, delay != 0 {
                    Text(delay > 0 ? "\(delay) ms" : l10n.text(.timeout))
                        .font(ChakaFont.caption.monospacedDigit())
                        .foregroundStyle(ChakaTheme.latencyColor(for: delay))
                        .frame(minWidth: 46, alignment: .trailing)
                } else {
                    Text("")
                        .font(ChakaFont.caption)
                        .frame(minWidth: 46, alignment: .trailing)
                }

                Image(systemName: "checkmark")
                    .font(ChakaFont.captionBold)
                    .foregroundStyle(selected ? ChakaTheme.cobaltBright : .clear)
                    .frame(width: 12, alignment: .center)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .frame(height: 31)
            .overlay(alignment: .leading) {
                if selected {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(ChakaTheme.cobaltBright)
                        .frame(width: 2.5, height: 18)
                        .padding(.leading, 1)
                        .matchedGeometryEffect(id: "activeLineBar", in: lineNamespace)
                }
            }
        }
        .buttonStyle(ChakaRowButtonStyle(isSelected: selected))
        .disabled(store.isBusy)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .animation(reduceMotion ? nil : .spring(duration: 0.22, bounce: 0.08), value: store.state?.selectedNode)
        .contextMenu {
            Button(l10n.text(.copyLineName)) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(node.name, forType: .string)
            }
        }
    }

    // MARK: - Error Strip & Footer

    private func errorStrip(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(ChakaFont.captionStrong)
                .foregroundStyle(ChakaTheme.warning)
            Text(message)
                .font(ChakaFont.caption)
                .foregroundStyle(ChakaTheme.porcelain.opacity(0.92))
                .lineLimit(2)
                .textSelection(.enabled)
            Spacer(minLength: 4)
            Button(l10n.text(.retry)) {
                Task { await store.refreshAccount() }
            }
            .buttonStyle(ChakaTextButtonStyle())
            .font(ChakaFont.captionStrong)

            Button(l10n.text(.dismissError), systemImage: "xmark") {
                store.errorMessage = nil
            }
            .labelStyle(.iconOnly)
            .font(ChakaFont.captionBold)
            .buttonStyle(ChakaIconButtonStyle(size: 22))
            .help(l10n.text(.dismissError))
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
        let tunHelp = isTUN
            ? l10n.text(.tunSwitchToSystemHelp)
            : (isPriv ? l10n.text(.tunSwitchToTunHelp) : l10n.text(.tunEnableAdminHelp))

        return HStack(spacing: 8) {
            HStack(spacing: 2) {
                modeChip(l10n.text(.smart), mode: .rule, help: l10n.text(.smartModeHelp))
                modeChip(l10n.text(.global), mode: .global, help: l10n.text(.globalModeHelp))
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: ChakaTheme.radiusControl)
                    .fill(ChakaTheme.surface)
            )
            .animation(reduceMotion ? nil : .spring(duration: 0.24, bounce: 0.08), value: store.state?.mode)

            Spacer()

            Button {
                let next: TunnelMode = isTUN ? .systemProxy : .tun
                Task { await store.setTunnelMode(next) }
            } label: {
                HStack(spacing: 5) {
                    if isTUN {
                        Image(systemName: "shield.lefthalf.filled")
                            .font(ChakaFont.caption)
                            .foregroundStyle(ChakaTheme.cobaltBright)
                    } else if !isPriv {
                        Image(systemName: "lock.fill")
                            .font(ChakaFont.caption)
                    }
                    Text(isTUN ? l10n.text(.tun) : l10n.text(.systemProxy))
                        .font(ChakaFont.metaStrong)
                }
            }
            .buttonStyle(
                ChakaSecondaryButtonStyle(
                    compact: true,
                    activeBorder: isTUN ? ChakaTheme.cobalt.opacity(0.55) : nil
                )
            )
            .help(tunHelp)
            .disabled(store.isBusy)
            .accessibilityLabel(isTUN ? l10n.text(.tunModeActiveA11y) : l10n.text(.systemModeActiveA11y))
            .accessibilityHint(tunHelp)
        }
    }

    private func modeChip(_ label: String, mode: ProxyMode, help: String) -> some View {
        let active = (store.state?.mode ?? .rule) == mode
        return Button {
            Task { await store.setMode(mode) }
        } label: {
            Text(label)
                .font(active ? ChakaFont.metaBold : ChakaFont.meta)
                .foregroundStyle(active ? ChakaTheme.porcelain : ChakaTheme.muted)
                .padding(.horizontal, 10)
                .frame(height: 22)
                .background {
                    if active {
                        RoundedRectangle(cornerRadius: ChakaTheme.radiusInner)
                            .fill(ChakaTheme.surfaceHover)
                            .overlay(
                                RoundedRectangle(cornerRadius: ChakaTheme.radiusInner)
                                    .strokeBorder(ChakaTheme.hairlineStrong, lineWidth: 1)
                            )
                            .matchedGeometryEffect(id: "modeThumb", in: modeNamespace)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: ChakaTheme.radiusInner))
        }
        .buttonStyle(.plain)
        .disabled(store.isBusy)
        .help(help)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
