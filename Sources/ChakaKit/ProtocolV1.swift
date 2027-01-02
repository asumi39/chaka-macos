import Foundation

/// Canonical Swift models mirroring `chaka-core/protocol/v1` ("1.0").
public enum ProtocolV1 {
    public static let version = "1.0"
    public static let defaultProxyGroup = "PROXY"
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

public enum SettingsTabID: String, CaseIterable, Identifiable, Sendable {
    case general
    case network
    case updates
    case account

    public var id: String { rawValue }
}

public enum UpdateStatus: String, Codable, Sendable {
    case unconfigured
    case upToDate = "up_to_date"
    case updateAvailable = "update_available"
    case updateRequired = "update_required"
    case error
}

public struct UpdateInfo: Codable, Sendable, Equatable {
    public let status: UpdateStatus
    public let currentVersion: String
    public let latestVersion: String?
    public let minVersion: String?
    public let downloadUrl: String?
    public let notesUrl: String?
    public let releaseNotes: String?
    public let sha256: String?
    public let feedUrl: String?
    public let source: String?
    public let autoCheck: Bool
    public let checkedAtUnix: Int64?
    public let error: String?

    public var actionURL: URL? {
        for raw in [downloadUrl, notesUrl] {
            if let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
               !s.isEmpty,
               let url = URL(string: s),
               let scheme = url.scheme?.lowercased(),
               scheme == "https" || scheme == "http" {
                return url
            }
        }
        return nil
    }

    public var displayLatestVersion: String {
        Self.normalizeVersionLabel(latestVersion ?? "")
    }

    public var displayMinVersion: String {
        Self.normalizeVersionLabel(minVersion ?? "")
    }

    private static func normalizeVersionLabel(_ raw: String) -> String {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "" }
        return s.hasPrefix("v") || s.hasPrefix("V") ? s : "v\(s)"
    }
}

public struct EmptyParams: Encodable, Sendable {
    public init() {}
}

public struct VersionInfo: Codable, Sendable, Equatable {
    public let coreVersion: String
    public let protocolVersion: String
    public let minMihomoVersion: String
    public let kernelMode: String
    public let binarySha256: String?
    public let pid: Int?
}

public enum HelperStatus: String, Codable, Sendable {
    case notInstalled = "not_installed"
    case ready
    case outdated
    case incompatible
    case legacy
}

public struct HelperInfo: Codable, Sendable, Equatable {
    public let status: HelperStatus
    public let installed: Bool
    public let upToDate: Bool
    public let legacyDetected: Bool?
    public let helperVersion: String?
    public let mihomoVersion: String?
    public let expectedMihomo: String?
    public let binarySha256: String?
    public let expectedSha256: String?

    public var needsUpgrade: Bool {
        status == .outdated || status == .incompatible || status == .legacy
    }
}

public struct OKResult: Codable, Sendable, Equatable {
    public let ok: Bool
}

public struct DailyTrafficPoint: Codable, Sendable, Equatable, Identifiable {
    public var id: String { day }
    public let day: String
    public let uploadBytes: Int64
    public let downloadBytes: Int64
    public var totalBytes: Int64 { uploadBytes + downloadBytes }
}

public struct Quota: Codable, Sendable, Equatable {
    public let uploadBytes: Int64
    public let downloadBytes: Int64
    public let totalBytes: Int64
    public let expireUnix: Int64

    public var usedBytes: Int64 { uploadBytes + downloadBytes }
    public var isUnlimited: Bool { totalBytes <= 0 }
    public var isOverQuota: Bool { !isUnlimited && usedBytes > totalBytes }

    public var fraction: Double {
        guard !isUnlimited else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
    }

    public var usedLabel: String { ByteFormat.human(usedBytes) }
    public var totalLabel: String { isUnlimited ? "Unlimited" : ByteFormat.human(totalBytes) }
    public var remainingLabel: String { ByteFormat.human(max(0, totalBytes - usedBytes)) }
    public var percentLabel: String {
        guard !isUnlimited else { return "" }
        return "\(Int((fraction * 100).rounded()))%"
    }

    public var expiryDate: Date? {
        expireUnix > 0 ? Date(timeIntervalSince1970: TimeInterval(expireUnix)) : nil
    }
}

public struct AccountInfo: Codable, Sendable, Equatable {
    public let bound: Bool
    public let code: String?
    public let expiresAt: String?
    public let baseUrl: String?
    public let service: String?
    public let portalUrl: String?
    public let delayTestUrl: String?
    public let title: String?
    public let configEtag: String?
    public let updateIntervalSecs: Int?
    public let lastRefreshUnix: Int64?
    public let quota: Quota
    public let dailyTraffic: [DailyTrafficPoint]?

    public var displayName: String {
        if let code, !code.isEmpty { return code }
        return "Chaka"
    }

    public var serviceHost: String? {
        if let service = service?.trimmingCharacters(in: .whitespacesAndNewlines), !service.isEmpty {
            return service
        }
        guard let raw = baseUrl, let host = URL(string: raw)?.host, !host.isEmpty else { return nil }
        return host
    }
}

public struct NodeItem: Codable, Identifiable, Sendable, Equatable {
    public var id: String { name }
    public let name: String
    public let title: String?
    public let subtitle: String?
    public let region: String?
    public let regionFlag: String?
    public let tier: String?
    public let `protocol`: String?
    public let encrypted: Bool?
    public let delayMs: Int?

    public var displayTitle: String {
        if let title, !title.isEmpty { return title }
        return name
    }

    public var displaySubtitle: String {
        subtitle ?? ""
    }

    public var flag: String {
        regionFlag ?? ""
    }

    public var isEncrypted: Bool {
        encrypted ?? false
    }

    /// Subtitle with duplicate encryption markers stripped so the row shows encryption once.
    public var cleanSubtitle: String {
        var s = displaySubtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return "" }
        if isEncrypted {
            let markers = [" · PQC", " • PQC", " - PQC", " PQC"]
            for m in markers where s.hasSuffix(m) {
                s = String(s.dropLast(m.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if s.uppercased() == "PQC" {
                return ""
            }
        }
        return s
    }

    public var isoRegionCode: String {
        if let r = region?.trimmingCharacters(in: .whitespacesAndNewlines), !r.isEmpty {
            return r.uppercased()
        }
        if tier?.lowercased() == "cdn" { return "CF" }
        return ""
    }

    /// Short inline cue for compact single-line rows (only shown when it adds differentiation).
    public var compactTag: String? {
        if tier?.lowercased() == "cdn" { return "Relay" }
        if tier?.lowercased() == "residential" || tier?.lowercased() == "resi" { return "Residential" }
        return nil
    }
}

public struct NodeGroup: Codable, Identifiable, Sendable, Equatable {
    public let id: String
    public let label: String
    public let nodes: [NodeItem]
}

public struct TailnetProfile: Codable, Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let driver: TailnetDriver
    public let hostname: String?
    public let controlUrl: String?
    public let acceptRoutes: Bool
    public let exitNode: String?
    public let exitNodeAllowLanAccess: Bool?
    public let subnetRoutes: [String]?
    public let ips: [String]?
    public let active: Bool
    public let authUrl: String?
    public let status: String?
    public let error: String?
}

public struct AnnouncementInfo: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String?
    public let url: String
    public let dismissible: Bool
    public let once: Bool
    public let width: Int?
    public let height: Int?
    public let expiresAt: String?

    public var validURL: URL? {
        let s = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, let u = URL(string: s), let scheme = u.scheme?.lowercased(), u.host?.isEmpty == false else {
            return nil
        }
        if scheme == "https" {
            return u
        }
        return nil
    }

    public var resolvedWidth: CGFloat {
        let raw = width ?? 460
        return CGFloat(min(720, max(360, raw)))
    }

    public var resolvedHeight: CGFloat {
        let raw = height ?? 540
        return CGFloat(min(760, max(340, raw)))
    }

    public var isExpired: Bool {
        guard let raw = expiresAt?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return false
        }
        if let d = ISO8601DateFormatter().date(from: raw) {
            return d < Date()
        }
        let dayFmt = DateFormatter()
        dayFmt.locale = Locale(identifier: "en_US_POSIX")
        dayFmt.timeZone = TimeZone(secondsFromGMT: 0)
        dayFmt.dateFormat = "yyyy-MM-dd"
        if let d = dayFmt.date(from: raw) {
            return d.addingTimeInterval(23 * 3600 + 59 * 60 + 59) < Date()
        }
        return false
    }
}

public struct StateSnapshot: Codable, Sendable, Equatable {
    public let connected: Bool
    public let trayState: TrayState
    public let mode: ProxyMode
    public let tunnelMode: TunnelMode
    public let tunPrivileged: Bool?
    public let selectedNode: String
    public let account: AccountInfo
    public let groups: [NodeGroup]
    public let tailnets: [TailnetProfile]
    public let activeTailnetId: String?
    public let systemTailscaleAvailable: Bool
    public let update: UpdateInfo?
    public let announcement: AnnouncementInfo?
    public let helper: HelperInfo?
    public let lastError: String?
    public let updatedAtUnix: Int64

    public var isTunPrivileged: Bool { tunPrivileged ?? false }

    public var activeTailnet: TailnetProfile? {
        guard let id = activeTailnetId else { return nil }
        return tailnets.first { $0.id == id }
    }

    public var selectedNodeItem: NodeItem? {
        for group in groups {
            if let hit = group.nodes.first(where: { $0.name == selectedNode }) {
                return hit
            }
        }
        return nil
    }

    /// Compares all UI-relevant fields while ignoring `updatedAtUnix` heartbeat ticks
    /// so background polling avoids redundant SwiftUI view invalidations.
    public func isSemanticallyEqual(to other: StateSnapshot) -> Bool {
        connected == other.connected
            && trayState == other.trayState
            && mode == other.mode
            && tunnelMode == other.tunnelMode
            && tunPrivileged == other.tunPrivileged
            && selectedNode == other.selectedNode
            && account == other.account
            && groups == other.groups
            && tailnets == other.tailnets
            && activeTailnetId == other.activeTailnetId
            && systemTailscaleAvailable == other.systemTailscaleAvailable
            && update == other.update
            && announcement == other.announcement
            && helper == other.helper
            && lastError == other.lastError
    }
}

// MARK: - Request / Response payloads

public struct BindAccountParams: Encodable, Sendable {
    public let input: String
    public init(input: String) { self.input = input }
}

public struct SetModeParams: Encodable, Sendable {
    public let mode: ProxyMode?
    public let tunnelMode: TunnelMode?
    public init(mode: ProxyMode? = nil, tunnelMode: TunnelMode? = nil) {
        self.mode = mode
        self.tunnelMode = tunnelMode
    }
}

public struct SelectNodeParams: Encodable, Sendable {
    public let group: String
    public let node: String
    public init(group: String = ProtocolV1.defaultProxyGroup, node: String) {
        self.group = group
        self.node = node
    }
}

public struct TestDelaysParams: Encodable, Sendable {
    public let url: String?
    public let nodes: [String]?
    public init(url: String? = nil, nodes: [String]? = nil) {
        self.url = url
        self.nodes = nodes
    }
}

public struct DelayReport: Codable, Sendable {
    public let delays: [String: Int]
}

public struct TailnetListResult: Codable, Sendable {
    public let systemAvailable: Bool
    public let activeId: String?
    public let profiles: [TailnetProfile]
}

public struct StartTailnetLoginParams: Encodable, Sendable {
    public let name: String?
    public let hostname: String?
    public let acceptRoutes: Bool
    public let exitNode: String?
    public let exitNodeAllowLanAccess: Bool
    public let subnetRoutes: [String]?

    public init(
        name: String? = nil,
        hostname: String? = nil,
        acceptRoutes: Bool = true,
        exitNode: String? = nil,
        exitNodeAllowLanAccess: Bool = false,
        subnetRoutes: [String]? = nil
    ) {
        self.name = name
        self.hostname = hostname
        self.acceptRoutes = acceptRoutes
        self.exitNode = exitNode
        self.exitNodeAllowLanAccess = exitNodeAllowLanAccess
        self.subnetRoutes = subnetRoutes
    }
}

public struct AddEmbeddedTailnetParams: Encodable, Sendable {
    public let name: String
    public let hostname: String?
    public let authKey: String?
    public let controlUrl: String?
    public let acceptRoutes: Bool
    public let exitNode: String?
    public let exitNodeAllowLanAccess: Bool
    public let subnetRoutes: [String]?

    public init(
        name: String,
        hostname: String? = nil,
        authKey: String? = nil,
        controlUrl: String? = nil,
        acceptRoutes: Bool = true,
        exitNode: String? = nil,
        exitNodeAllowLanAccess: Bool = false,
        subnetRoutes: [String]? = nil
    ) {
        self.name = name
        self.hostname = hostname
        self.authKey = authKey
        self.controlUrl = controlUrl
        self.acceptRoutes = acceptRoutes
        self.exitNode = exitNode
        self.exitNodeAllowLanAccess = exitNodeAllowLanAccess
        self.subnetRoutes = subnetRoutes
    }
}

public struct TailnetIDParams: Encodable, Sendable {
    public let id: String
    public init(id: String) { self.id = id }
}

public struct CheckUpdateParams: Encodable, Sendable {
    public let currentVersion: String?
    public let platform: String?
    public let force: Bool

    public init(
        currentVersion: String? = nil,
        platform: String? = nil,
        force: Bool = false
    ) {
        self.currentVersion = currentVersion
        self.platform = platform
        self.force = force
    }
}

public struct SetUpdateConfigParams: Encodable, Sendable {
    public let autoCheck: Bool?

    public init(autoCheck: Bool? = nil) {
        self.autoCheck = autoCheck
    }
}

public struct DiagResult: Codable, Sendable, Equatable {
    public let ok: Bool
    public let rttMs: Int64
    public let clientIp: String?
    public let ipFamily: String?
    public let geo: String?
    public let isExitIp: Bool
    public let serverTimeIso: String?
    public let errorMessage: String?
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

public struct RPCError: Codable, Error, LocalizedError, Sendable {
    public let code: String
    public let message: String

    public init(code: String, message: String) {
        self.code = code
        self.message = message
    }

    public var errorDescription: String? { message }
}

public struct RPCResponse<R: Decodable>: Decodable {
    public let id: String
    public let version: String
    public let result: R?
    public let error: RPCError?
}

public enum ByteFormat {
    public static func human(_ bytes: Int64) -> String {
        let value = Double(max(0, bytes))
        let units = ["B", "KB", "MB", "GB", "TB"]
        var scaled = value
        var idx = 0
        while scaled >= 1024 && idx < units.count - 1 {
            scaled /= 1024
            idx += 1
        }
        return idx == 0 ? "\(Int(scaled)) B" : String(format: "%.1f %@", scaled, units[idx])
    }
}

public struct LogEntry: Codable, Identifiable, Sendable, Equatable {
    public let seq: UInt64
    public let time: String
    public let level: String
    public let source: String
    public let message: String

    public var id: String { "\(source)-\(seq)-\(time)" }

    public init(seq: UInt64, time: String, level: String, source: String, message: String) {
        self.seq = seq
        self.time = time
        self.level = level
        self.source = source
        self.message = message
    }
}

public struct LogsTailParams: Encodable, Sendable {
    public let afterSeq: UInt64?
    public let limit: Int?
    public let level: String?
    public let source: String?

    public init(afterSeq: UInt64? = nil, limit: Int? = nil, level: String? = nil, source: String? = nil) {
        self.afterSeq = afterSeq
        self.limit = limit
        self.level = level
        self.source = source
    }
}

public struct LogsSetLevelParams: Encodable, Sendable {
    public let level: String
    public init(level: String) { self.level = level }
}

public struct LogLevelResult: Decodable, Sendable {
    public let logLevel: String
}

public struct RuntimeStats: Codable, Sendable, Equatable {
    public let coreVersion: String
    public let goos: String
    public let goarch: String
    public let pid: Int
    public let uptimeSeconds: Int64
    public let heapAllocBytes: Int64
    public let heapSysBytes: Int64
    public let numGC: Int64
    public let goroutines: Int64
    public let gomaxprocs: Int64
    public let uploadBytes: Int64
    public let downloadBytes: Int64
    public let connections: Int64
    public let mobileMode: Bool
}

public struct LogsResult: Codable, Sendable, Equatable {
    public let entries: [LogEntry]?
    public let nextSeq: UInt64
    public let dropped: UInt64?
    public let logLevel: String
    public let stats: RuntimeStats?
}
