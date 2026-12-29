import CryptoKit
import Darwin
import Foundation

private enum HelperConstants {
    static let kernelHelperSocketPath = "/var/run/chaka-kernel.sock"
    static let kernelHelperBinaryPath = "/Library/Application Support/Chaka/chaka-kernel-helper"
    static let kernelHelperLabel = "xyz.asumi.chaka.kernel"
    static let kernelHelperPlist = "/Library/LaunchDaemons/xyz.asumi.chaka.kernel.plist"
    static let kernelHelperLogPath = "/var/log/chaka-kernel-helper.log"

    static let legacySocketPath = "/var/run/chaka.sock"
    static let legacyBinaryPath = "/Library/Application Support/Chaka/chaka-daemon"
    static let legacyLabel = "xyz.asumi.chaka.daemon"
    static let legacyPlist = "/Library/LaunchDaemons/xyz.asumi.chaka.daemon.plist"

    static let resultPrefix = "CHAKA_HELPER_RESULT:"
}

private enum HelperCommand {
    case selfTest
    case install(daemonPath: String, uid: uid_t, dataDir: String, expectedSHA256: String?)
    case uninstall(uid: uid_t, dataDir: String)
}

private enum HelperFailure: Error {
    case message(String)

    var description: String {
        switch self {
        case .message(let text): return text
        }
    }
}

private func emitResultOK() -> Never {
    fputs("\(HelperConstants.resultPrefix)OK\n", stdout)
    fflush(stdout)
    exit(0)
}

private func emitResultError(_ message: String) -> Never {
    let sanitized = message
        .replacingOccurrences(of: "\r", with: " ")
        .replacingOccurrences(of: "\n", with: " ")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    let detail = sanitized.isEmpty ? "Operation failed" : sanitized
    fputs("\(HelperConstants.resultPrefix)ERR:\(detail)\n", stdout)
    fflush(stdout)
    exit(1)
}

private func parseArgs(_ rawArgs: [String]) throws -> HelperCommand {
    guard let subcommand = rawArgs.first else {
        throw HelperFailure.message("Missing subcommand (expected --self-test, install, or uninstall)")
    }
    if subcommand == "--self-test" {
        return .selfTest
    }

    var values: [String: String] = [:]
    var idx = 1
    while idx < rawArgs.count {
        let key = rawArgs[idx]
        guard key.hasPrefix("--") else {
            throw HelperFailure.message("Unexpected argument: \(key)")
        }
        guard idx + 1 < rawArgs.count else {
            throw HelperFailure.message("Missing value for \(key)")
        }
        values[key] = rawArgs[idx + 1]
        idx += 2
    }

    guard let uidStr = values["--uid"], let uidVal = UInt32(uidStr) else {
        throw HelperFailure.message("Missing or invalid --uid")
    }
    guard let dataDir = values["--data-dir"], dataDir.hasPrefix("/") else {
        throw HelperFailure.message("Missing or invalid --data-dir (must be absolute path)")
    }

    switch subcommand {
    case "install":
        guard let daemonPath = values["--daemon"], daemonPath.hasPrefix("/") else {
            throw HelperFailure.message("Missing or invalid --daemon (must be absolute path)")
        }
        let expectedSHA = values["--expected-sha256"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if let expectedSHA, !expectedSHA.isEmpty {
            let isHex = expectedSHA.count == 64 && expectedSHA.allSatisfy { ch in
                ("0"..."9").contains(ch) || ("a"..."f").contains(ch)
            }
            guard isHex else {
                throw HelperFailure.message("Invalid --expected-sha256 format")
            }
        }
        return .install(
            daemonPath: daemonPath,
            uid: uid_t(uidVal),
            dataDir: dataDir,
            expectedSHA256: (expectedSHA?.isEmpty == false) ? expectedSHA : nil
        )
    case "uninstall":
        return .uninstall(uid: uid_t(uidVal), dataDir: dataDir)
    default:
        throw HelperFailure.message("Unknown subcommand: \(subcommand)")
    }
}

private func makeLaunchDaemonPlistData(uid: uid_t, dataDir: String) throws -> Data {
    let dict: [String: Any] = [
        "Label": HelperConstants.kernelHelperLabel,
        "ProgramArguments": [
            HelperConstants.kernelHelperBinaryPath,
            "--kernel-helper",
            "--socket",
            HelperConstants.kernelHelperSocketPath,
            "--socket-uid",
            String(uid),
            "--data-dir",
            dataDir,
        ],
        "RunAtLoad": true,
        "KeepAlive": true,
        "StandardErrorPath": HelperConstants.kernelHelperLogPath,
        "StandardOutPath": HelperConstants.kernelHelperLogPath,
    ]
    return try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
}

private func sha256Hex(ofFile url: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    var hasher = SHA256()
    let chunkSize = 1024 * 1024
    while true {
        let chunk = try autoreleasepool {
            try handle.read(upToCount: chunkSize)
        }
        guard let chunk, !chunk.isEmpty else { break }
        hasher.update(data: chunk)
    }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
}

private func normalizeRootCredentials() throws {
    guard Darwin.geteuid() == 0 else {
        throw HelperFailure.message("Must run with root privileges (euid=\(Darwin.geteuid()))")
    }
    // Per Apple TN2083, launchctl requires both EUID and RUID to be 0 to target the system domain.
    if Darwin.setgid(0) != 0 {
        throw HelperFailure.message("setgid(0) failed: \(String(cString: Darwin.strerror(errno)))")
    }
    if Darwin.setuid(0) != 0 {
        throw HelperFailure.message("setuid(0) failed: \(String(cString: Darwin.strerror(errno)))")
    }
    guard Darwin.getuid() == 0 && Darwin.geteuid() == 0 else {
        throw HelperFailure.message("Failed to normalize uid/euid to root (uid=\(Darwin.getuid()), euid=\(Darwin.geteuid()))")
    }
}

private func runLaunchctl(_ args: [String], timeoutSeconds: TimeInterval) -> (Int32, String) {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/bin/launchctl")
    proc.arguments = args
    proc.standardInput = FileHandle.nullDevice

    // Always capture stdout/stderr into a dedicated Pipe (never inheriting STDOUT_FILENO)
    // so launchctl cannot hold AEWP's communication pipe open or deadlock on full buffers.
    let outputPipe = Pipe()
    proc.standardOutput = outputPipe
    proc.standardError = outputPipe

    let exitSem = DispatchSemaphore(value: 0)
    proc.terminationHandler = { _ in
        exitSem.signal()
    }

    do {
        try proc.run()
    } catch {
        try? outputPipe.fileHandleForReading.close()
        try? outputPipe.fileHandleForWriting.close()
        return (-1, error.localizedDescription)
    }
    try? outputPipe.fileHandleForWriting.close()

    let readDone = DispatchSemaphore(value: 0)
    var outputData = Data()
    DispatchQueue.global(qos: .utility).async {
        let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
        outputData = data
        readDone.signal()
    }

    let waited = exitSem.wait(timeout: .now() + timeoutSeconds)
    if waited == .timedOut {
        proc.terminate()
        if exitSem.wait(timeout: .now() + 0.5) == .timedOut {
            let pid = proc.processIdentifier
            if pid > 0 {
                Darwin.kill(pid, SIGKILL)
            }
            _ = exitSem.wait(timeout: .now() + 0.5)
        }
        try? outputPipe.fileHandleForReading.close()
        _ = readDone.wait(timeout: .now() + 0.5)
        return (-2, "launchctl \(args.joined(separator: " ")) timed out after \(Int(timeoutSeconds))s")
    }

    _ = readDone.wait(timeout: .now() + 2.0)
    try? outputPipe.fileHandleForReading.close()
    let text = String(data: outputData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return (proc.terminationStatus, text)
}

private func waitUntilServiceUnloaded(label: String, maxWaitSeconds: TimeInterval = 2.0) {
    let deadline = Date().addingTimeInterval(maxWaitSeconds)
    while Date() < deadline {
        let (rc, _) = runLaunchctl(["print", "system/\(label)"], timeoutSeconds: 2.0)
        if rc != 0 {
            return
        }
        Thread.sleep(forTimeInterval: 0.1)
    }
}

private func unlinkIfPresent(_ path: String) {
    _ = Darwin.unlink(path)
}

private func chownRecursiveNoFollow(path: String, uid: uid_t) {
    let gid = gid_t(bitPattern: -1)
    var st = stat()
    guard Darwin.lstat(path, &st) == 0 else { return }

    _ = Darwin.lchown(path, uid, gid)

    let fileType = st.st_mode & S_IFMT
    guard fileType == S_IFDIR else { return }

    guard let dir = Darwin.opendir(path) else { return }
    defer { Darwin.closedir(dir) }

    while let entryPtr = Darwin.readdir(dir) {
        let name = withUnsafePointer(to: &entryPtr.pointee.d_name) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: Int(entryPtr.pointee.d_namlen) + 1) {
                String(cString: $0)
            }
        }
        if name == "." || name == ".." {
            continue
        }
        let childPath = path == "/" ? "/\(name)" : "\(path)/\(name)"
        chownRecursiveNoFollow(path: childPath, uid: uid)
    }
}

private func verifyRegularFile(_ path: String) throws {
    var st = stat()
    guard Darwin.lstat(path, &st) == 0 else {
        throw HelperFailure.message("Daemon binary not found at \(path): \(String(cString: Darwin.strerror(errno)))")
    }
    let fileType = st.st_mode & S_IFMT
    guard fileType == S_IFREG else {
        throw HelperFailure.message("Daemon path is not a regular file: \(path)")
    }
}

private func performInstall(daemonPath: String, uid: uid_t, dataDir: String, expectedSHA256: String?) throws {
    try normalizeRootCredentials()
    try verifyRegularFile(daemonPath)

    if let expectedSHA256 {
        let actualSHA = try sha256Hex(ofFile: URL(fileURLWithPath: daemonPath))
        guard actualSHA == expectedSHA256 else {
            throw HelperFailure.message("Daemon SHA-256 mismatch")
        }
    }

    _ = runLaunchctl(["bootout", "system/\(HelperConstants.legacyLabel)"], timeoutSeconds: 10)
    unlinkIfPresent(HelperConstants.legacyPlist)
    unlinkIfPresent(HelperConstants.legacyBinaryPath)
    unlinkIfPresent(HelperConstants.legacySocketPath)

    _ = runLaunchctl(["bootout", "system/\(HelperConstants.kernelHelperLabel)"], timeoutSeconds: 10)
    waitUntilServiceUnloaded(label: HelperConstants.kernelHelperLabel, maxWaitSeconds: 2.0)

    let fm = FileManager.default
    let binDir = URL(fileURLWithPath: HelperConstants.kernelHelperBinaryPath).deletingLastPathComponent().path
    try fm.createDirectory(atPath: binDir, withIntermediateDirectories: true)
    if Darwin.chown(binDir, 0, 0) != 0 {
        throw HelperFailure.message("Failed to chown \(binDir): \(String(cString: Darwin.strerror(errno)))")
    }
    if Darwin.chmod(binDir, 0o755) != 0 {
        throw HelperFailure.message("Failed to chmod \(binDir): \(String(cString: Darwin.strerror(errno)))")
    }

    let tmpBinaryPath = "\(HelperConstants.kernelHelperBinaryPath).tmp.\(Darwin.getpid())"
    unlinkIfPresent(tmpBinaryPath)
    do {
        try fm.copyItem(atPath: daemonPath, toPath: tmpBinaryPath)
        guard Darwin.chown(tmpBinaryPath, 0, 0) == 0 else {
            throw HelperFailure.message("Failed to chown helper binary: \(String(cString: Darwin.strerror(errno)))")
        }
        guard Darwin.chmod(tmpBinaryPath, 0o755) == 0 else {
            throw HelperFailure.message("Failed to chmod helper binary: \(String(cString: Darwin.strerror(errno)))")
        }
        guard Darwin.rename(tmpBinaryPath, HelperConstants.kernelHelperBinaryPath) == 0 else {
            throw HelperFailure.message("Failed to install helper binary: \(String(cString: Darwin.strerror(errno)))")
        }
    } catch {
        unlinkIfPresent(tmpBinaryPath)
        throw error
    }

    let plistData = try makeLaunchDaemonPlistData(uid: uid, dataDir: dataDir)
    let plistURL = URL(fileURLWithPath: HelperConstants.kernelHelperPlist)
    try plistData.write(to: plistURL, options: .atomic)
    guard Darwin.chown(HelperConstants.kernelHelperPlist, 0, 0) == 0 else {
        throw HelperFailure.message("Failed to chown plist: \(String(cString: Darwin.strerror(errno)))")
    }
    guard Darwin.chmod(HelperConstants.kernelHelperPlist, 0o644) == 0 else {
        throw HelperFailure.message("Failed to chmod plist: \(String(cString: Darwin.strerror(errno)))")
    }

    chownRecursiveNoFollow(path: dataDir, uid: uid)
    unlinkIfPresent(HelperConstants.kernelHelperSocketPath)

    _ = runLaunchctl(["enable", "system/\(HelperConstants.kernelHelperLabel)"], timeoutSeconds: 5)

    var (rc, output) = runLaunchctl(["bootstrap", "system", HelperConstants.kernelHelperPlist], timeoutSeconds: 15)
    if rc != 0 {
        _ = runLaunchctl(["bootout", "system/\(HelperConstants.kernelHelperLabel)"], timeoutSeconds: 10)
        Thread.sleep(forTimeInterval: 0.5)
        (rc, output) = runLaunchctl(["bootstrap", "system", HelperConstants.kernelHelperPlist], timeoutSeconds: 15)
    }
    if rc != 0 {
        let detail = output.isEmpty ? "exit \(rc)" : output
        throw HelperFailure.message("launchctl bootstrap failed: \(detail)")
    }

    _ = runLaunchctl(["kickstart", "-k", "system/\(HelperConstants.kernelHelperLabel)"], timeoutSeconds: 5)
}

private func performUninstall(uid: uid_t, dataDir: String) throws {
    try normalizeRootCredentials()

    _ = runLaunchctl(["bootout", "system/\(HelperConstants.kernelHelperLabel)"], timeoutSeconds: 10)
    _ = runLaunchctl(["bootout", "system/\(HelperConstants.legacyLabel)"], timeoutSeconds: 10)
    waitUntilServiceUnloaded(label: HelperConstants.kernelHelperLabel, maxWaitSeconds: 2.0)

    unlinkIfPresent(HelperConstants.kernelHelperPlist)
    unlinkIfPresent(HelperConstants.kernelHelperBinaryPath)
    unlinkIfPresent(HelperConstants.kernelHelperSocketPath)
    unlinkIfPresent(HelperConstants.legacyPlist)
    unlinkIfPresent(HelperConstants.legacyBinaryPath)
    unlinkIfPresent(HelperConstants.legacySocketPath)

    chownRecursiveNoFollow(path: dataDir, uid: uid)
}

private func runSelfTest() throws {
    let plistData = try makeLaunchDaemonPlistData(uid: 501, dataDir: "/tmp/chaka-selftest")
    var format = PropertyListSerialization.PropertyListFormat.xml
    guard let obj = try PropertyListSerialization.propertyList(from: plistData, options: [], format: &format) as? [String: Any],
          obj["Label"] as? String == HelperConstants.kernelHelperLabel,
          let args = obj["ProgramArguments"] as? [String],
          args.contains("--kernel-helper"),
          args.contains(HelperConstants.kernelHelperSocketPath) else {
        throw HelperFailure.message("Self-test plist validation failed")
    }

    let sampleInstall = try parseArgs([
        "install", "--daemon", "/tmp/chaka-daemon", "--uid", "501", "--data-dir", "/tmp/chaka-data",
        "--expected-sha256", String(repeating: "a", count: 64),
    ])
    guard case .install(_, 501, "/tmp/chaka-data", _) = sampleInstall else {
        throw HelperFailure.message("Self-test install arg parse failed")
    }

    let sampleUninstall = try parseArgs([
        "uninstall", "--uid", "501", "--data-dir", "/tmp/chaka-data",
    ])
    guard case .uninstall(501, "/tmp/chaka-data") = sampleUninstall else {
        throw HelperFailure.message("Self-test uninstall arg parse failed")
    }
}

private let rawArgs = Array(CommandLine.arguments.dropFirst())
private let command: HelperCommand
do {
    command = try parseArgs(rawArgs)
} catch let err as HelperFailure {
    emitResultError(err.description)
} catch {
    emitResultError(error.localizedDescription)
}

if case .selfTest = command {
    do {
        try runSelfTest()
        emitResultOK()
    } catch let err as HelperFailure {
        emitResultError(err.description)
    } catch {
        emitResultError(error.localizedDescription)
    }
}

// Merge stderr into stdout so AEWP's single communication pipe captures all diagnostics.
_ = Darwin.dup2(STDOUT_FILENO, STDERR_FILENO)

do {
    switch command {
    case .selfTest:
        emitResultOK()
    case .install(let daemonPath, let uid, let dataDir, let expectedSHA256):
        try performInstall(daemonPath: daemonPath, uid: uid, dataDir: dataDir, expectedSHA256: expectedSHA256)
        emitResultOK()
    case .uninstall(let uid, let dataDir):
        try performUninstall(uid: uid, dataDir: dataDir)
        emitResultOK()
    }
} catch let err as HelperFailure {
    emitResultError(err.description)
} catch {
    emitResultError(error.localizedDescription)
}
