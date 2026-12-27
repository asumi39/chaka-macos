import Darwin
import Foundation

/// Standard macOS runtime paths for Chaka (keeps socket path safely under AF_UNIX limit).
public enum DaemonPaths {
    public static var dataDir: String {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent("Chaka", isDirectory: true).path
    }

    public static var socketPath: String {
        let preferred = URL(fileURLWithPath: dataDir).appendingPathComponent("chaka.sock").path
        if preferred.utf8.count < 100 {
            return preferred
        }
        return "/tmp/chaka-\(Darwin.getuid()).sock"
    }
}

/// Manages local `chaka-daemon` lifecycle when running in Phase 1 Daemon mode.
public final class DaemonManager: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var stderrPipe: Pipe?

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

    /// Ensures a responsive `chaka-daemon` is listening at `transport.socketPath`.
    public func ensureRunning(
        socketPath: String = DaemonPaths.socketPath,
        dataDir: String = DaemonPaths.dataDir,
        stub: Bool = false
    ) async throws -> VersionInfo {
        let transport = DaemonSocketTransport(socketPath: socketPath, timeoutSeconds: 2)
        if let info = try? await transport.version() {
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

        let errPipe = Pipe()
        proc.standardError = errPipe
        proc.standardOutput = FileHandle.nullDevice
        try proc.run()

        lock.withLock {
            self.process = proc
            self.stderrPipe = errPipe
        }

        for _ in 0..<30 {
            try await Task.sleep(nanoseconds: 100_000_000)
            if !proc.isRunning {
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                let snippet = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                throw RPCError(
                    code: "daemon_exited",
                    message: snippet.isEmpty ? "chaka-daemon exited during startup (status \(proc.terminationStatus))" : snippet
                )
            }
            if let info = try? await transport.version() {
                return info
            }
        }

        throw RPCError(code: "daemon_timeout", message: "Timed out waiting for chaka-daemon socket at \(socketPath)")
    }

    /// Gracefully terminates the daemon if it was launched by this app instance.
    public func stopIfOwned() {
        let proc = lock.withLock { () -> Process? in
            let p = self.process
            self.process = nil
            self.stderrPipe = nil
            return p
        }

        guard let proc, proc.isRunning else { return }
        proc.terminate()
    }
}
