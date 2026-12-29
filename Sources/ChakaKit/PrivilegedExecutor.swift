import AppKit
import Darwin
import Foundation
import Security

/// Executes the bundled `ChakaServiceHelper` binary with macOS administrator privileges.
///
/// Primary path uses in-process `Security.framework` authorization (`AuthorizationCreate`
/// + `AuthorizationCopyRights` + dynamically loaded `AuthorizationExecuteWithPrivileges`)
/// so macOS presents the native authentication dialog directly for Chaka without spawning
/// `/usr/bin/osascript`. Falls back to hardened, timeout-bounded `osascript` only if the
/// AEWP symbol is ever absent on a future OS release.
enum PrivilegedExecutor {
    static let resultPrefix = "CHAKA_HELPER_RESULT:"

    typealias AEWPFunction = @convention(c) (
        AuthorizationRef,
        UnsafePointer<CChar>,
        UInt32,
        UnsafePointer<UnsafeMutablePointer<CChar>?>,
        UnsafeMutablePointer<UnsafeMutablePointer<FILE>?>?
    ) -> OSStatus

    // Keep Security.framework handle loaded if opened via fallback dlopen.
    private static let securityFrameworkHandle: UnsafeMutableRawPointer? = {
        dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY)
    }()

    private static let aewpFunction: AEWPFunction? = {
        let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
        if let sym = dlsym(rtldDefault, "AuthorizationExecuteWithPrivileges") {
            return unsafeBitCast(sym, to: AEWPFunction.self)
        }
        if let handle = securityFrameworkHandle,
           let sym = dlsym(handle, "AuthorizationExecuteWithPrivileges") {
            return unsafeBitCast(sym, to: AEWPFunction.self)
        }
        return nil
    }()

    static func isAEWPAvailable() -> Bool {
        aewpFunction != nil
    }

    static func runPrivilegedTool(
        toolPath: String,
        arguments: [String],
        prompt: String,
        authTimeoutSeconds: TimeInterval = 90,
        execTimeoutSeconds: TimeInterval = 30
    ) async throws {
        let previousPolicy = await MainActor.run { () -> NSApplication.ActivationPolicy? in
            guard let app = NSApp else { return nil }
            let prev = app.activationPolicy()
            if prev != .regular {
                app.setActivationPolicy(.regular)
            }
            app.activate(ignoringOtherApps: true)
            return prev
        }
        defer {
            if let previousPolicy, previousPolicy == .accessory {
                Task { @MainActor in
                    guard let app = NSApp else { return }
                    let hasVisibleWindow = app.windows.contains { win in
                        win.isVisible && win.level == .normal && win.canBecomeMain && !win.title.isEmpty
                    }
                    if !hasVisibleWindow {
                        app.setActivationPolicy(.accessory)
                    }
                }
            }
        }

        let totalTimeout = max(1, authTimeoutSeconds + execTimeoutSeconds)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let resumer = OnceResumer(continuation: continuation)
            let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .userInitiated))
            timer.schedule(deadline: .now() + totalTimeout)
            timer.setEventHandler {
                timer.cancel()
                resumer.resumeTimeout(
                    error: RPCError(
                        code: "auth_timeout",
                        message: "Administrator authorization timed out after \(Int(totalTimeout))s"
                    )
                )
            }
            timer.resume()

            DispatchQueue.global(qos: .userInitiated).async {
                defer { timer.cancel() }
                let outcome: Result<Void, Error>
                if let aewp = aewpFunction {
                    outcome = runViaAEWP(
                        aewp: aewp,
                        toolPath: toolPath,
                        arguments: arguments,
                        prompt: prompt,
                        execTimeoutSeconds: execTimeoutSeconds,
                        shouldAbort: { resumer.didTimeout }
                    )
                } else {
                    outcome = runViaOsascriptFallback(
                        toolPath: toolPath,
                        arguments: arguments,
                        prompt: prompt,
                        timeoutSeconds: authTimeoutSeconds
                    )
                }
                resumer.resume(with: outcome)
            }
        }
    }

    private static func runViaAEWP(
        aewp: AEWPFunction,
        toolPath: String,
        arguments: [String],
        prompt: String,
        execTimeoutSeconds: TimeInterval,
        shouldAbort: () -> Bool
    ) -> Result<Void, Error> {
        var authRef: AuthorizationRef?
        let createStatus = AuthorizationCreate(nil, nil, [], &authRef)
        guard createStatus == errAuthorizationSuccess, let auth = authRef else {
            return .failure(mapAuthorizationError(createStatus))
        }
        defer { AuthorizationFree(auth, [.destroyRights]) }

        guard let rightName = Darwin.strdup(kAuthorizationRightExecute),
              let toolPathValue = Darwin.strdup(toolPath) else {
            return .failure(RPCError(code: "auth_failed", message: "Memory allocation failed for authorization item"))
        }
        defer {
            Darwin.free(rightName)
            Darwin.free(toolPathValue)
        }

        var rightItem = AuthorizationItem(
            name: UnsafePointer(rightName),
            valueLength: strlen(toolPathValue),
            value: UnsafeMutableRawPointer(toolPathValue),
            flags: 0
        )

        let promptName: UnsafeMutablePointer<CChar>? = prompt.isEmpty ? nil : Darwin.strdup(kAuthorizationEnvironmentPrompt)
        let promptValue: UnsafeMutablePointer<CChar>? = prompt.isEmpty ? nil : Darwin.strdup(prompt)
        defer {
            if let promptName { Darwin.free(promptName) }
            if let promptValue { Darwin.free(promptValue) }
        }

        let flags: AuthorizationFlags = [.interactionAllowed, .preAuthorize, .extendRights]
        let copyStatus: OSStatus = withUnsafeMutablePointer(to: &rightItem) { rightItemPtr in
            var rights = AuthorizationRights(count: 1, items: rightItemPtr)
            if let promptName, let promptValue {
                var envItem = AuthorizationItem(
                    name: UnsafePointer(promptName),
                    valueLength: strlen(promptValue),
                    value: UnsafeMutableRawPointer(promptValue),
                    flags: 0
                )
                return withUnsafeMutablePointer(to: &envItem) { envItemPtr in
                    var env = AuthorizationEnvironment(count: 1, items: envItemPtr)
                    return AuthorizationCopyRights(auth, &rights, &env, flags, nil)
                }
            }
            return AuthorizationCopyRights(auth, &rights, nil, flags, nil)
        }

        if copyStatus != errAuthorizationSuccess {
            return .failure(mapAuthorizationError(copyStatus))
        }

        // Do not launch the privileged helper if the caller already timed out while SecurityAgent waited.
        if shouldAbort() {
            return .failure(RPCError(code: "auth_timeout", message: "Administrator authorization timed out"))
        }

        var cArgs: [UnsafeMutablePointer<CChar>?] = []
        cArgs.reserveCapacity(arguments.count + 1)
        for arg in arguments {
            guard let dup = Darwin.strdup(arg) else {
                for ptr in cArgs { if let ptr { Darwin.free(ptr) } }
                return .failure(RPCError(code: "auth_failed", message: "Memory allocation failed for helper arguments"))
            }
            cArgs.append(dup)
        }
        cArgs.append(nil)
        defer {
            for ptr in cArgs { if let ptr { Darwin.free(ptr) } }
        }

        var commPipe: UnsafeMutablePointer<FILE>?
        let execStatus = cArgs.withUnsafeBufferPointer { argsBuf in
            aewp(auth, UnsafePointer(toolPathValue), 0, argsBuf.baseAddress!, &commPipe)
        }
        if execStatus != errAuthorizationSuccess {
            if let commPipe { Darwin.fclose(commPipe) }
            return .failure(mapAuthorizationError(execStatus))
        }

        guard let commPipe else {
            return .failure(RPCError(code: "auth_failed", message: "Privileged helper launched without communication pipe"))
        }
        defer { Darwin.fclose(commPipe) }

        do {
            let output = try readPipeWithTimeout(commPipe, timeoutSeconds: execTimeoutSeconds)
            return parseHelperOutput(output).mapError { $0 as Error }
        } catch {
            return .failure(error)
        }
    }

    private static func readPipeWithTimeout(_ pipe: UnsafeMutablePointer<FILE>, timeoutSeconds: TimeInterval) throws -> String {
        let fd = Darwin.fileno(pipe)
        guard fd >= 0 else {
            throw RPCError(code: "auth_failed", message: "Invalid helper pipe descriptor")
        }
        let currentFlags = Darwin.fcntl(fd, F_GETFL, 0)
        if currentFlags >= 0 {
            _ = Darwin.fcntl(fd, F_SETFL, currentFlags | O_NONBLOCK)
        }

        let deadline = Date().addingTimeInterval(max(1, timeoutSeconds))
        var collected = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)

        while true {
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 {
                throw RPCError(code: "auth_timeout", message: "Timed out waiting for privileged helper to finish")
            }
            let pollMs = Int32(min(250, max(10, Int((remaining * 1000).rounded(.up)))))
            var pfd = pollfd(fd: fd, events: Int16(POLLIN | POLLHUP | POLLERR), revents: 0)
            let pr = Darwin.poll(&pfd, 1, pollMs)
            if pr < 0 {
                if errno == EINTR { continue }
                throw RPCError(code: "auth_failed", message: "poll() failed: \(String(cString: Darwin.strerror(errno)))")
            }
            if pr == 0 {
                continue
            }

            while true {
                let n = Darwin.read(fd, &buffer, buffer.count)
                if n > 0 {
                    collected.append(contentsOf: buffer[0..<n])
                    continue
                }
                if n == 0 {
                    return String(data: collected, encoding: .utf8) ?? ""
                }
                if errno == EAGAIN || errno == EWOULDBLOCK {
                    if (pfd.revents & Int16(POLLHUP | POLLERR)) != 0 {
                        return String(data: collected, encoding: .utf8) ?? ""
                    }
                    break
                }
                if errno == EINTR { continue }
                throw RPCError(code: "auth_failed", message: "read() failed: \(String(cString: Darwin.strerror(errno)))")
            }
        }
    }

    private static func runViaOsascriptFallback(
        toolPath: String,
        arguments: [String],
        prompt: String,
        timeoutSeconds: TimeInterval
    ) -> Result<Void, Error> {
        let script = appleScriptFallbackCommand(toolPath: toolPath, arguments: arguments, prompt: prompt)
        do {
            let (status, stdout, stderr) = try runProcessWithTimeout(
                executablePath: "/usr/bin/osascript",
                arguments: ["-e", script],
                timeoutSeconds: timeoutSeconds
            )
            if status != 0 {
                let combined = [stderr, stdout].filter { !$0.isEmpty }.joined(separator: "\n")
                if combined.contains(resultPrefix) {
                    return parseHelperOutput(combined).mapError { $0 as Error }
                }
                if combined.contains("-128") {
                    return .failure(RPCError(code: "auth_canceled", message: "Administrator authorization was canceled"))
                }
                let detail = combined.trimmingCharacters(in: .whitespacesAndNewlines)
                return .failure(RPCError(code: "auth_failed", message: detail.isEmpty ? "Authorization failed" : detail))
            }
            return parseHelperOutput(stdout).mapError { $0 as Error }
        } catch {
            return .failure(error)
        }
    }

    static func runProcessWithTimeout(
        executablePath: String,
        arguments: [String],
        timeoutSeconds: TimeInterval
    ) throws -> (status: Int32, stdout: String, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executablePath)
        proc.arguments = arguments
        proc.standardInput = FileHandle.nullDevice

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        let exitSem = DispatchSemaphore(value: 0)
        proc.terminationHandler = { _ in
            exitSem.signal()
        }

        try proc.run()
        try? outPipe.fileHandleForWriting.close()
        try? errPipe.fileHandleForWriting.close()

        let outDone = DispatchSemaphore(value: 0)
        let errDone = DispatchSemaphore(value: 0)
        var outData = Data()
        var errData = Data()

        // Drain stdout and stderr concurrently before waiting to prevent 64 KB pipe buffer deadlocks.
        DispatchQueue.global(qos: .utility).async {
            outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            outDone.signal()
        }
        DispatchQueue.global(qos: .utility).async {
            errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            errDone.signal()
        }

        let waited = exitSem.wait(timeout: .now() + max(0.05, timeoutSeconds))
        if waited == .timedOut {
            proc.terminate()
            if exitSem.wait(timeout: .now() + 0.5) == .timedOut {
                let pid = proc.processIdentifier
                if pid > 0 {
                    Darwin.kill(pid, SIGKILL)
                }
                _ = exitSem.wait(timeout: .now() + 0.5)
            }
            try? outPipe.fileHandleForReading.close()
            try? errPipe.fileHandleForReading.close()
            _ = outDone.wait(timeout: .now() + 0.5)
            _ = errDone.wait(timeout: .now() + 0.5)
            throw RPCError(code: "auth_timeout", message: "Timed out waiting for \(executablePath)")
        }

        _ = outDone.wait(timeout: .now() + 2.0)
        _ = errDone.wait(timeout: .now() + 2.0)
        try? outPipe.fileHandleForReading.close()
        try? errPipe.fileHandleForReading.close()

        let stdout = String(data: outData, encoding: .utf8) ?? ""
        let stderr = String(data: errData, encoding: .utf8) ?? ""
        return (proc.terminationStatus, stdout, stderr)
    }

    static func parseHelperOutput(_ raw: String) -> Result<Void, RPCError> {
        let lines = raw
            .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if let marker = lines.last(where: { $0.hasPrefix(resultPrefix) }) {
            let payload = String(marker.dropFirst(resultPrefix.count))
            if payload == "OK" {
                return .success(())
            }
            if payload.hasPrefix("ERR:") {
                let detail = String(payload.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
                return .failure(RPCError(code: "helper_failed", message: detail.isEmpty ? "Service helper failed" : detail))
            }
            return .failure(RPCError(code: "helper_failed", message: payload))
        }

        let tail = lines.suffix(3).joined(separator: " ")
        if tail.isEmpty {
            return .failure(RPCError(code: "helper_failed", message: "Privileged helper exited without status"))
        }
        return .failure(RPCError(code: "helper_failed", message: tail))
    }

    static func mapAuthorizationError(_ status: OSStatus) -> RPCError {
        switch status {
        case errAuthorizationCanceled:
            return RPCError(code: "auth_canceled", message: "Administrator authorization was canceled")
        case errAuthorizationDenied:
            return RPCError(code: "auth_denied", message: "Administrator authorization was denied")
        case errAuthorizationInteractionNotAllowed:
            return RPCError(code: "auth_non_interactive", message: "Administrator authorization prompt cannot be shown")
        default:
            return RPCError(code: "auth_failed", message: "Authorization failed (OSStatus \(status))")
        }
    }

    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func appleScriptEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    static func appleScriptFallbackCommand(toolPath: String, arguments: [String], prompt: String) -> String {
        let shellCommand = ([toolPath] + arguments).map(shellQuote).joined(separator: " ")
        let escapedCmd = appleScriptEscape(shellCommand)
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedPrompt.isEmpty {
            return "do shell script \"\(escapedCmd)\" with administrator privileges"
        }
        let escapedPrompt = appleScriptEscape(trimmedPrompt)
        return "do shell script \"\(escapedCmd)\" with prompt \"\(escapedPrompt)\" with administrator privileges"
    }
}

private final class OnceResumer: @unchecked Sendable {
    private let lock = NSLock()
    private var resumed = false
    private var timedOut = false
    private let continuation: CheckedContinuation<Void, Error>

    init(continuation: CheckedContinuation<Void, Error>) {
        self.continuation = continuation
    }

    var didTimeout: Bool {
        lock.withLock { timedOut }
    }

    func resumeTimeout(error: Error) {
        let shouldResume = lock.withLock { () -> Bool in
            timedOut = true
            guard !resumed else { return false }
            resumed = true
            return true
        }
        if shouldResume {
            continuation.resume(throwing: error)
        }
    }

    func resume(with result: Result<Void, Error>) {
        let shouldResume = lock.withLock { () -> Bool in
            guard !resumed else { return false }
            resumed = true
            return true
        }
        if shouldResume {
            continuation.resume(with: result)
        }
    }
}
