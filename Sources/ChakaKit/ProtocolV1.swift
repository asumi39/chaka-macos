import Foundation

/// Canonical Swift models mirroring `chaka-core/protocol/v1` ("1.0").
public enum ProtocolV1 {
    public static let version = "1.0"
}

public enum TrayState: String, Codable, Sendable {
    case off
    case proxy
    case proxyTailnet = "proxy_tailnet"
}

public enum ProxyMode: String, Codable, Sendable {
    case rule
    case global
}

public enum TunnelMode: String, Codable, Sendable {
    case systemProxy = "system_proxy"
    case tun
}

public enum TailnetDriver: String, Codable, Sendable {
    case embedded
    case system
}

public struct Quota: Codable, Sendable {
    public let uploadBytes: Int64
    public let downloadBytes: Int64
    public let totalBytes: Int64
    public let expireUnix: Int64

    public var usedBytes: Int64 { uploadBytes + downloadBytes }
}

public struct AccountInfo: Codable, Sendable {
    public let bound: Bool
    public let baseUrl: String?
    public let title: String?
    public let updateIntervalSecs: Int?
    public let lastRefreshUnix: Int64?
    public let quota: Quota
}

public struct NodeItem: Codable, Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let delayMs: Int?
}

public struct NodeGroup: Codable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let nodes: [NodeItem]
}

public struct TailnetProfile: Codable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let driver: TailnetDriver
    public let hostname: String?
    public let controlUrl: String?
    public let acceptRoutes: Bool
    public let exitNode: String?
    public let ips: [String]?
    public let active: Bool
    public let status: String?
}

public struct StateSnapshot: Codable, Sendable {
    public let connected: Bool
    public let trayState: TrayState
    public let mode: ProxyMode
    public let tunnelMode: TunnelMode
    public let selectedNode: String
    public let account: AccountInfo
    public let groups: [NodeGroup]
    public let tailnets: [TailnetProfile]
    public let activeTailnetId: String?
    public let systemTailscaleAvailable: Bool
    public let lastError: String?
    public let updatedAtUnix: Int64
}

public struct RPCRequest<P: Encodable>: Encodable {
    public let id: String
    public let version: String
    public let method: String
    public let params: P?

    public init(id: String = UUID().uuidString, method: String, params: P? = nil) {
        self.id = id
        self.version = ProtocolV1.version
        self.method = method
        self.params = params
    }
}

public struct RPCError: Codable, Error, Sendable {
    public let code: String
    public let message: String
}

public struct RPCResponse<R: Decodable>: Decodable {
    public let id: String
    public let version: String
    public let result: R?
    public let error: RPCError?
}
