import Darwin
import Foundation

/// Abstraction separating SwiftUI views from the underlying Chaka core host.
///
/// Phase 1 (no paid Developer ID required): `DaemonSocketTransport` over Unix socket.
/// Phase 2 (future Developer ID): `NetworkExtensionTransport` via `NEPacketTunnelProvider`.
public protocol CoreTransport: Sendable {
    func call<P: Encodable & Sendable, R: Decodable & Sendable>(
        method: String,
        params: P?
    ) async throws -> R
}

public extension CoreTransport {
    func version() async throws -> VersionInfo {
        try await call(method: "core.version", params: EmptyParams?.none)
    }

    func shutdownDaemon() async throws -> OKResult {
        try await call(method: "core.shutdown", params: EmptyParams?.none)
    }

    func fetchState() async throws -> StateSnapshot {
        try await call(method: "state.get", params: EmptyParams?.none)
    }

    func bindAccount(input: String) async throws -> StateSnapshot {
        try await call(method: "account.bind", params: BindAccountParams(input: input))
    }

    func refreshAccount() async throws -> StateSnapshot {
        try await call(method: "account.refresh", params: EmptyParams?.none)
    }

    func unbindAccount() async throws -> StateSnapshot {
        try await call(method: "account.unbind", params: EmptyParams?.none)
    }

    func connect() async throws -> StateSnapshot {
        try await call(method: "proxy.connect", params: EmptyParams?.none)
    }

    func disconnect() async throws -> StateSnapshot {
        try await call(method: "proxy.disconnect", params: EmptyParams?.none)
    }

    func setMode(mode: ProxyMode? = nil, tunnelMode: TunnelMode? = nil) async throws -> StateSnapshot {
        try await call(method: "proxy.setMode", params: SetModeParams(mode: mode, tunnelMode: tunnelMode))
    }

    func selectNode(_ node: String, group: String = ProtocolV1.defaultProxyGroup) async throws -> StateSnapshot {
        try await call(method: "proxy.selectNode", params: SelectNodeParams(group: group, node: node))
    }

    func testDelays(nodes: [String]? = nil) async throws -> DelayReport {
        try await call(method: "proxy.testDelays", params: TestDelaysParams(nodes: nodes))
    }

    func reconcileNetwork() async throws -> StateSnapshot {
        try await call(method: "network.reconcile", params: EmptyParams?.none)
    }

    func listTailnets() async throws -> TailnetListResult {
        try await call(method: "tailnet.list", params: EmptyParams?.none)
    }

    func addEmbeddedTailnet(_ params: AddEmbeddedTailnetParams) async throws -> TailnetProfile {
        try await call(method: "tailnet.addEmbedded", params: params)
    }

    func startTailnetLogin(_ params: StartTailnetLoginParams) async throws -> TailnetProfile {
        try await call(method: "tailnet.startLogin", params: params)
    }

    func cancelTailnetLogin(id: String) async throws -> StateSnapshot {
        try await call(method: "tailnet.cancelLogin", params: TailnetIDParams(id: id))
    }

    func removeTailnet(id: String) async throws -> TailnetListResult {
        try await call(method: "tailnet.remove", params: TailnetIDParams(id: id))
    }

    func switchTailnet(id: String) async throws -> StateSnapshot {
        try await call(method: "tailnet.switch", params: TailnetIDParams(id: id))
    }

    func disconnectTailnet() async throws -> StateSnapshot {
        try await call(method: "tailnet.disconnect", params: EmptyParams?.none)
    }

    func runDiag() async throws -> DiagResult {
        try await call(method: "diag.run", params: EmptyParams?.none)
    }

    func checkUpdate(_ params: CheckUpdateParams) async throws -> UpdateInfo {
        try await call(method: "update.check", params: params)
    }

    func setUpdateConfig(_ params: SetUpdateConfigParams) async throws -> UpdateInfo {
        try await call(method: "update.setConfig", params: params)
    }

    func tailLogs(afterSeq: UInt64 = 0, limit: Int = 200, level: String? = nil, source: String? = nil) async throws -> LogsResult {
        try await call(method: "logs.tail", params: LogsTailParams(afterSeq: afterSeq, limit: limit, level: level, source: source))
    }

    func clearLogs() async throws -> OKResult {
        try await call(method: "logs.clear", params: EmptyParams?.none)
    }

    func setLogLevel(_ level: String) async throws -> LogLevelResult {
        try await call(method: "logs.setLevel", params: LogsSetLevelParams(level: level))
    }
}

/// Phase 1 POSIX Unix domain socket JSON-RPC v1 transport talking to `chaka-daemon`.
public final class DaemonSocketTransport: CoreTransport, @unchecked Sendable {
    private static let maxResponseBytes = 8 * 1024 * 1024

    private let pathLock = NSLock()
    private var _socketPath: String
    public let timeoutSeconds: Int

    public var socketPath: String {
        pathLock.withLock { _socketPath }
    }

    public func setSocketPath(_ newPath: String) {
        pathLock.withLock { _socketPath = newPath }
    }

    public init(socketPath: String = DaemonPaths.socketPath, timeoutSeconds: Int = 20) {
        self._socketPath = socketPath
        self.timeoutSeconds = timeoutSeconds
    }

    /// Synchronously requests `core.shutdown` over the Unix socket so quitting
    /// Chaka waits for TUN, system proxy, and DNS cleanup even for a reused daemon.
    /// Returns true only when the daemon replied with a non-error JSON-RPC response.
    @discardableResult
    public static func sendShutdownSync(socketPath: String, timeoutSeconds: Int = 12) -> Bool {
        sendRawMethodSync(socketPath: socketPath, id: "shutdown", method: "core.shutdown", timeoutSeconds: timeoutSeconds)
    }

    /// Synchronously asks the privileged `chaka-kernel-helper` daemon to stop any active
    /// TUN session as a direct failsafe when `chaka-daemon` timed out or exited uncleanly.
    @discardableResult
    public static func sendKernelStopSync(
        socketPath: String = DaemonPaths.kernelHelperSocketPath,
        timeoutSeconds: Int = 5
    ) -> Bool {
        sendRawMethodSync(socketPath: socketPath, id: "cleanup", method: "kernel.stop", timeoutSeconds: timeoutSeconds)
    }

    private static func sendRawMethodSync(socketPath: String, id: String, method: String, timeoutSeconds: Int) -> Bool {
        guard let payload = try? JSONEncoder().encode(RPCRequest(id: id, method: method, params: EmptyParams?.none)),
              let respData = try? performRoundTrip(socketPath: socketPath, payload: payload, timeoutSeconds: max(1, timeoutSeconds)),
              let resp = try? JSONDecoder().decode(RPCResponse<OKResult>.self, from: respData),
              resp.error == nil else {
            return false
        }
        return true
    }

    public func call<P: Encodable & Sendable, R: Decodable & Sendable>(
        method: String,
        params: P?
    ) async throws -> R {
        let reqData = try JSONEncoder().encode(RPCRequest(method: method, params: params))
        let path = self.socketPath
        let timeout = self.timeoutSeconds

        let respData = try await Task.detached(priority: .userInitiated) {
            try Self.performRoundTrip(socketPath: path, payload: reqData, timeoutSeconds: timeout)
        }.value

        let resp = try JSONDecoder().decode(RPCResponse<R>.self, from: respData)
        if let err = resp.error {
            throw err
        }
        guard let result = resp.result else {
            throw RPCError(code: "empty_result", message: "Daemon returned an empty result for \(method)")
        }
        return result
    }

    private static func performRoundTrip(socketPath: String, payload: Data, timeoutSeconds: Int) throws -> Data {
        let pathBytes = Array(socketPath.utf8)
        var addr = sockaddr_un()
        let maxPathLen = MemoryLayout.size(ofValue: addr.sun_path) - 1
        guard pathBytes.count <= maxPathLen else {
            throw RPCError(code: "socket_path_too_long", message: "Unix socket path exceeds \(maxPathLen) bytes")
        }

        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw RPCError(code: "socket_error", message: "socket() failed: \(posixError())")
        }
        defer { Darwin.close(fd) }

        // Prevent SIGPIPE from crashing the GUI process if the daemon closes mid-write.
        var noSigPipe: Int32 = 1
        _ = Darwin.setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var tv = timeval(tv_sec: timeoutSeconds, tv_usec: 0)
        _ = withUnsafePointer(to: &tv) { ptr in
            Darwin.setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, ptr, socklen_t(MemoryLayout<timeval>.size))
        }
        _ = withUnsafePointer(to: &tv) { ptr in
            Darwin.setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, ptr, socklen_t(MemoryLayout<timeval>.size))
        }

        addr.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            raw.initializeMemory(as: UInt8.self, repeating: 0)
            for (i, byte) in pathBytes.enumerated() {
                raw[i] = byte
            }
        }

        let addrLen = socklen_t(MemoryLayout<sockaddr_un>.size)
        var connected: Int32 = -1
        while true {
            connected = withUnsafePointer(to: &addr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    Darwin.connect(fd, sa, addrLen)
                }
            }
            if connected == -1 && errno == EINTR {
                continue
            }
            break
        }
        guard connected == 0 else {
            throw RPCError(code: "connect_failed", message: "Cannot reach chaka-daemon at \(socketPath): \(posixError())")
        }

        var line = payload
        line.append(0x0A) // newline delimiter
        try line.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var written = 0
            while written < raw.count {
                let n = Darwin.write(fd, base.advanced(by: written), raw.count - written)
                if n < 0 && errno == EINTR {
                    continue
                }
                if n <= 0 {
                    throw RPCError(code: "write_failed", message: "write() failed: \(posixError())")
                }
                written += n
            }
        }

        var response = Data()
        var buf = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = Darwin.read(fd, &buf, buf.count)
            if n < 0 {
                if errno == EINTR {
                    continue
                }
                throw RPCError(code: "read_failed", message: "read() failed: \(posixError())")
            }
            if n == 0 {
                break
            }
            if let nl = buf[0..<n].firstIndex(of: 0x0A) {
                response.append(contentsOf: buf[0..<nl])
                break
            }
            response.append(contentsOf: buf[0..<n])
            if response.count > maxResponseBytes {
                throw RPCError(code: "response_too_large", message: "Daemon response exceeded 8 MiB limit")
            }
        }
        guard !response.isEmpty else {
            throw RPCError(code: "empty_response", message: "chaka-daemon closed the connection without responding")
        }
        return response
    }

    private static func posixError() -> String {
        String(cString: Darwin.strerror(errno))
    }
}
