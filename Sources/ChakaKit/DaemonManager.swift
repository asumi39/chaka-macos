import CryptoKit
import Darwin
import Foundation
import ServiceManagement

/// Standard macOS runtime paths for Chaka (keeps socket path safely under AF_UNIX limit).
public enum DaemonPaths {
    public static let kernelHelperSocketPath = "/var/run/chaka-kernel.sock"
    public static let kernelHelperBinaryPath = "/Library/Application Support/Chaka/chaka-kernel-helper"
    public static var kernelHelperLabel: String { AppIdentity.kernelHelperLabel }
    public static var kernelHelperPlistName: String { AppIdentity.kernelHelperPlistName }
    public static let kernelHelperPlist = "/Library/LaunchDaemons/xyz.asumi.chaka.kernel.plist"

    // Legacy system LaunchDaemon paths (detected and migrated cleanly on upgrade).
    public static let legacyKernelHelperLabel = "xyz.asumi.chaka.kernel"
    public static let legacyKernelHelperPlist = "/Library/LaunchDaemons/xyz.asumi.chaka.kernel.plist"
    public static let legacySocketPath = "/var/run/chaka.sock"
    public static let legacyBinaryPath = "/Library/Application Support/Chaka/chaka-daemon"
    public static let legacyLabel = "xyz.asumi.chaka.daemon"
    public static let legacyPlist = "/Library/LaunchDaemons/xyz.asumi.chaka.daemon.plist"

    public static var dataDir: String {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent("Chaka", isDirectory: true).path
    }

    public static var logFileURL: URL {
        URL(fileURLWithPath: dataDir).appendingPathComponent("chaka-daemon.log")
    }

    public static var socketPath: String {
        let preferred = URL(fileURLWithPath: dataDir).appendingPathComponent("chaka.sock").path
        if preferred.utf8.count < 100 {
            return preferred
        }
        return "/tmp/chaka-\(Darwin.getuid()).sock"
    }
}

/// Manages the user-owned `chaka-daemon` control plane (always matching the bundled
/// binary SHA-256) and the decoupled privileged `chaka-kernel-helper` LaunchDaemon.
public final class DaemonManager: @unchecked Sendable {
    private static let maxLogBytes: UInt64 = 2 * 1024 * 1024

    private let lock = NSLock()
    private var process: Process?

    public init() {}

    public func findDaemonBinary() -> URL? {
        let fm = FileManager.default
        var candidates: [URL] = []

        if let envPath = ProcessInfo.processInfo.environment["CHAKA_DAEMON_PATH"], !envPath.isEmpty {
            candidates.append(URL(fileURLWithPath: envPath))
        }
        if let execURL = Bundle.main.executableURL {
            let dir = execURL.deletingLastPathComponent()
            candidates.append(dir.appendingPathComponent("chaka-daemon"))
            candidates.append(dir.appendingPathComponent("../../../../chaka-core/bin/chaka-daemon").standardizedFileURL)
        }
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
        candidates.append(cwd.appendingPathComponent("../chaka-core/bin/chaka-daemon").standardizedFileURL)
        candidates.append(URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("WorkSpace/chaka/chaka-core/bin/chaka-daemon"))

        for url in candidates where fm.isExecutableFile(atPath: url.path) {
            return url
        }
        return nil
    }

    /// Computes a streaming lowercase hex SHA-256 digest for the file at `url`.
    public static func sha256Hex(ofFile url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return nil
        }
        defer { try? handle.close() }
        var hasher = SHA256()
        let chunkSize = 1024 * 1024
        while true {
            let chunk = autoreleasepool {
                try? handle.read(upToCount: chunkSize)
            }
            guard let chunk, !chunk.isEmpty else {
                break
            }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Ensures the user-space control plane `chaka-daemon` is running and matches
    /// the bundled binary hash. Never attaches to the root helper socket as control plane.
    public func ensureRunning(
        transport: DaemonSocketTransport? = nil,
        socketPath: String = DaemonPaths.socketPath,
        dataDir: String = DaemonPaths.dataDir,
        stub: Bool = false
    ) async throws -> VersionInfo {
        transport?.setSocketPath(socketPath)
        let userTransport = DaemonSocketTransport(socketPath: socketPath, timeoutSeconds: 2)

        let binary = findDaemonBinary()
        let bundledSHA = stub ? nil : binary.flatMap(Self.sha256Hex(ofFile:))

        if let info = try? await userTransport.version() {
            if stub || bundledSHA == nil || info.binarySha256 == bundledSHA {
                return info
            }
            // Running user-space control plane is stale; restart cleanly with zero admin prompt.
            await stopStaleUserDaemon(transport: userTransport, pid: info.pid)
        }

        guard let binary else {
            throw RPCError(
                code: "daemon_missing",
                message: "Cannot find chaka-daemon binary. Build it via scripts/build-app.sh or set CHAKA_DAEMON_PATH."
            )
        }

        try FileManager.default.createDirectory(atPath: dataDir, withIntermediateDirectories: true)

        let proc = Process()
        proc.executableURL = binary
        var args = ["--socket", socketPath, "--data-dir", dataDir]
        if stub {
            args.append("--stub")
        } else {
            args.append(contentsOf: [
                "--kernel-helper-socket", DaemonPaths.kernelHelperSocketPath,
                "--legacy-socket", DaemonPaths.legacySocketPath,
                "--parent-pid", String(ProcessInfo.processInfo.processIdentifier),
            ])
        }
        proc.arguments = args

        // Bind stdout/stderr to a rotating log file instead of an unread Pipe()
        // so heavy mihomo logging can never fill the 64KB kernel pipe buffer and deadlock.
        let logURL = URL(fileURLWithPath: dataDir).appendingPathComponent("chaka-daemon.log")
        let logHandle = Self.openRotatingLog(at: logURL)
        if let logHandle {
            proc.standardOutput = logHandle
            proc.standardError = logHandle
        } else {
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
        }
        try proc.run()
        try? logHandle?.close()

        lock.withLock {
            self.process = proc
        }

        for _ in 0..<30 {
            try await Task.sleep(for: .milliseconds(100))
            if !proc.isRunning {
                let tail = Self.readLogTail(at: logURL)
                throw RPCError(
                    code: "daemon_exited",
                    message: tail.isEmpty ? "chaka-daemon exited during startup (status \(proc.terminationStatus))" : tail
                )
            }
            if let info = try? await userTransport.version() {
                return info
            }
        }

        throw RPCError(code: "daemon_timeout", message: "Timed out waiting for chaka-daemon socket at \(socketPath)")
    }

    private func stopStaleUserDaemon(transport: DaemonSocketTransport, pid: Int?) async {
        _ = try? await transport.shutdownDaemon()
        var exited = false
        for attempt in 0..<25 {
            try? await Task.sleep(for: .milliseconds(100))
            if (try? await transport.version()) == nil {
                exited = true
                break
            }
            if attempt == 10, let pid, pid > 0 {
                Darwin.kill(pid_t(pid), SIGTERM)
            }
        }
        if !exited, let pid, pid > 0 {
            Darwin.kill(pid_t(pid), SIGKILL)
            try? await Task.sleep(for: .milliseconds(150))
        }
    }

    public func findServiceHelperBinary() -> URL? {
        let fm = FileManager.default
        var candidates: [URL] = []

        if let envPath = ProcessInfo.processInfo.environment["CHAKA_SERVICE_HELPER_PATH"], !envPath.isEmpty {
            candidates.append(URL(fileURLWithPath: envPath))
        }
        if let execURL = Bundle.main.executableURL {
            let dir = execURL.deletingLastPathComponent()
            candidates.append(dir.appendingPathComponent("ChakaServiceHelper"))
        }
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
        candidates.append(cwd.appendingPathComponent(".build/release/ChakaServiceHelper"))
        candidates.append(cwd.appendingPathComponent(".build/debug/ChakaServiceHelper"))

        for url in candidates where fm.isExecutableFile(atPath: url.path) {
            return url
        }
        return nil
    }

    /// Outcome of installing or refreshing the privileged TUN kernel helper.
    public struct ServiceInstallOutcome: Sendable {
        public let snapshot: StateSnapshot?
        public let requiresApproval: Bool

        public init(snapshot: StateSnapshot?, requiresApproval: Bool) {
            self.snapshot = snapshot
            self.requiresApproval = requiresApproval
        }
    }

    public func preferredKernelHelperBackend() -> KernelHelperBackend {
        let hasPlist = FileManager.default.fileExists(atPath: AppIdentity.bundledKernelHelperPlistURL().path)
        let forceSM = ProcessInfo.processInfo.environment["CHAKA_FORCE_SMAPPSERVICE"] == "1"
        return AppIdentity.selectKernelHelperBackend(
            isDeveloperSigned: AppIdentity.isDeveloperSigned,
            hasBundledPlist: hasPlist,
            forceSMAppService: forceSM
        )
    }

    public func hasLegacyLaunchDaemonsOnDisk() -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: DaemonPaths.legacyKernelHelperPlist)
            || fm.fileExists(atPath: DaemonPaths.legacyPlist)
    }

    public func smAppServiceStatus() -> SMAppService.Status? {
        guard preferredKernelHelperBackend() == .smAppService else {
            return nil
        }
        return SMAppService.daemon(plistName: AppIdentity.kernelHelperPlistName).status
    }

    public func openSystemSettingsLoginItems() {
        SMAppService.openSystemSettingsLoginItems()
    }

    public static func isSMAppServiceApprovalError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == "SMAppServiceErrorDomain" && nsError.code == 1 {
            return true
        }
        let desc = nsError.localizedDescription.lowercased()
        return desc.contains("operation not permitted")
            || desc.contains("requires approval")
            || desc.contains("login items")
    }

    /// Installs or upgrades the minimal root `chaka-kernel-helper` daemon.
    /// Uses Apple's modern `SMAppService.daemon` on Developer ID signed bundles
    /// (migrating away any legacy `/Library/LaunchDaemons/*` plists automatically),
    /// and retains `ChakaServiceHelper` fallback strictly for ad-hoc/unsigned dev runs.
    public func installPrivilegedService(
        transport: DaemonSocketTransport,
        prompt: String? = nil,
        migrationPrompt: String? = nil
    ) async throws -> ServiceInstallOutcome {
        if preferredKernelHelperBackend() == .smAppService {
            if hasLegacyLaunchDaemonsOnDisk() {
                if let helperTool = findServiceHelperBinary() {
                    let removePrompt = migrationPrompt ?? prompt ?? "Chaka needs administrator permission to migrate its network routing service."
                    try await PrivilegedExecutor.runPrivilegedTool(
                        toolPath: helperTool.path,
                        arguments: [
                            "uninstall",
                            "--uid", String(Darwin.getuid()),
                            "--data-dir", DaemonPaths.dataDir,
                        ],
                        prompt: removePrompt
                    )
                }
            }

            let service = SMAppService.daemon(plistName: AppIdentity.kernelHelperPlistName)
            if service.status == .enabled {
                if let cur = try? await transport.fetchState(),
                   (cur.helper?.needsUpgrade == true) || !cur.isTunPrivileged {
                    try? await service.unregister()
                    try? await Task.sleep(for: .milliseconds(300))
                }
            }

            do {
                try service.register()
            } catch {
                if service.status == .requiresApproval || Self.isSMAppServiceApprovalError(error) {
                    await MainActor.run {
                        SMAppService.openSystemSettingsLoginItems()
                    }
                    return ServiceInstallOutcome(
                        snapshot: try? await transport.fetchState(),
                        requiresApproval: true
                    )
                }
                throw error
            }

            if service.status == .requiresApproval {
                await MainActor.run {
                    SMAppService.openSystemSettingsLoginItems()
                }
                return ServiceInstallOutcome(
                    snapshot: try? await transport.fetchState(),
                    requiresApproval: true
                )
            }

            // Poll comfortably past HybridKernel's 2s helper status cache TTL.
            for _ in 0..<45 {
                if service.status == .requiresApproval {
                    return ServiceInstallOutcome(
                        snapshot: try? await transport.fetchState(),
                        requiresApproval: true
                    )
                }
                if let snap = try? await transport.fetchState(),
                   snap.helper?.status == .ready,
                   snap.isTunPrivileged {
                    return ServiceInstallOutcome(snapshot: snap, requiresApproval: false)
                }
                try await Task.sleep(for: .milliseconds(150))
            }
            if let snap = try? await transport.fetchState(), snap.isTunPrivileged {
                return ServiceInstallOutcome(snapshot: snap, requiresApproval: false)
            }
            throw RPCError(
                code: "tun_service_timeout",
                message: "TUN kernel helper started but socket \(DaemonPaths.kernelHelperSocketPath) did not respond"
            )
        }

        // Legacy fallback for ad-hoc/unsigned development builds without SMAppService signing.
        guard let binary = findDaemonBinary() else {
            throw RPCError(code: "daemon_missing", message: "Cannot find chaka-daemon binary to install TUN kernel helper.")
        }
        guard let helperTool = findServiceHelperBinary() else {
            throw RPCError(
                code: "helper_installer_missing",
                message: "Cannot find ChakaServiceHelper binary in app bundle. Rebuild via scripts/build-app.sh."
            )
        }

        let fm = FileManager.default
        let expectedSHA = Self.sha256Hex(ofFile: binary)

        // Stage the daemon binary into a private temp directory so the root helper
        // never trips TCC prompts when Chaka.app is launched from ~/Downloads or ~/Desktop.
        let stageDir = fm.temporaryDirectory.appendingPathComponent("chaka-stage-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stageDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: stageDir) }
        let stagedBinary = stageDir.appendingPathComponent("chaka-daemon")
        try fm.copyItem(at: binary, to: stagedBinary)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: stagedBinary.path)

        var args = [
            "install",
            "--daemon", stagedBinary.path,
            "--uid", String(Darwin.getuid()),
            "--data-dir", DaemonPaths.dataDir,
        ]
        if let expectedSHA, !expectedSHA.isEmpty {
            args.append(contentsOf: ["--expected-sha256", expectedSHA])
        }

        let authPrompt = prompt ?? "Chaka needs administrator permission to install its network routing service."
        try await PrivilegedExecutor.runPrivilegedTool(
            toolPath: helperTool.path,
            arguments: args,
            prompt: authPrompt
        )

        // Poll comfortably past HybridKernel's 2s helper status cache TTL.
        for _ in 0..<45 {
            if let snap = try? await transport.fetchState(),
               snap.helper?.status == .ready,
               snap.isTunPrivileged {
                return ServiceInstallOutcome(snapshot: snap, requiresApproval: false)
            }
            try await Task.sleep(for: .milliseconds(150))
        }
        if let snap = try? await transport.fetchState(), snap.isTunPrivileged {
            return ServiceInstallOutcome(snapshot: snap, requiresApproval: false)
        }
        throw RPCError(
            code: "tun_service_timeout",
            message: "TUN kernel helper started but socket \(DaemonPaths.kernelHelperSocketPath) did not respond"
        )
    }

    /// Removes both the decoupled kernel helper (`SMAppService` when active)
    /// and any legacy monolithic or pre-`SMAppService` LaunchDaemons on disk.
    @discardableResult
    public func uninstallPrivilegedService(
        transport: DaemonSocketTransport,
        prompt: String? = nil
    ) async throws -> StateSnapshot {
        if preferredKernelHelperBackend() == .smAppService {
            let service = SMAppService.daemon(plistName: AppIdentity.kernelHelperPlistName)
            do {
                try await service.unregister()
            } catch {
                // Treat already-unregistered or missing services as cleanly removed.
                let status = service.status
                if status != .notRegistered && status != .notFound {
                    throw error
                }
            }

            if hasLegacyLaunchDaemonsOnDisk(), let helperTool = findServiceHelperBinary() {
                let authPrompt = prompt ?? "Chaka needs administrator permission to remove its network routing service."
                try await PrivilegedExecutor.runPrivilegedTool(
                    toolPath: helperTool.path,
                    arguments: [
                        "uninstall",
                        "--uid", String(Darwin.getuid()),
                        "--data-dir", DaemonPaths.dataDir,
                    ],
                    prompt: authPrompt
                )
            }
        } else {
            guard let helperTool = findServiceHelperBinary() else {
                throw RPCError(
                    code: "helper_installer_missing",
                    message: "Cannot find ChakaServiceHelper binary in app bundle. Rebuild via scripts/build-app.sh."
                )
            }

            let authPrompt = prompt ?? "Chaka needs administrator permission to remove its network routing service."
            try await PrivilegedExecutor.runPrivilegedTool(
                toolPath: helperTool.path,
                arguments: [
                    "uninstall",
                    "--uid", String(Darwin.getuid()),
                    "--data-dir", DaemonPaths.dataDir,
                ],
                prompt: authPrompt
            )
        }

        _ = try await ensureRunning(transport: transport, stub: false)

        // Poll past HybridKernel's 2s helper status cache TTL so UI reflects removal immediately.
        var lastSnap: StateSnapshot?
        for _ in 0..<30 {
            if let snap = try? await transport.fetchState() {
                lastSnap = snap
                if !(snap.helper?.installed ?? false) && !snap.isTunPrivileged {
                    return snap
                }
            }
            try await Task.sleep(for: .milliseconds(150))
        }
        if let lastSnap {
            return lastSnap
        }
        return try await transport.fetchState()
    }

    /// Synchronously asks `chaka-daemon` (owned or reused) to disconnect and exit,
    /// ensuring TUN, system proxy, and DNS caches are cleaned up before the app quits.
    /// Falls back to direct `kernel.stop`, `networksetup`, and `dscacheutil` cleanup
    /// if `core.shutdown` fails or times out.
    public func shutdownDaemonSync(socketPath: String = DaemonPaths.socketPath) {
        let clean = DaemonSocketTransport.sendShutdownSync(socketPath: socketPath, timeoutSeconds: 12)
        let proc = lock.withLock { () -> Process? in
            let p = self.process
            self.process = nil
            return p
        }
        if let proc, proc.isRunning {
            var exited = false
            for _ in 0..<40 {
                if !proc.isRunning {
                    exited = true
                    break
                }
                Thread.sleep(forTimeInterval: 0.05)
            }
            if !exited {
                proc.terminate()
                for _ in 0..<20 {
                    if !proc.isRunning { break }
                    Thread.sleep(forTimeInterval: 0.05)
                }
            }
        }
        if !clean {
            DaemonSocketTransport.sendKernelStopSync(socketPath: DaemonPaths.kernelHelperSocketPath, timeoutSeconds: 5)
            Self.clearResidualDarwinSystemProxy(port: 7893)
            Self.flushDarwinDNSCache()
        }
    }

    private static func clearResidualDarwinSystemProxy(port: Int) {
        guard let listOutput = runCommandSync("/usr/sbin/networksetup", ["-listallnetworkservices"], timeoutSeconds: 3) else {
            return
        }
        let portStr = String(port)
        let services = listOutput
            .split(separator: "\n")
            .enumerated()
            .compactMap { idx, raw -> String? in
                let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if line.isEmpty || (idx == 0 && line.hasPrefix("An asterisk")) || line.hasPrefix("*") {
                    return nil
                }
                return line
            }
        for svc in services {
            let flags = ["-getwebproxy", "-getsecurewebproxy", "-getsocksfirewallproxy"]
            let matchesChaka = flags.contains { flag in
                guard let info = runCommandSync("/usr/sbin/networksetup", [flag, svc], timeoutSeconds: 3) else {
                    return false
                }
                var enabled = false
                var server = ""
                var curPort = ""
                for rawLine in info.split(separator: "\n") {
                    let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                    if line.hasPrefix("Enabled:") {
                        enabled = line.dropFirst("Enabled:".count).trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "yes"
                    } else if line.hasPrefix("Server:") {
                        server = line.dropFirst("Server:".count).trimmingCharacters(in: .whitespacesAndNewlines)
                    } else if line.hasPrefix("Port:") {
                        curPort = line.dropFirst("Port:".count).trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
                return enabled && server == "127.0.0.1" && curPort == portStr
            }
            if matchesChaka {
                for offFlag in ["-setwebproxystate", "-setsecurewebproxystate", "-setsocksfirewallproxystate"] {
                    _ = runCommandSync("/usr/sbin/networksetup", [offFlag, svc, "off"], timeoutSeconds: 3)
                }
                _ = runCommandSync("/usr/sbin/networksetup", ["-setproxybypassdomains", svc, "Empty"], timeoutSeconds: 3)
            }
        }
    }

    private static func flushDarwinDNSCache() {
        _ = runCommandSync("/usr/bin/dscacheutil", ["-flushcache"], timeoutSeconds: 2)
    }

    private static func runCommandSync(_ path: String, _ args: [String], timeoutSeconds: TimeInterval) -> String? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = args
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
        } catch {
            return nil
        }
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while proc.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if proc.isRunning {
            proc.terminate()
            return nil
        }
        guard proc.terminationStatus == 0 else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)
    }

    /// Gracefully terminates the daemon only if it was launched as a child of this app.
    public func stopIfOwned() {
        let proc = lock.withLock { () -> Process? in
            let p = self.process
            self.process = nil
            return p
        }
        guard let proc, proc.isRunning else { return }
        proc.terminate()
    }

    private static func openRotatingLog(at url: URL) -> FileHandle? {
        let fm = FileManager.default
        if let attrs = try? fm.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? UInt64,
           size > maxLogBytes {
            try? Data().write(to: url, options: .atomic)
        } else if !fm.fileExists(atPath: url.path) {
            fm.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        guard let handle = try? FileHandle(forWritingTo: url) else {
            return nil
        }
        _ = try? handle.seekToEnd()
        return handle
    }

    private static func readLogTail(at url: URL) -> String {
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return "" }
        let slice = data.suffix(600)
        return String(data: slice, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}
