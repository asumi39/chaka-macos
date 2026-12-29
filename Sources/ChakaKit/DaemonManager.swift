import CryptoKit
import Darwin
import Foundation

/// Standard macOS runtime paths for Chaka (keeps socket path safely under AF_UNIX limit).
public enum DaemonPaths {
    public static let kernelHelperSocketPath = "/var/run/chaka-kernel.sock"
    public static let kernelHelperBinaryPath = "/Library/Application Support/Chaka/chaka-kernel-helper"
    public static let kernelHelperLabel = "xyz.asumi.chaka.kernel"
    public static let kernelHelperPlist = "/Library/LaunchDaemons/xyz.asumi.chaka.kernel.plist"

    // Legacy monolithic root daemon paths (detected and migrated cleanly on upgrade).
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

    /// Installs or upgrades the minimal root `chaka-kernel-helper` LaunchDaemon
    /// and removes any legacy monolithic `xyz.asumi.chaka.daemon` installation.
    /// Keeps the user-space control plane running uninterrupted.
    public func installPrivilegedService(transport: DaemonSocketTransport) async throws -> StateSnapshot {
        guard let binary = findDaemonBinary() else {
            throw RPCError(code: "daemon_missing", message: "Cannot find chaka-daemon binary to install TUN kernel helper.")
        }

        let uid = Darwin.getuid()
        let dataDir = DaemonPaths.dataDir
        let helperBin = DaemonPaths.kernelHelperBinaryPath
        let helperSock = DaemonPaths.kernelHelperSocketPath
        let helperLabel = DaemonPaths.kernelHelperLabel
        let helperPlist = DaemonPaths.kernelHelperPlist
        let legacyLabel = DaemonPaths.legacyLabel
        let legacyPlist = DaemonPaths.legacyPlist
        let legacyBin = DaemonPaths.legacyBinaryPath
        let legacySock = DaemonPaths.legacySocketPath
        let binDir = URL(fileURLWithPath: helperBin).deletingLastPathComponent().path

        let script = """
        #!/bin/bash
        set -e
        launchctl bootout "system/\(legacyLabel)" 2>/dev/null || true
        rm -f "\(legacyPlist)" "\(legacyBin)" "\(legacySock)"
        mkdir -p "\(binDir)"
        cp "\(binary.path)" "\(helperBin)"
        chown root:wheel "\(helperBin)"
        chmod 755 "\(helperBin)"
        cat > "\(helperPlist)" <<'PLIST'
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>\(helperLabel)</string>
            <key>ProgramArguments</key>
            <array>
                <string>\(helperBin)</string>
                <string>--kernel-helper</string>
                <string>--socket</string>
                <string>\(helperSock)</string>
                <string>--socket-uid</string>
                <string>\(uid)</string>
                <string>--data-dir</string>
                <string>\(dataDir)</string>
            </array>
            <key>RunAtLoad</key>
            <true/>
            <key>KeepAlive</key>
            <true/>
            <key>StandardErrorPath</key>
            <string>/var/log/chaka-kernel-helper.log</string>
            <key>StandardOutPath</key>
            <string>/var/log/chaka-kernel-helper.log</string>
        </dict>
        </plist>
        PLIST
        chown root:wheel "\(helperPlist)"
        chmod 644 "\(helperPlist)"
        chown -R "\(uid)" "\(dataDir)" 2>/dev/null || true
        launchctl bootout "system/\(helperLabel)" 2>/dev/null || true
        sleep 0.4
        launchctl bootstrap system "\(helperPlist)"
        """

        try await runPrivilegedScript(script)

        for _ in 0..<40 {
            if let snap = try? await transport.fetchState(),
               snap.helper?.status == .ready,
               snap.isTunPrivileged {
                return snap
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        if let snap = try? await transport.fetchState(), snap.isTunPrivileged {
            return snap
        }
        throw RPCError(code: "tun_service_timeout", message: "TUN kernel helper started but socket \(helperSock) did not respond")
    }

    /// Removes both the decoupled kernel helper and any legacy monolithic LaunchDaemon.
    public func uninstallPrivilegedService(transport: DaemonSocketTransport) async throws {
        let uid = Darwin.getuid()
        let dataDir = DaemonPaths.dataDir
        let helperLabel = DaemonPaths.kernelHelperLabel
        let helperPlist = DaemonPaths.kernelHelperPlist
        let helperBin = DaemonPaths.kernelHelperBinaryPath
        let helperSock = DaemonPaths.kernelHelperSocketPath
        let legacyLabel = DaemonPaths.legacyLabel
        let legacyPlist = DaemonPaths.legacyPlist
        let legacyBin = DaemonPaths.legacyBinaryPath
        let legacySock = DaemonPaths.legacySocketPath
        let script = """
        #!/bin/bash
        launchctl bootout "system/\(helperLabel)" 2>/dev/null || true
        launchctl bootout "system/\(legacyLabel)" 2>/dev/null || true
        sleep 0.4
        rm -f "\(helperPlist)" "\(helperBin)" "\(helperSock)" "\(legacyPlist)" "\(legacyBin)" "\(legacySock)"
        chown -R "\(uid)" "\(dataDir)" 2>/dev/null || true
        """
        try await runPrivilegedScript(script)
        _ = try await ensureRunning(transport: transport, stub: false)
    }

    private func runPrivilegedScript(_ content: String) async throws {
        let tmpURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("chaka-helper-\(UUID().uuidString).sh")
        try content.write(to: tmpURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: tmpURL.path)
        defer { try? FileManager.default.removeItem(at: tmpURL) }

        let appleScript = "do shell script \"/bin/bash '\(tmpURL.path)'\" with administrator privileges"
        let result: (Int32, String) = try await Task.detached(priority: .userInitiated) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            proc.arguments = ["-e", appleScript]
            let errPipe = Pipe()
            proc.standardError = errPipe
            proc.standardOutput = FileHandle.nullDevice
            try proc.run()
            proc.waitUntilExit()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return (proc.terminationStatus, errText)
        }.value

        if result.0 != 0 {
            let msg = result.1.contains("-128") ? "Administrator authorization was canceled" : (result.1.isEmpty ? "Authorization failed" : result.1)
            throw RPCError(code: "auth_failed", message: msg)
        }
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
