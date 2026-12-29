import AppKit
import CryptoKit
import Foundation

public enum AppUpdatePhase: Equatable, Sendable {
    case idle
    case downloading(Double)
    case verifying
    case readyToRestart(version: String, stagedAppPath: String)
    case installing
    case failed(String)
}

public enum AppUpdaterError: LocalizedError, Sendable {
    case invalidDownloadURL
    case unsupportedArchive
    case missingSHA256
    case checksumMismatch(expected: String, actual: String)
    case httpFailure(Int)
    case extractionFailed(String)
    case invalidAppBundle(String)
    case signatureInvalid(String)
    case bundleNotWritable

    public var errorDescription: String? {
        switch self {
        case .invalidDownloadURL:
            return "Update download URL is invalid or not HTTPS."
        case .unsupportedArchive:
            return "Update package must be a .zip or .dmg archive."
        case .missingSHA256:
            return "Automatic staging requires a valid SHA-256 checksum."
        case .checksumMismatch(let expected, let actual):
            return "Update checksum mismatch (expected \(expected.prefix(12)), got \(actual.prefix(12)))."
        case .httpFailure(let code):
            return "Update download failed with HTTP \(code)."
        case .extractionFailed(let msg):
            return "Failed to extract update archive: \(msg)"
        case .invalidAppBundle(let msg):
            return "Downloaded update bundle is invalid: \(msg)"
        case .signatureInvalid(let msg):
            return "Downloaded update failed signature verification: \(msg)"
        case .bundleNotWritable:
            return "Current app location is read-only and cannot be updated in place."
        }
    }
}

/// Handles verified HTTPS download, SHA-256 validation, archive extraction,
/// bundle/signature checks, and atomic in-place swap + relaunch on macOS.
public final class AppUpdater: @unchecked Sendable {
    public static let shared = AppUpdater()
    public static var expectedBundleID: String { AppIdentity.bundleID }

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func canSelfUpdateBundle(at bundleURL: URL = Bundle.main.bundleURL) -> Bool {
        let path = bundleURL.standardizedFileURL.path
        guard bundleURL.pathExtension.lowercased() == "app" else {
            return false
        }
        if path.hasPrefix("/Volumes/") {
            return false
        }
        let parent = bundleURL.deletingLastPathComponent().path
        return FileManager.default.isWritableFile(atPath: parent)
    }

    public static func isValidArchiveURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https",
              url.host?.isEmpty == false else {
            return false
        }
        let ext = url.pathExtension.lowercased()
        return ext == "zip" || ext == "dmg"
    }

    public static func isValidSHA256Hex(_ raw: String?) -> Bool {
        guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              s.count == 64 else {
            return false
        }
        return s.allSatisfy { ($0 >= "0" && $0 <= "9") || ($0 >= "a" && $0 <= "f") }
    }

    public func canAutoStage(info: UpdateInfo, bundleURL: URL = Bundle.main.bundleURL) -> Bool {
        guard canSelfUpdateBundle(at: bundleURL),
              let raw = info.downloadUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: raw),
              Self.isValidArchiveURL(url),
              Self.isValidSHA256Hex(info.sha256) else {
            return false
        }
        return true
    }

    public func canInteractiveInstall(info: UpdateInfo, bundleURL: URL = Bundle.main.bundleURL) -> Bool {
        guard canSelfUpdateBundle(at: bundleURL),
              let raw = info.downloadUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: raw),
              Self.isValidArchiveURL(url) else {
            return false
        }
        return true
    }

    /// Downloads, verifies, extracts, validates, and stages `Chaka.app` into Caches.
    public func downloadAndStage(
        info: UpdateInfo,
        requireSHA256: Bool = true,
        onProgress: @Sendable @escaping (Double) -> Void,
        onVerifying: @Sendable @escaping () -> Void
    ) async throws -> URL {
        guard let rawURL = info.downloadUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: rawURL),
              Self.isValidArchiveURL(url) else {
            throw AppUpdaterError.invalidDownloadURL
        }
        let expectedSHA = info.sha256?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if requireSHA256 && !Self.isValidSHA256Hex(expectedSHA) {
            throw AppUpdaterError.missingSHA256
        }

        let fm = FileManager.default
        let workDir = fm.temporaryDirectory.appendingPathComponent("chaka-update-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: workDir) }

        let archiveURL = workDir.appendingPathComponent("payload.\(url.pathExtension.lowercased())")
        let actualSHA = try await downloadStreaming(from: url, to: archiveURL, onProgress: onProgress)

        onVerifying()

        if let expectedSHA, !expectedSHA.isEmpty {
            guard actualSHA == expectedSHA else {
                throw AppUpdaterError.checksumMismatch(expected: expectedSHA, actual: actualSHA)
            }
        }

        let versionTag = Self.sanitizeVersionFolder(info.latestVersion ?? "latest")
        let cacheRoot = fm.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let stageParent = cacheRoot
            .appendingPathComponent("ChakaUpdates", isDirectory: true)
            .appendingPathComponent(versionTag, isDirectory: true)
        let stagedApp = stageParent.appendingPathComponent("Chaka.app", isDirectory: true)

        try fm.createDirectory(at: stageParent, withIntermediateDirectories: true)
        if fm.fileExists(atPath: stagedApp.path) {
            try fm.removeItem(at: stagedApp)
        }

        try await Task.detached(priority: .userInitiated) {
            try Self.extractAndValidate(archiveURL: archiveURL, workDir: workDir, destinationAppURL: stagedApp)
        }.value

        return stagedApp
    }

    /// Atomically swaps the staged `.app` over `targetAppURL` after this process exits, then relaunches.
    @MainActor
    public func applyStagedUpdateAndRelaunch(
        stagedAppURL: URL,
        targetAppURL: URL = Bundle.main.bundleURL,
        beforeExit: @MainActor () -> Void
    ) throws {
        guard canSelfUpdateBundle(at: targetAppURL) else {
            throw AppUpdaterError.bundleNotWritable
        }
        let fm = FileManager.default
        guard fm.fileExists(atPath: stagedAppURL.path) else {
            throw AppUpdaterError.invalidAppBundle("Staged app bundle is missing.")
        }

        let pid = ProcessInfo.processInfo.processIdentifier
        let targetPath = targetAppURL.standardizedFileURL.path
        let backupPath = targetPath + ".old"
        let stagedPath = stagedAppURL.standardizedFileURL.path
        let stagedParent = stagedAppURL.deletingLastPathComponent().path

        let scriptURL = fm.temporaryDirectory.appendingPathComponent("chaka-swap-\(UUID().uuidString).sh")
        let script = """
        #!/bin/bash
        set -euo pipefail
        PID=\(pid)
        TARGET=\(Self.shellQuote(targetPath))
        BACKUP=\(Self.shellQuote(backupPath))
        STAGED=\(Self.shellQuote(stagedPath))
        STAGE_PARENT=\(Self.shellQuote(stagedParent))
        for _ in $(seq 1 150); do
          if ! kill -0 "$PID" 2>/dev/null; then
            break
          fi
          sleep 0.1
        done
        rm -rf "$BACKUP"
        if [ -e "$TARGET" ]; then
          mv "$TARGET" "$BACKUP"
        fi
        if ! mv "$STAGED" "$TARGET"; then
          if [ -e "$BACKUP" ]; then
            mv "$BACKUP" "$TARGET"
          fi
          exit 1
        fi
        rm -rf "$BACKUP" "$STAGE_PARENT" "$0"
        /usr/bin/open -n "$TARGET"
        """
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = ["-c", "/usr/bin/nohup /bin/bash \(Self.shellQuote(scriptURL.path)) >/dev/null 2>&1 &"]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try proc.run()
        proc.waitUntilExit()

        beforeExit()
        NSApp.terminate(nil)
    }

    /// Exposed for unit tests: verifies SHA-256 of a local archive, extracts, and validates the `.app`.
    public static func verifyAndStageLocalArchive(
        archiveURL: URL,
        expectedSHA256: String,
        destinationAppURL: URL
    ) throws {
        guard let actual = DaemonManager.sha256Hex(ofFile: archiveURL) else {
            throw AppUpdaterError.extractionFailed("Unable to read archive.")
        }
        let expected = expectedSHA256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.isValidSHA256Hex(expected) else {
            throw AppUpdaterError.missingSHA256
        }
        guard actual == expected else {
            throw AppUpdaterError.checksumMismatch(expected: expected, actual: actual)
        }
        let fm = FileManager.default
        let workDir = fm.temporaryDirectory.appendingPathComponent("chaka-local-upd-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: workDir) }
        try fm.createDirectory(at: destinationAppURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: destinationAppURL.path) {
            try fm.removeItem(at: destinationAppURL)
        }
        try extractAndValidate(archiveURL: archiveURL, workDir: workDir, destinationAppURL: destinationAppURL, verifyCodesign: false)
    }

    private func downloadStreaming(
        from url: URL,
        to destination: URL,
        onProgress: @Sendable @escaping (Double) -> Void
    ) async throws -> String {
        var req = URLRequest(url: url)
        req.timeoutInterval = 180
        let (bytes, response) = try await session.bytes(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AppUpdaterError.httpFailure(http.statusCode)
        }

        let fm = FileManager.default
        fm.createFile(atPath: destination.path, contents: nil, attributes: [.posixPermissions: 0o600])
        guard let handle = try? FileHandle(forWritingTo: destination) else {
            throw AppUpdaterError.extractionFailed("Cannot open temporary file for writing.")
        }
        defer { try? handle.close() }

        let total = max(0, response.expectedContentLength)
        var received: Int64 = 0
        var hasher = SHA256()
        var buffer = Data()
        buffer.reserveCapacity(64 * 1024)
        var lastReported = -1.0

        for try await byte in bytes {
            buffer.append(byte)
            if buffer.count >= 64 * 1024 {
                hasher.update(data: buffer)
                try handle.write(contentsOf: buffer)
                received += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                if total > 0 {
                    let frac = min(1.0, Double(received) / Double(total))
                    if frac - lastReported >= 0.02 || frac >= 1.0 {
                        lastReported = frac
                        onProgress(frac)
                    }
                }
            }
        }
        if !buffer.isEmpty {
            hasher.update(data: buffer)
            try handle.write(contentsOf: buffer)
            received += Int64(buffer.count)
        }
        onProgress(1.0)
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func extractAndValidate(
        archiveURL: URL,
        workDir: URL,
        destinationAppURL: URL,
        verifyCodesign: Bool = true,
        expectedBundleID: String = AppUpdater.expectedBundleID,
        expectedTeamID: String? = AppIdentity.currentTeamIdentifier
    ) throws {
        let fm = FileManager.default
        let ext = archiveURL.pathExtension.lowercased()
        let extractDir = workDir.appendingPathComponent("extract", isDirectory: true)
        try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)

        let sourceAppURL: URL
        if ext == "zip" {
            let ditto = runProcess("/usr/bin/ditto", ["-x", "-k", archiveURL.path, extractDir.path])
            guard ditto.status == 0 else {
                throw AppUpdaterError.extractionFailed(ditto.stderr.isEmpty ? "ditto failed" : ditto.stderr)
            }
            guard let found = findAppBundle(in: extractDir) else {
                throw AppUpdaterError.invalidAppBundle("No Chaka.app found inside zip archive.")
            }
            sourceAppURL = found
        } else if ext == "dmg" {
            let mountPoint = try mountDMG(archiveURL)
            defer { _ = runProcess("/usr/bin/hdiutil", ["detach", mountPoint.path, "-force"]) }
            guard let found = findAppBundle(in: mountPoint) else {
                throw AppUpdaterError.invalidAppBundle("No Chaka.app found inside disk image.")
            }
            let copiedApp = extractDir.appendingPathComponent("Chaka.app", isDirectory: true)
            let ditto = runProcess("/usr/bin/ditto", [found.path, copiedApp.path])
            guard ditto.status == 0 else {
                throw AppUpdaterError.extractionFailed(ditto.stderr.isEmpty ? "ditto copy failed" : ditto.stderr)
            }
            sourceAppURL = copiedApp
        } else {
            throw AppUpdaterError.unsupportedArchive
        }

        try validateAppBundle(at: sourceAppURL, expectedBundleID: expectedBundleID)
        _ = runProcess("/usr/bin/xattr", ["-dr", "com.apple.quarantine", sourceAppURL.path])
        if verifyCodesign {
            let cs = runProcess("/usr/bin/codesign", ["--verify", "--deep", "--strict", sourceAppURL.path])
            guard cs.status == 0 else {
                throw AppUpdaterError.signatureInvalid(cs.stderr.isEmpty ? "codesign verification failed" : cs.stderr)
            }
            if let expectedTeam = expectedTeamID, !expectedTeam.isEmpty {
                let actualTeam = AppIdentity.signingTeamIdentifier(for: sourceAppURL)
                guard actualTeam == expectedTeam else {
                    throw AppUpdaterError.signatureInvalid("Team identifier mismatch (expected \(expectedTeam), got \(actualTeam ?? "none")).")
                }
            }
        }

        try fm.moveItem(at: sourceAppURL, to: destinationAppURL)
    }

    private static func findAppBundle(in root: URL) -> URL? {
        let fm = FileManager.default
        let direct = root.appendingPathComponent("Chaka.app", isDirectory: true)
        if fm.fileExists(atPath: direct.path) {
            return direct
        }
        guard let children = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return nil
        }
        return children.first { $0.pathExtension.lowercased() == "app" }
    }

    private static func validateAppBundle(at appURL: URL, expectedBundleID: String = AppUpdater.expectedBundleID) throws {
        let fm = FileManager.default
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw AppUpdaterError.invalidAppBundle("Missing or unreadable Info.plist.")
        }
        let bundleID = plist["CFBundleIdentifier"] as? String
        guard bundleID == expectedBundleID else {
            throw AppUpdaterError.invalidAppBundle("Unexpected bundle identifier: \(bundleID ?? "nil").")
        }
        let macOSDir = appURL.appendingPathComponent("Contents/MacOS", isDirectory: true)
        let appExec = macOSDir.appendingPathComponent("ChakaMacOS")
        let daemonExec = macOSDir.appendingPathComponent("chaka-daemon")
        guard fm.isExecutableFile(atPath: appExec.path) else {
            throw AppUpdaterError.invalidAppBundle("Missing executable ChakaMacOS.")
        }
        guard fm.isExecutableFile(atPath: daemonExec.path) else {
            throw AppUpdaterError.invalidAppBundle("Missing executable chaka-daemon.")
        }
    }

    private static func mountDMG(_ dmgURL: URL) throws -> URL {
        let attach = runProcess("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-plist", dmgURL.path])
        guard attach.status == 0,
              let plist = try? PropertyListSerialization.propertyList(from: attach.stdoutData, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else {
            throw AppUpdaterError.extractionFailed(attach.stderr.isEmpty ? "hdiutil attach failed" : attach.stderr)
        }
        for ent in entities {
            if let mount = ent["mount-point"] as? String, !mount.isEmpty {
                return URL(fileURLWithPath: mount, isDirectory: true)
            }
        }
        throw AppUpdaterError.extractionFailed("Disk image mounted without a mount point.")
    }

    private static func sanitizeVersionFolder(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        let cleaned = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let s = String(cleaned).trimmingCharacters(in: CharacterSet(charactersIn: "-."))
        return s.isEmpty ? "latest" : s
    }

    private static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func runProcess(_ executable: String, _ args: [String]) -> (status: Int32, stdoutData: Data, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = args
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        do {
            try proc.run()
            proc.waitUntilExit()
        } catch {
            return (-1, Data(), error.localizedDescription)
        }
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (proc.terminationStatus, outData, errText)
    }
}
