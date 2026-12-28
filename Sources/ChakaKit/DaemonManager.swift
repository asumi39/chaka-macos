import Darwin
import Foundation

/// Standard macOS runtime paths for Chaka (keeps socket path safely under AF_UNIX limit).
public enum DaemonPaths {
    public static let privilegedSocketPath = "/var/run/chaka.sock"
    public static let privilegedBinaryPath = "/Library/Application Support/Chaka/chaka-daemon"
    public static let launchDaemonLabel = "xyz.asumi.chaka.daemon"
    public static let launchDaemonPlist = "/Library/LaunchDaemons/xyz.asumi.chaka.daemon.plist"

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

/// Manages local `chaka-daemon` lifecycle (unprivileged user daemon with rotating
/// log file and optional root LaunchDaemon helper for real macOS TUN mode).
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

    /// Ensures a responsive `chaka-daemon` is running, preferring the privileged
    /// LaunchDaemon socket `/var/run/chaka.sock` when available.
    public func ensureRunning(
        transport: DaemonSocketTransport? = nil,
        socketPath: String = DaemonPaths.socketPath,
        dataDir: String = DaemonPaths.dataDir,
        stub: Bool = false
    ) async throws -> VersionInfo {
        if !stub {
            let privTransport = DaemonSocketTransport(socketPath: DaemonPaths.privilegedSocketPath, timeoutSeconds: 2)
            if let info = try? await privTransport.version() {
                transport?.setSocketPath(DaemonPaths.privilegedSocketPath)
                return info
            }
        }

        transport?.setSocketPath(socketPath)
        let userTransport = DaemonSocketTransport(socketPath: socketPath, timeoutSeconds: 2)
        if let info = try? await userTransport.version() {
            return info
        }

        guard let binary = findDaemonBinary() else {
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

    /// Installs and starts the root LaunchDaemon helper via macOS native admin prompt.
    public func installPrivilegedService(transport: DaemonSocketTransport) async throws -> VersionInfo {
        guard let binary = findDaemonBinary() else {
            throw RPCError(code: "daemon_missing", message: "Cannot find chaka-daemon binary to install TUN service.")
        }

        let uid = Darwin.getuid()
        let dataDir = DaemonPaths.dataDir
        let privBin = DaemonPaths.privilegedBinaryPath
        let privSock = DaemonPaths.privilegedSocketPath
        let label = DaemonPaths.launchDaemonLabel
        let plist = DaemonPaths.launchDaemonPlist
        let binDir = URL(fileURLWithPath: privBin).deletingLastPathComponent().path

        let script = """
        #!/bin/bash
        set -e
        mkdir -p "\(binDir)"
        cp "\(binary.path)" "\(privBin)"
        chown root:wheel "\(privBin)"
        chmod 755 "\(privBin)"
        cat > "\(plist)" <<'PLIST'
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>\(label)</string>
            <key>ProgramArguments</key>
            <array>
                <string>\(privBin)</string>
                <string>--socket</string>
                <string>\(privSock)</string>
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
            <string>/var/log/chaka-daemon.log</string>
            <key>StandardOutPath</key>
            <string>/var/log/chaka-daemon.log</string>
        </dict>
        </plist>
        PLIST
        chown root:wheel "\(plist)"
        chmod 644 "\(plist)"
        chown -R "\(uid)" "\(dataDir)" 2>/dev/null || true
        launchctl bootout "system/\(label)" 2>/dev/null || true
        sleep 0.4
        launchctl bootstrap system "\(plist)"
        """

        try await runPrivilegedScript(script)
        stopIfOwned()
        transport.setSocketPath(privSock)

        let probe = DaemonSocketTransport(socketPath: privSock, timeoutSeconds: 2)
        for _ in 0..<40 {
            if let info = try? await probe.version() {
                return info
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw RPCError(code: "tun_service_timeout", message: "TUN service started but socket \(privSock) did not respond")
    }

    /// Removes the root LaunchDaemon helper and reconnects to the unprivileged user daemon.
    public func uninstallPrivilegedService(transport: DaemonSocketTransport) async throws {
        let uid = Darwin.getuid()
        let dataDir = DaemonPaths.dataDir
        let label = DaemonPaths.launchDaemonLabel
        let plist = DaemonPaths.launchDaemonPlist
        let privBin = DaemonPaths.privilegedBinaryPath
        let privSock = DaemonPaths.privilegedSocketPath
        let script = """
        #!/bin/bash
        launchctl bootout "system/\(label)" 2>/dev/null || true
        sleep 0.4
        rm -f "\(plist)" "\(privBin)" "\(privSock)"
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
