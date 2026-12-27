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
    func fetchState() async throws -> StateSnapshot {
        try await call(method: "state.get", params: Optional<[String: String]>.none)
    }

    func connect() async throws -> StateSnapshot {
        try await call(method: "proxy.connect", params: Optional<[String: String]>.none)
    }

    func disconnect() async throws -> StateSnapshot {
        try await call(method: "proxy.disconnect", params: Optional<[String: String]>.none)
    }

    func switchTailnet(id: String) async throws -> StateSnapshot {
        try await call(method: "tailnet.switch", params: ["id": id])
    }

    func disconnectTailnet() async throws -> StateSnapshot {
        try await call(method: "tailnet.disconnect", params: Optional<[String: String]>.none)
    }
}

/// Phase 1 Unix domain socket transport skeleton talking to `chaka-daemon`.
public actor DaemonSocketTransport: CoreTransport {
    public let socketPath: String

    public init(socketPath: String = "/tmp/chaka.sock") {
        self.socketPath = socketPath
    }

    public func call<P: Encodable & Sendable, R: Decodable & Sendable>(
        method: String,
        params: P?
    ) async throws -> R {
        throw RPCError(
            code: "not_implemented",
            message: "Unix socket transport wiring lands in M1 (socket: \(socketPath), method: \(method))"
        )
    }
}
