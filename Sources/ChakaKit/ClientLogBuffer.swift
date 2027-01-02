import Foundation

/// Bounded, thread-safe in-memory ring buffer for client-side diagnostic logs.
public final class ClientLogBuffer: @unchecked Sendable {
    private static let seqNamespaceBase: UInt64 = 1_000_000_000
    private static let maxMessageBytes = 1024

    private let capacity: Int
    private let lock = NSLock()
    private var entries: [LogEntry] = []
    private var seq: UInt64 = 0

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    public init(capacity: Int = 300) {
        self.capacity = max(1, capacity)
    }

    public func append(level: String = "info", message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let clipped = Self.truncateUTF8(trimmed, maxBytes: Self.maxMessageBytes)
        let normLevel = Self.normalizeLevel(level)
        let ts = Self.isoFormatter.string(from: Date())

        lock.lock()
        seq &+= 1
        let entry = LogEntry(
            seq: Self.seqNamespaceBase &+ seq,
            time: ts,
            level: normLevel,
            source: "client",
            message: clipped
        )
        entries.append(entry)
        if entries.count > capacity {
            entries.removeFirst(entries.count - capacity)
        }
        lock.unlock()
    }

    public func snapshot() -> [LogEntry] {
        lock.lock()
        let copy = entries
        lock.unlock()
        return copy
    }

    public func clear() {
        lock.lock()
        entries.removeAll(keepingCapacity: true)
        lock.unlock()
    }

    private static func normalizeLevel(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "debug": return "debug"
        case "warn", "warning": return "warn"
        case "error", "err": return "error"
        default: return "info"
        }
    }

    private static func truncateUTF8(_ s: String, maxBytes: Int) -> String {
        if s.utf8.count <= maxBytes { return s }
        let prefix = s.utf8.prefix(max(0, maxBytes - 3))
        return String(decoding: prefix, as: UTF8.self) + "..."
    }
}
