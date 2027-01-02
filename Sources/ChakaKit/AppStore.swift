import AppKit
import Foundation
import Network
import Observation

/// Startup phase separating bootstrap loading/failure from a signed-out state.
public enum BootstrapPhase: Equatable, Sendable {
    case loading
    case failed(String)
    case ready
}

/// Centralized observable store shared 1:1 by the Main Window and Menu Bar Popover.
@MainActor
@Observable
public final class AppStore {
    private static let languageDefaultsKey = "chaka.language"
    private static let dismissedUpdateDefaultsKey = "chaka.dismissedUpdateVersion"
    private static let dismissedAnnouncementsDefaultsKey = "chaka.dismissedAnnouncements"
    private static let autoInstallUpdatesDefaultsKey = "chaka.autoInstallUpdates"

    public var bootstrapPhase: BootstrapPhase = .loading
    public var state: StateSnapshot?
    public var versionInfo: VersionInfo?
    public let clientLogs = ClientLogBuffer()
    public var delays: [String: Int] = [:]
    public var isBootstrapping = false
    public var isBusy = false
    public var isTestingDelays = false
    public var isCheckingUpdate = false
    public var isUpgradingHelper = false
    public var helperApprovalRequired = false
    public var updateError: String?
    public var appUpdatePhase: AppUpdatePhase = .idle
    private var autoStagedVersion: String?
    private var updateStageTask: Task<Void, Never>?
    public var activeAnnouncement: AnnouncementInfo?
    private var sessionDismissedAnnouncementIDs: Set<String> = []
    private var dismissedAnnouncementIDs: Set<String> = []
    public var dismissedUpdateVersion: String? {
        didSet {
            defaults.set(dismissedUpdateVersion, forKey: Self.dismissedUpdateDefaultsKey)
        }
    }
    public var autoInstallUpdates: Bool {
        didSet {
            defaults.set(autoInstallUpdates, forKey: Self.autoInstallUpdatesDefaultsKey)
        }
    }
    public var errorMessage: String?
    public var launchAtLoginError: String?
    public var retryAction: (() async -> Void)?
    public var lastDiag: DiagResult?
    public var selectedSettingsTab: SettingsTabID = .general
    public var language: AppLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: Self.languageDefaultsKey)
        }
    }
    public var launchAtLogin: Bool {
        didSet {
            guard !suppressStartupDefaultsPersistence else { return }
            defaults.set(launchAtLogin, forKey: LaunchPreferences.launchAtLoginKey)
        }
    }
    public var silentLaunch: Bool {
        didSet {
            guard !suppressStartupDefaultsPersistence else { return }
            defaults.set(silentLaunch, forKey: LaunchPreferences.silentLaunchKey)
        }
    }

    public let transport: any CoreTransport
    private let daemonManager: DaemonManager
    private let defaults: UserDefaults
    private let launchAgentManager: LaunchAgentManager
    private let bundlePath: String?
    private var suppressStartupDefaultsPersistence = false
    private var pendingTUNAfterApproval = false
    private var pendingConnectAfterApproval = false
    private var didAutoRefreshSMHelper = false
    private var pollTask: Task<Void, Never>?
    private var consecutivePollFailures = 0
    private var wakeObserver: NSObjectProtocol?
    private var activeAppObserver: NSObjectProtocol?
    private var pathMonitor: NWPathMonitor?
    private var didReceiveInitialPath = false
    private var lastPhysicalPathFingerprint: String?
    private var lastReconcileAt: Date?
    private var reconcileTask: Task<Void, Never>?
    private var didShutdown = false

    public init(
        transport: any CoreTransport = DaemonSocketTransport(),
        daemonManager: DaemonManager = DaemonManager(),
        defaults: UserDefaults = .standard,
        launchAgentManager: LaunchAgentManager = .shared,
        bundlePath: String? = nil,
        hasBoundAccountOnDisk: Bool? = nil
    ) {
        self.defaults = defaults
        self.launchAgentManager = launchAgentManager
        self.bundlePath = bundlePath
        let saved = defaults.string(forKey: Self.languageDefaultsKey)
        self.language = saved.flatMap(AppLanguage.init(rawValue:)) ?? .system
        let hasAccount = hasBoundAccountOnDisk ?? LaunchPreferences.hasPersistedAccount()
        self.launchAtLogin = LaunchPreferences.isLaunchAtLoginEnabled(defaults: defaults, hasBoundAccount: hasAccount)
        self.silentLaunch = LaunchPreferences.isSilentLaunchEnabled(defaults: defaults, hasBoundAccount: hasAccount)
        self.dismissedUpdateVersion = defaults.string(forKey: Self.dismissedUpdateDefaultsKey)
        if defaults.object(forKey: Self.autoInstallUpdatesDefaultsKey) == nil {
            self.autoInstallUpdates = true
        } else {
            self.autoInstallUpdates = defaults.bool(forKey: Self.autoInstallUpdatesDefaultsKey)
        }
        let savedAnnouncements = defaults.stringArray(forKey: Self.dismissedAnnouncementsDefaultsKey) ?? []
        self.dismissedAnnouncementIDs = Set(savedAnnouncements)
        self.transport = transport
        self.daemonManager = daemonManager
    }

    public var pendingAnnouncement: AnnouncementInfo? {
        guard let ann = state?.announcement,
              ann.validURL != nil,
              !ann.isExpired,
              !sessionDismissedAnnouncementIDs.contains(ann.id) else {
            return nil
        }
        if ann.once && dismissedAnnouncementIDs.contains(ann.id) {
            return nil
        }
        return ann
    }

    public func claimPendingAnnouncement() -> AnnouncementInfo? {
        guard let pending = pendingAnnouncement else { return nil }
        if activeAnnouncement?.id == pending.id {
            return nil
        }
        activeAnnouncement = pending
        return pending
    }

    public func dismissAnnouncement(_ ann: AnnouncementInfo, persistDefaults: UserDefaults? = nil) {
        sessionDismissedAnnouncementIDs.insert(ann.id)
        if ann.once {
            dismissedAnnouncementIDs.insert(ann.id)
            (persistDefaults ?? defaults).set(Array(dismissedAnnouncementIDs).sorted(), forKey: Self.dismissedAnnouncementsDefaultsKey)
        }
        if activeAnnouncement?.id == ann.id {
            activeAnnouncement = nil
        }
    }

    private var effectiveBundlePath: String {
        bundlePath ?? Bundle.main.bundlePath
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            try launchAgentManager.syncLaunchAgent(enabled: enabled, bundlePath: effectiveBundlePath)
            launchAtLogin = enabled
        } catch {
            launchAtLoginError = error.localizedDescription
        }
    }

    public func syncLaunchAtLoginIfNeeded() {
        do {
            try launchAgentManager.syncLaunchAgent(enabled: launchAtLogin, bundlePath: effectiveBundlePath)
        } catch {
            // Keep startup non-fatal; explicit toggle surfaces any write error.
        }
    }

    private func setStartupPropertiesWithoutPersisting(launchAtLogin nextLaunch: Bool, silentLaunch nextSilent: Bool) {
        suppressStartupDefaultsPersistence = true
        defer { suppressStartupDefaultsPersistence = false }
        if launchAtLogin != nextLaunch {
            launchAtLogin = nextLaunch
        }
        if silentLaunch != nextSilent {
            silentLaunch = nextSilent
        }
    }

    private func reconcileStartupPreferences(forBoundAccount bound: Bool) {
        if bound {
            applyPostSignInStartupDefaultsIfNeeded()
        } else {
            setStartupPropertiesWithoutPersisting(
                launchAtLogin: LaunchPreferences.isLaunchAtLoginEnabled(defaults: defaults, hasBoundAccount: false),
                silentLaunch: LaunchPreferences.isSilentLaunchEnabled(defaults: defaults, hasBoundAccount: false)
            )
            syncLaunchAtLoginIfNeeded()
        }
    }

    private func applyPostSignInStartupDefaultsIfNeeded() {
        var launchAtLoginAllowed = true
        if !LaunchPreferences.hasExplicitLaunchAtLogin(defaults: defaults) {
            launchAtLoginError = nil
            do {
                try launchAgentManager.syncLaunchAgent(enabled: true, bundlePath: effectiveBundlePath)
            } catch {
                launchAtLoginError = error.localizedDescription
                launchAtLoginAllowed = false
            }
        } else {
            syncLaunchAtLoginIfNeeded()
        }

        LaunchPreferences.enablePostSignInDefaultsIfUnset(
            defaults: defaults,
            allowLaunchAtLogin: launchAtLoginAllowed
        )
        setStartupPropertiesWithoutPersisting(
            launchAtLogin: LaunchPreferences.isLaunchAtLoginEnabled(defaults: defaults, hasBoundAccount: launchAtLoginAllowed),
            silentLaunch: LaunchPreferences.isSilentLaunchEnabled(defaults: defaults, hasBoundAccount: true)
        )
    }

    public var hasUpdateAttention: Bool {
        guard let status = state?.update?.status else { return false }
        return status == .updateAvailable || status == .updateRequired
    }

    public func dismissError() {
        errorMessage = nil
        retryAction = nil
    }

    public func retryLastAction() async {
        guard let action = retryAction else { return }
        await action()
    }

    public var autoSyncIntervalLabel: String {
        let secs = state?.account.updateIntervalSecs ?? 0
        let effective = secs > 0 ? secs : 3600
        if effective >= 3600 && effective % 3600 == 0 {
            return l10n.format(.syncEveryHours, "\(effective / 3600)")
        }
        return l10n.format(.syncEveryMinutes, "\(max(5, effective / 60))")
    }

    public var appVersion: String {
        if let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String, !v.isEmpty {
            return v
        }
        return "0.2.0"
    }

    public func openLoginItemsSettings() {
        daemonManager.openSystemSettingsLoginItems()
    }

    public var updateInfo: UpdateInfo? {
        state?.update
    }

    public var helperInfo: HelperInfo? {
        state?.helper
    }

    public var helperNeedsUpgrade: Bool {
        helperInfo?.needsUpgrade ?? false
    }

    public var isHelperLegacy: Bool {
        helperInfo?.status == .legacy
    }

    public var canSelfUpdateCurrentOffer: Bool {
        guard let info = state?.update else { return false }
        return AppUpdater.shared.canInteractiveInstall(info: info)
    }

    public var visibleUpdateBanner: UpdateInfo? {
        guard let info = state?.update else { return nil }
        switch info.status {
        case .updateRequired:
            return info
        case .updateAvailable:
            if let latest = info.latestVersion, latest == dismissedUpdateVersion {
                return nil
            }
            return info
        default:
            return nil
        }
    }

    private var currentPlatformTag: String {
        #if arch(arm64)
        return "darwin-arm64"
        #elseif arch(x86_64)
        return "darwin-amd64"
        #else
        return "darwin"
        #endif
    }

    public var locale: ResolvedLocale { language.resolve() }
    public var l10n: L10n { L10n(locale: locale) }

    public var trayState: TrayState { state?.trayState ?? .off }
    public var isConnected: Bool { state?.connected ?? false }
    public var isBound: Bool { state?.account.bound ?? false }

    public var statusTitle: String {
        if isBootstrapping && state == nil { return l10n.text(.connecting) }
        guard let s = state else { return l10n.text(.offline) }
        return s.connected ? l10n.text(.connected) : l10n.text(.disconnected)
    }

    public var activeTailnetName: String? {
        state?.activeTailnet?.name
    }

    public var hasPendingTailnetAuth: Bool {
        state?.tailnets.contains { $0.status == "starting" || $0.status == "needs_auth" } ?? false
    }

    public var activeModeLabel: String {
        guard let s = state else { return l10n.text(.systemProxy) }
        return s.tunnelMode == .tun ? l10n.text(.tun) : l10n.text(.systemProxy)
    }

    public var activeLineDelay: Int? {
        guard let item = state?.selectedNodeItem else { return nil }
        let d = delays[item.name] ?? item.delayMs
        return (d ?? 0) != 0 ? d : nil
    }

    public var statusSubtitle: String {
        guard let s = state else { return l10n.text(.waitingForService) }
        if let item = s.selectedNodeItem {
            let prefix = item.flag.isEmpty ? "" : "\(item.flag) "
            return "\(prefix)\(item.displayTitle)"
        }
        if !s.connected {
            return l10n.text(.clickToConnect)
        }
        return s.selectedNode.isEmpty ? l10n.text(.protected) : s.selectedNode
    }

    public func quotaTotalLabel(_ quota: Quota) -> String {
        quota.isUnlimited ? l10n.text(.unlimited) : quota.totalLabel
    }

    public var visibleError: String? {
        if let err = errorMessage, !err.isEmpty { return err }
        if let daemonErr = state?.lastError, !daemonErr.isEmpty { return daemonErr }
        return nil
    }

    public func openSettings(tab: SettingsTabID? = nil) {
        if let tab {
            selectedSettingsTab = tab
        }
    }

    public func start(force: Bool = false) async {
        if !force && bootstrapPhase == .ready && state != nil && pollTask != nil {
            return
        }
        guard !isBootstrapping else { return }
        isBootstrapping = true
        if state == nil {
            bootstrapPhase = .loading
        }
        errorMessage = nil
        defer { isBootstrapping = false }

        do {
            let stub = ProcessInfo.processInfo.environment["CHAKA_STUB"] == "1"
            let socketTransport = transport as? DaemonSocketTransport
            let info = try await daemonManager.ensureRunning(transport: socketTransport, stub: stub)
            self.versionInfo = info
            self.state = try await transport.fetchState()
            reconcileStartupPreferences(forBoundAccount: self.state?.account.bound ?? false)
            await syncHelperApprovalState()
            if daemonManager.preferredKernelHelperBackend() == .smAppService,
               daemonManager.smAppServiceStatus() == .enabled,
               !daemonManager.hasLegacyLaunchDaemonsOnDisk(),
               state?.helper?.status == .outdated,
               !didAutoRefreshSMHelper,
               let sockTransport = transport as? DaemonSocketTransport {
                didAutoRefreshSMHelper = true
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isUpgradingHelper = true
                    defer { self.isUpgradingHelper = false }
                    if let outcome = try? await self.daemonManager.installPrivilegedService(
                        transport: sockTransport,
                        prompt: self.l10n.text(.adminPromptInstallHelper),
                        migrationPrompt: self.l10n.text(.helperMigrationPrompt)
                    ) {
                        if let snap = outcome.snapshot {
                            self.state = snap
                        }
                        self.helperApprovalRequired = outcome.requiresApproval
                    }
                }
            }
            self.consecutivePollFailures = 0
            self.bootstrapPhase = .ready
            startPolling()
            startNetworkObservers()
            if state?.update?.autoCheck ?? true {
                Task { @MainActor [weak self] in
                    await self?.checkForUpdates(force: false)
                }
            }
        } catch {
            self.errorMessage = error.localizedDescription
            if self.state == nil {
                self.bootstrapPhase = .failed(error.localizedDescription)
            }
        }
    }

    public func shutdown() {
        guard !didShutdown else { return }
        didShutdown = true
        pollTask?.cancel()
        pollTask = nil
        reconcileTask?.cancel()
        reconcileTask = nil
        stopNetworkObservers()
        let sockPath = (transport as? DaemonSocketTransport)?.socketPath ?? DaemonPaths.socketPath
        daemonManager.shutdownDaemonSync(socketPath: sockPath)
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                let fast = (self?.hasPendingTailnetAuth ?? false) || (self?.helperApprovalRequired ?? false)
                let interval: Duration = fast ? .milliseconds(1500) : .seconds(5)
                do {
                    try await Task.sleep(for: interval)
                } catch {
                    break
                }
                guard let self, !Task.isCancelled else { break }
                await self.refreshStateSilently()
            }
        }
    }

    private func startNetworkObservers() {
        if wakeObserver == nil {
            wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.scheduleReconcile()
                }
            }
        }
        if activeAppObserver == nil {
            activeAppObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    await self?.refreshHelperApprovalAndState()
                }
            }
        }
        if pathMonitor == nil {
            didReceiveInitialPath = false
            lastPhysicalPathFingerprint = nil
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { [weak self] path in
                let fingerprint = Self.physicalPathFingerprint(for: path)
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if !self.didReceiveInitialPath {
                        self.didReceiveInitialPath = true
                        self.lastPhysicalPathFingerprint = fingerprint
                        return
                    }
                    guard fingerprint != self.lastPhysicalPathFingerprint else {
                        return
                    }
                    self.lastPhysicalPathFingerprint = fingerprint
                    if path.status == .satisfied {
                        self.scheduleReconcile()
                    }
                }
            }
            monitor.start(queue: DispatchQueue(label: "\(AppIdentity.bundleID).netpath"))
            pathMonitor = monitor
        }
    }

    nonisolated private static func physicalPathFingerprint(for path: NWPath) -> String {
        let entries: [String] = path.availableInterfaces.compactMap { iface in
            let kind: String
            switch iface.type {
            case .wifi: kind = "wifi"
            case .wiredEthernet: kind = "wiredEthernet"
            case .cellular: kind = "cellular"
            default: return nil // Ignore utun*, loopback, awdl0, and virtual interfaces
            }
            return "\(iface.name):\(kind)"
        }
        return entries.sorted().joined(separator: ",")
    }

    private func stopNetworkObservers() {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        if let activeAppObserver {
            NotificationCenter.default.removeObserver(activeAppObserver)
            self.activeAppObserver = nil
        }
        pathMonitor?.cancel()
        pathMonitor = nil
        didReceiveInitialPath = false
        lastPhysicalPathFingerprint = nil
    }

    private func refreshHelperApprovalAndState() async {
        await refreshStateSilently()
        await syncHelperApprovalState()
    }

    private func syncHelperApprovalState() async {
        guard let status = daemonManager.smAppServiceStatus() else {
            helperApprovalRequired = false
            return
        }
        let wasAwaiting = helperApprovalRequired
        let needsApproval = (status == .requiresApproval)
        helperApprovalRequired = needsApproval

        if wasAwaiting && status == .enabled && (state?.isTunPrivileged == true) {
            let shouldSetTUN = pendingTUNAfterApproval
            let shouldConnect = pendingConnectAfterApproval
            pendingTUNAfterApproval = false
            pendingConnectAfterApproval = false
            if shouldSetTUN {
                if let snap = try? await transport.setMode(tunnelMode: .tun) {
                    self.state = snap
                }
            }
            if shouldConnect && !(state?.connected ?? false) {
                if let snap = try? await transport.connect() {
                    self.state = snap
                }
            }
        }
    }

    private func scheduleReconcile() {
        guard isConnected else { return }
        if let last = lastReconcileAt, Date().timeIntervalSince(last) < 15 {
            return
        }
        reconcileTask?.cancel()
        reconcileTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(2))
            } catch {
                return
            }
            guard let self, self.isConnected else { return }
            self.lastReconcileAt = Date()
            do {
                let snap = try await self.transport.reconcileNetwork()
                if let current = self.state, !current.isSemanticallyEqual(to: snap) {
                    self.state = snap
                } else if self.state == nil {
                    self.state = snap
                }
            } catch let err as RPCError where err.code == "method_not_found" {
                // Gracefully ignore when connected to an older running root daemon (0.1.0).
            } catch {
                // Keep quiet on transient wake/network races; Proxy Guard will retry.
            }
        }
    }

    public func refreshStateSilently() async {
        do {
            let snap = try await transport.fetchState()
            consecutivePollFailures = 0
            if let current = self.state, current.isSemanticallyEqual(to: snap) {
                await syncHelperApprovalState()
                return
            }
            let wasBound = self.isBound
            self.state = snap
            if !wasBound && snap.account.bound {
                applyPostSignInStartupDefaultsIfNeeded()
            }
            await syncHelperApprovalState()
        } catch {
            consecutivePollFailures += 1
            if consecutivePollFailures >= 2 {
                consecutivePollFailures = 0
                let stub = ProcessInfo.processInfo.environment["CHAKA_STUB"] == "1"
                let socketTransport = transport as? DaemonSocketTransport
                if let info = try? await daemonManager.ensureRunning(transport: socketTransport, stub: stub) {
                    self.versionInfo = info
                    if let snap = try? await transport.fetchState() {
                        let wasBound = self.isBound
                        self.state = snap
                        if !wasBound && snap.account.bound {
                            applyPostSignInStartupDefaultsIfNeeded()
                        }
                        await syncHelperApprovalState()
                    }
                }
            }
        }
    }

    public func toggleConnection() async {
        await runAction(retry: { [weak self] in await self?.toggleConnection() }) {
            if self.isConnected {
                self.state = try await self.transport.disconnect()
            } else {
                if self.state?.tunnelMode == .tun && (!(self.state?.isTunPrivileged ?? false) || self.helperNeedsUpgrade) {
                    guard let sockTransport = self.transport as? DaemonSocketTransport else {
                        throw RPCError(code: "tun_unavailable", message: self.l10n.text(.tunRequiresDesktop))
                    }
                    self.isUpgradingHelper = true
                    defer { self.isUpgradingHelper = false }
                    let outcome = try await self.daemonManager.installPrivilegedService(
                        transport: sockTransport,
                        prompt: self.l10n.text(.adminPromptInstallHelper),
                        migrationPrompt: self.l10n.text(.helperMigrationPrompt)
                    )
                    if let snap = outcome.snapshot {
                        self.state = snap
                    }
                    if outcome.requiresApproval {
                        self.helperApprovalRequired = true
                        self.pendingConnectAfterApproval = true
                        return
                    }
                    self.helperApprovalRequired = false
                }
                self.state = try await self.transport.connect()
            }
        }
    }

    public func disconnectIfConnected() async {
        guard isConnected else { return }
        await runAction {
            self.state = try await self.transport.disconnect()
        }
    }

    public func signIn(accessPass: String) async -> Bool {
        await bindAccount(accessPass)
    }

    public func bindAccount(_ input: String) async -> Bool {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return await runAction {
            let snap = try await self.transport.bindAccount(input: trimmed)
            self.state = snap
            if snap.account.bound {
                self.applyPostSignInStartupDefaultsIfNeeded()
            }
        }
    }

    public func refreshAccount() async {
        await runAction(retry: { [weak self] in await self?.refreshAccount() }) {
            self.state = try await self.transport.refreshAccount()
        }
    }

    public func unbindAccount() async {
        await runAction {
            self.state = try await self.transport.unbindAccount()
            self.delays = [:]
            self.lastDiag = nil
        }
    }

    public func setMode(_ mode: ProxyMode) async {
        await runAction {
            self.state = try await self.transport.setMode(mode: mode)
        }
    }

    public func setTunnelMode(_ tunnelMode: TunnelMode) async {
        await runAction(retry: { [weak self] in await self?.setTunnelMode(tunnelMode) }) {
            if tunnelMode == .tun && (!(self.state?.isTunPrivileged ?? false) || self.helperNeedsUpgrade) {
                guard let sockTransport = self.transport as? DaemonSocketTransport else {
                    throw RPCError(code: "tun_unavailable", message: self.l10n.text(.tunRequiresDesktop))
                }
                self.isUpgradingHelper = true
                defer { self.isUpgradingHelper = false }
                let outcome = try await self.daemonManager.installPrivilegedService(
                    transport: sockTransport,
                    prompt: self.l10n.text(.adminPromptInstallHelper),
                    migrationPrompt: self.l10n.text(.helperMigrationPrompt)
                )
                if let snap = outcome.snapshot {
                    self.state = snap
                }
                if outcome.requiresApproval {
                    self.helperApprovalRequired = true
                    self.pendingTUNAfterApproval = true
                    return
                }
                self.helperApprovalRequired = false
            }
            self.state = try await self.transport.setMode(tunnelMode: tunnelMode)
        }
    }

    public func installTUNService() async {
        await runAction {
            guard let sockTransport = self.transport as? DaemonSocketTransport else { return }
            self.isUpgradingHelper = true
            defer { self.isUpgradingHelper = false }
            let outcome = try await self.daemonManager.installPrivilegedService(
                transport: sockTransport,
                prompt: self.l10n.text(.adminPromptInstallHelper),
                migrationPrompt: self.l10n.text(.helperMigrationPrompt)
            )
            if let snap = outcome.snapshot {
                self.state = snap
            }
            self.helperApprovalRequired = outcome.requiresApproval
            if !outcome.requiresApproval {
                self.pendingTUNAfterApproval = false
                self.pendingConnectAfterApproval = false
            }
        }
    }

    public func upgradeTUNService() async {
        await installTUNService()
    }

    public func uninstallTUNService() async {
        await runAction {
            guard let sockTransport = self.transport as? DaemonSocketTransport else { return }
            self.isUpgradingHelper = true
            defer { self.isUpgradingHelper = false }
            self.pendingTUNAfterApproval = false
            self.pendingConnectAfterApproval = false
            if self.state?.tunnelMode == .tun {
                let quickTransport = DaemonSocketTransport(socketPath: sockTransport.socketPath, timeoutSeconds: 5)
                if let switched = try? await quickTransport.setMode(tunnelMode: .systemProxy) {
                    self.state = switched
                }
            }
            self.state = try await self.daemonManager.uninstallPrivilegedService(
                transport: sockTransport,
                prompt: self.l10n.text(.adminPromptUninstallHelper)
            )
            self.helperApprovalRequired = false
            self.versionInfo = try? await self.transport.version()
        }
    }

    public func selectNode(_ name: String) async {
        await runAction {
            self.state = try await self.transport.selectNode(name)
        }
    }

    public func testDelays() async {
        guard !isTestingDelays, isConnected else { return }
        isTestingDelays = true
        defer { isTestingDelays = false }
        do {
            let report = try await transport.testDelays()
            self.delays = report.delays
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    public func addEmbeddedTailnet(_ params: AddEmbeddedTailnetParams) async -> Bool {
        await runAction {
            _ = try await self.transport.addEmbeddedTailnet(params)
            self.state = try await self.transport.fetchState()
        }
    }

    public func startTailnetLogin(_ params: StartTailnetLoginParams) async -> TailnetProfile? {
        guard !isBusy else { return nil }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let profile = try await transport.startTailnetLogin(params)
            self.state = try? await transport.fetchState()
            if let auth = profile.authUrl, let url = URL(string: auth) {
                NSWorkspace.shared.open(url)
            }
            return profile
        } catch let err as RPCError where err.code == "method_not_found" {
            self.errorMessage = l10n.text(.tailnetRequiresDaemonUpdate)
            return nil
        } catch {
            self.errorMessage = error.localizedDescription
            return nil
        }
    }

    public func cancelTailnetLogin(id: String) async {
        do {
            self.state = try await transport.cancelTailnetLogin(id: id)
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    public func removeTailnet(id: String) async {
        await runAction {
            _ = try await self.transport.removeTailnet(id: id)
            self.state = try await self.transport.fetchState()
        }
    }

    public func switchTailnet(id: String?) async {
        await runAction(retry: { [weak self] in await self?.switchTailnet(id: id) }) {
            if let id {
                self.state = try await self.transport.switchTailnet(id: id)
            } else {
                self.state = try await self.transport.disconnectTailnet()
            }
        }
    }

    public func setAutoCheckUpdates(_ enabled: Bool) async {
        updateError = nil
        do {
            _ = try await transport.setUpdateConfig(SetUpdateConfigParams(autoCheck: enabled))
            if let snap = try? await transport.fetchState() {
                self.state = snap
            }
        } catch let err as RPCError where err.code == "method_not_found" {
            // Gracefully ignore when connected to an older running daemon.
        } catch {
            updateError = error.localizedDescription
        }
    }

    public func runDiag() async {
        await runAction {
            self.lastDiag = try await self.transport.runDiag()
        }
    }

    public func checkForUpdates(force: Bool = true) async {
        guard !isCheckingUpdate else { return }
        isCheckingUpdate = true
        updateError = nil
        defer { isCheckingUpdate = false }
        do {
            let params = CheckUpdateParams(
                currentVersion: appVersion,
                platform: currentPlatformTag,
                force: force
            )
            _ = try await transport.checkUpdate(params)
            if let snap = try? await transport.fetchState() {
                self.state = snap
                maybeAutoStageUpdate(from: snap.update)
            }
        } catch let err as RPCError where err.code == "method_not_found" {
            // Gracefully ignore when connected to an older running daemon.
        } catch {
            if force {
                updateError = error.localizedDescription
            }
        }
    }

    private func maybeAutoStageUpdate(from info: UpdateInfo?) {
        guard autoInstallUpdates,
              let info,
              info.status == .updateAvailable || info.status == .updateRequired,
              let latest = info.latestVersion, !latest.isEmpty,
              autoStagedVersion != latest,
              AppUpdater.shared.canAutoStage(info: info) else {
            return
        }
        switch appUpdatePhase {
        case .downloading, .verifying, .installing:
            return
        case .readyToRestart(let stagedVer, _) where stagedVer == latest:
            return
        default:
            break
        }
        stageAppUpdate(info, autoRestart: false)
    }

    public func installOrApplyAppUpdate() {
        switch appUpdatePhase {
        case .readyToRestart:
            restartToApplyUpdate()
            return
        case .downloading, .verifying, .installing:
            return
        default:
            break
        }
        guard let info = state?.update else { return }
        if AppUpdater.shared.canInteractiveInstall(info: info) {
            stageAppUpdate(info, autoRestart: true)
        } else if let url = info.actionURL {
            NSWorkspace.shared.open(url)
        }
    }

    private func stageAppUpdate(_ info: UpdateInfo, autoRestart: Bool) {
        updateError = nil
        updateStageTask?.cancel()
        let requireSHA = !autoRestart
        let targetVersion = info.latestVersion ?? info.displayLatestVersion
        appUpdatePhase = .downloading(0)

        updateStageTask = Task { [weak self] in
            guard let self else { return }
            do {
                let stagedURL = try await AppUpdater.shared.downloadAndStage(
                    info: info,
                    requireSHA256: requireSHA,
                    onProgress: { [weak self] frac in
                        Task { @MainActor [weak self] in
                            guard let self else { return }
                            if case .downloading = self.appUpdatePhase {
                                self.appUpdatePhase = .downloading(frac)
                            }
                        }
                    },
                    onVerifying: { [weak self] in
                        Task { @MainActor [weak self] in
                            self?.appUpdatePhase = .verifying
                        }
                    }
                )
                guard !Task.isCancelled else { return }
                self.autoStagedVersion = targetVersion
                self.appUpdatePhase = .readyToRestart(version: targetVersion, stagedAppPath: stagedURL.path)
                if autoRestart {
                    self.restartToApplyUpdate()
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.appUpdatePhase = .failed(error.localizedDescription)
                if autoRestart {
                    self.updateError = error.localizedDescription
                }
            }
        }
    }

    public func restartToApplyUpdate() {
        guard case .readyToRestart(_, let stagedPath) = appUpdatePhase else {
            return
        }
        appUpdatePhase = .installing
        do {
            try AppUpdater.shared.applyStagedUpdateAndRelaunch(
                stagedAppURL: URL(fileURLWithPath: stagedPath),
                beforeExit: { self.shutdown() }
            )
        } catch {
            appUpdatePhase = .failed(error.localizedDescription)
            updateError = error.localizedDescription
        }
    }

    public func dismissOptionalUpdate() {
        if let info = state?.update, info.status == .updateAvailable, let latest = info.latestVersion {
            dismissedUpdateVersion = latest
        }
    }

    public func handleOpenURL(_ url: URL) async {
        let scheme = url.scheme?.lowercased()
        let host = url.host?.lowercased()
        if (scheme == "chaka" && host == "auth") || (scheme == "asumi" && host == "bind") {
            _ = await signIn(accessPass: url.absoluteString)
        }
    }

    @discardableResult
    private func runAction(
        retry: (@MainActor () async -> Void)? = nil,
        _ body: @escaping () async throws -> Void
    ) async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        errorMessage = nil
        retryAction = nil
        defer { isBusy = false }
        do {
            try await body()
            return true
        } catch let err as RPCError {
            self.clientLogs.append(level: "error", message: "rpc \(err.code): \(err.message)")
            self.errorMessage = localizedRPCErrorMessage(err)
            self.retryAction = retry
            return false
        } catch {
            self.clientLogs.append(level: "error", message: error.localizedDescription)
            self.errorMessage = error.localizedDescription
            self.retryAction = retry
            return false
        }
    }

    public func tailLogs(afterSeq: UInt64 = 0, limit: Int = 200) async -> LogsResult? {
        try? await transport.tailLogs(afterSeq: afterSeq, limit: limit)
    }

    public func clearAllLogs() async {
        clientLogs.clear()
        _ = try? await transport.clearLogs()
    }

    public func setCoreLogLevel(_ level: String) async -> String? {
        do {
            let res = try await transport.setLogLevel(level)
            clientLogs.append(level: "info", message: "core log level set to \(res.logLevel)")
            return res.logLevel
        } catch {
            clientLogs.append(level: "warn", message: "setLogLevel(\(level)) failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func localizedRPCErrorMessage(_ err: RPCError) -> String {
        switch err.code {
        case "auth_canceled":
            return l10n.text(.adminAuthCanceled)
        case "auth_denied":
            return l10n.text(.adminAuthDenied)
        case "auth_timeout":
            return l10n.text(.adminAuthTimedOut)
        case "auth_non_interactive":
            return l10n.text(.adminAuthUnavailable)
        default:
            return err.localizedDescription
        }
    }
}
