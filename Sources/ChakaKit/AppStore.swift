import Foundation
import Observation

/// Centralized observable store shared 1:1 by the Main Window and Menu Bar Popover.
@MainActor
@Observable
public final class AppStore {
    public var state: StateSnapshot?
    public var versionInfo: VersionInfo?
    public var delays: [String: Int] = [:]
    public var isBootstrapping = false
    public var isBusy = false
    public var isTestingDelays = false
    public var errorMessage: String?
    public var lastDiag: DiagResult?

    public let transport: any CoreTransport
    private let daemonManager: DaemonManager
    private var pollTask: Task<Void, Never>?

    public init(
        transport: any CoreTransport = DaemonSocketTransport(),
        daemonManager: DaemonManager = DaemonManager()
    ) {
        self.transport = transport
        self.daemonManager = daemonManager
    }

    public var trayState: TrayState { state?.trayState ?? .off }
    public var isConnected: Bool { state?.connected ?? false }
    public var isBound: Bool { state?.account.bound ?? false }

    public var statusTitle: String {
        if isBootstrapping { return "Connecting Core" }
        guard let s = state else { return "Offline" }
        if !s.connected { return "Disconnected" }
        if let ts = s.activeTailnet {
            return "Connected · \(ts.name)"
        }
        return "Connected"
    }

    public var statusSubtitle: String {
        guard let s = state else { return "Waiting for daemon" }
        if !s.connected {
            return s.selectedNodeItem.map { "Ready · \($0.displayTitle)" } ?? "Tap to connect"
        }
        if let item = s.selectedNodeItem {
            let prefix = item.flag.isEmpty ? "" : "\(item.flag) "
            let modeTag = s.tunnelMode == .tun ? "TUN" : "System Proxy"
            return "\(prefix)\(item.displayTitle) · \(modeTag)"
        }
        return s.selectedNode.isEmpty ? "Protected" : s.selectedNode
    }

    public func start() async {
        guard !isBootstrapping else { return }
        isBootstrapping = true
        errorMessage = nil
        defer { isBootstrapping = false }

        do {
            let stub = ProcessInfo.processInfo.environment["CHAKA_STUB"] == "1"
            let socketTransport = transport as? DaemonSocketTransport
            let info = try await daemonManager.ensureRunning(transport: socketTransport, stub: stub)
            self.versionInfo = info
            self.state = try await transport.fetchState()
            startPolling()
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    public func shutdown() {
        pollTask?.cancel()
        pollTask = nil
        daemonManager.stopIfOwned()
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard let self else { return }
                await self.refreshStateSilently()
            }
        }
    }

    public func refreshStateSilently() async {
        if let snap = try? await transport.fetchState() {
            self.state = snap
        }
    }

    public func toggleConnection() async {
        await runAction {
            if self.isConnected {
                self.state = try await self.transport.disconnect()
            } else {
                self.state = try await self.transport.connect()
            }
        }
    }

    public func signIn(accessPass: String) async -> Bool {
        await bindAccount(accessPass)
    }

    public func bindAccount(_ input: String) async -> Bool {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return await runAction {
            self.state = try await self.transport.bindAccount(input: trimmed)
        }
    }

    public func refreshAccount() async {
        await runAction {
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
        await runAction {
            if tunnelMode == .tun && !(self.state?.isTunPrivileged ?? false) {
                guard let sockTransport = self.transport as? DaemonSocketTransport else {
                    throw RPCError(code: "tun_unavailable", message: "TUN elevation requires the desktop daemon transport")
                }
                let info = try await self.daemonManager.installPrivilegedService(transport: sockTransport)
                self.versionInfo = info
                self.state = try await self.transport.fetchState()
            }
            self.state = try await self.transport.setMode(tunnelMode: tunnelMode)
        }
    }

    public func installTUNService() async {
        await runAction {
            guard let sockTransport = self.transport as? DaemonSocketTransport else { return }
            let info = try await self.daemonManager.installPrivilegedService(transport: sockTransport)
            self.versionInfo = info
            self.state = try await self.transport.fetchState()
        }
    }

    public func uninstallTUNService() async {
        await runAction {
            guard let sockTransport = self.transport as? DaemonSocketTransport else { return }
            if self.state?.tunnelMode == .tun {
                self.state = try await self.transport.setMode(tunnelMode: .systemProxy)
            }
            try await self.daemonManager.uninstallPrivilegedService(transport: sockTransport)
            self.versionInfo = try await self.transport.version()
            self.state = try await self.transport.fetchState()
        }
    }

    public func selectNode(_ name: String) async {
        await runAction {
            self.state = try await self.transport.selectNode(name)
        }
    }

    public func testDelays() async {
        guard !isTestingDelays else { return }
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

    public func removeTailnet(id: String) async {
        await runAction {
            _ = try await self.transport.removeTailnet(id: id)
            self.state = try await self.transport.fetchState()
        }
    }

    public func switchTailnet(id: String?) async {
        await runAction {
            if let id {
                self.state = try await self.transport.switchTailnet(id: id)
            } else {
                self.state = try await self.transport.disconnectTailnet()
            }
        }
    }

    public func runDiag() async {
        await runAction {
            self.lastDiag = try await self.transport.runDiag()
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
    private func runAction(_ body: @escaping () async throws -> Void) async -> Bool {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            try await body()
            return true
        } catch {
            self.errorMessage = error.localizedDescription
            return false
        }
    }
}
