import Security
import XCTest
@testable import ChakaKit

final class PrivilegedExecutorTests: XCTestCase {
    func testParseHelperOutput() {
        switch PrivilegedExecutor.parseHelperOutput("log line\nCHAKA_HELPER_RESULT:OK\n") {
        case .success:
            break
        case .failure(let err):
            XCTFail("Expected success, got \(err)")
        }

        switch PrivilegedExecutor.parseHelperOutput("CHAKA_HELPER_RESULT:ERR:launchctl bootstrap failed") {
        case .success:
            XCTFail("Expected failure")
        case .failure(let err):
            XCTAssertEqual(err.code, "helper_failed")
            XCTAssertEqual(err.message, "launchctl bootstrap failed")
        }

        switch PrivilegedExecutor.parseHelperOutput("") {
        case .success:
            XCTFail("Expected failure for empty output")
        case .failure(let err):
            XCTAssertEqual(err.code, "helper_failed")
        }

        switch PrivilegedExecutor.parseHelperOutput("line 1\nline 2\nsomething went wrong\n") {
        case .success:
            XCTFail("Expected failure for missing sentinel")
        case .failure(let err):
            XCTAssertTrue(err.message.contains("something went wrong"))
        }

        switch PrivilegedExecutor.parseHelperOutput("CHAKA_HELPER_RESULT:ERR:first\nCHAKA_HELPER_RESULT:OK\n") {
        case .success:
            break
        case .failure(let err):
            XCTFail("Expected last sentinel to win, got \(err)")
        }
    }

    func testShellQuoteAndAppleScriptFallbackEscaping() {
        XCTAssertEqual(PrivilegedExecutor.shellQuote("/tmp/it's here"), "'/tmp/it'\\''s here'")
        XCTAssertEqual(PrivilegedExecutor.appleScriptEscape("a\"b\\c\nd"), "a\\\"b\\\\c d")

        let script = PrivilegedExecutor.appleScriptFallbackCommand(
            toolPath: "/Applications/My App/ChakaServiceHelper",
            arguments: ["install", "--data-dir", "/Users/o'brien/Library/Application Support/Chaka"],
            prompt: "Install \"Chaka\" helper\\now\nplease"
        )
        XCTAssertTrue(script.contains("with prompt \"Install \\\"Chaka\\\" helper\\\\now please\""))
        XCTAssertTrue(script.contains("with administrator privileges"))
        XCTAssertTrue(script.contains("'/Applications/My App/ChakaServiceHelper'"))
        XCTAssertTrue(script.contains("'/Users/o'\\\\''brien/Library/Application Support/Chaka'"))
    }

    func testMapAuthorizationError() {
        XCTAssertEqual(PrivilegedExecutor.mapAuthorizationError(errAuthorizationCanceled).code, "auth_canceled")
        XCTAssertEqual(PrivilegedExecutor.mapAuthorizationError(errAuthorizationDenied).code, "auth_denied")
        XCTAssertEqual(PrivilegedExecutor.mapAuthorizationError(errAuthorizationInteractionNotAllowed).code, "auth_non_interactive")
        let other = PrivilegedExecutor.mapAuthorizationError(-60001)
        XCTAssertEqual(other.code, "auth_failed")
        XCTAssertTrue(other.message.contains("-60001"))
    }

    func testRunProcessWithTimeoutTerminatesHungCommand() {
        let start = Date()
        do {
            _ = try PrivilegedExecutor.runProcessWithTimeout(
                executablePath: "/bin/sleep",
                arguments: ["10"],
                timeoutSeconds: 0.3
            )
            XCTFail("Expected timeout error")
        } catch let err as RPCError {
            XCTAssertEqual(err.code, "auth_timeout")
            XCTAssertLessThan(Date().timeIntervalSince(start), 2.5)
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testRunProcessWithTimeoutDrainsLargeOutputWithoutDeadlock() throws {
        let result = try PrivilegedExecutor.runProcessWithTimeout(
            executablePath: "/bin/sh",
            arguments: ["-c", "dd if=/dev/zero bs=1024 count=160 2>/dev/null | tr '\\000' 'x'"],
            timeoutSeconds: 5.0
        )
        XCTAssertEqual(result.status, 0)
        XCTAssertGreaterThan(result.stdout.count, 128 * 1024)
    }

    func testAEWPSymbolAvailableOnMacOS() {
        #if os(macOS)
        XCTAssertTrue(PrivilegedExecutor.isAEWPAvailable())
        #endif
    }
}
