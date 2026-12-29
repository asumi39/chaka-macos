import Foundation
import XCTest
@testable import ChakaKit

final class LaunchPreferencesTests: XCTestCase {
    func testDefaultsAreDisabledBeforeSignInAndEnabledWhenBound() {
        let suite = "xyz.asumi.chaka.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertFalse(LaunchPreferences.hasExplicitLaunchAtLogin(defaults: defaults))
        XCTAssertFalse(LaunchPreferences.hasExplicitSilentLaunch(defaults: defaults))
        XCTAssertFalse(LaunchPreferences.isLaunchAtLoginEnabled(defaults: defaults, hasBoundAccount: false))
        XCTAssertFalse(LaunchPreferences.isSilentLaunchEnabled(defaults: defaults, hasBoundAccount: false))

        XCTAssertTrue(LaunchPreferences.isLaunchAtLoginEnabled(defaults: defaults, hasBoundAccount: true))
        XCTAssertTrue(LaunchPreferences.isSilentLaunchEnabled(defaults: defaults, hasBoundAccount: true))

        defaults.set(false, forKey: LaunchPreferences.launchAtLoginKey)
        defaults.set(false, forKey: LaunchPreferences.silentLaunchKey)
        XCTAssertTrue(LaunchPreferences.hasExplicitLaunchAtLogin(defaults: defaults))
        XCTAssertTrue(LaunchPreferences.hasExplicitSilentLaunch(defaults: defaults))
        XCTAssertFalse(LaunchPreferences.isLaunchAtLoginEnabled(defaults: defaults, hasBoundAccount: true))
        XCTAssertFalse(LaunchPreferences.isSilentLaunchEnabled(defaults: defaults, hasBoundAccount: true))

        defaults.set(true, forKey: LaunchPreferences.launchAtLoginKey)
        defaults.set(true, forKey: LaunchPreferences.silentLaunchKey)
        XCTAssertTrue(LaunchPreferences.isLaunchAtLoginEnabled(defaults: defaults, hasBoundAccount: false))
        XCTAssertTrue(LaunchPreferences.isSilentLaunchEnabled(defaults: defaults, hasBoundAccount: false))
    }

    func testEnablePostSignInDefaultsIfUnsetPreservesExplicitChoices() {
        let suite = "xyz.asumi.chaka.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        // If OS autostart registration fails, only silentLaunch is persisted.
        XCTAssertTrue(LaunchPreferences.enablePostSignInDefaultsIfUnset(defaults: defaults, allowLaunchAtLogin: false))
        XCTAssertFalse(LaunchPreferences.hasExplicitLaunchAtLogin(defaults: defaults))
        XCTAssertTrue(LaunchPreferences.hasExplicitSilentLaunch(defaults: defaults))
        XCTAssertFalse(LaunchPreferences.isLaunchAtLoginEnabled(defaults: defaults, hasBoundAccount: false))
        XCTAssertTrue(LaunchPreferences.isSilentLaunchEnabled(defaults: defaults, hasBoundAccount: false))

        // Retry with allowLaunchAtLogin: true enables launchAtLogin without changing silentLaunch.
        XCTAssertTrue(LaunchPreferences.enablePostSignInDefaultsIfUnset(defaults: defaults, allowLaunchAtLogin: true))
        XCTAssertTrue(LaunchPreferences.hasExplicitLaunchAtLogin(defaults: defaults))
        XCTAssertTrue(LaunchPreferences.isLaunchAtLoginEnabled(defaults: defaults, hasBoundAccount: false))

        // Subsequent call is a no-op.
        XCTAssertFalse(LaunchPreferences.enablePostSignInDefaultsIfUnset(defaults: defaults, allowLaunchAtLogin: true))

        // Explicit false values are never overwritten.
        defaults.set(false, forKey: LaunchPreferences.launchAtLoginKey)
        defaults.set(false, forKey: LaunchPreferences.silentLaunchKey)
        XCTAssertFalse(LaunchPreferences.enablePostSignInDefaultsIfUnset(defaults: defaults, allowLaunchAtLogin: true))
        XCTAssertFalse(LaunchPreferences.isLaunchAtLoginEnabled(defaults: defaults, hasBoundAccount: true))
        XCTAssertFalse(LaunchPreferences.isSilentLaunchEnabled(defaults: defaults, hasBoundAccount: true))
    }

    func testLaunchAgentWriteRemoveAndSkipNonApp() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("chaka-la-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let mgr = LaunchAgentManager(agentsDir: tmp)

        // Non-.app path is safely skipped
        let skipped = try mgr.syncLaunchAgent(enabled: true, bundlePath: "/tmp/ChakaMacOS")
        XCTAssertFalse(skipped)
        XCTAssertFalse(FileManager.default.fileExists(atPath: mgr.plistURL.path))

        // Valid .app path writes LaunchAgent plist with --silent & RunAtLoad
        let wrote = try mgr.syncLaunchAgent(enabled: true, bundlePath: "/Applications/Chaka.app")
        XCTAssertTrue(wrote)
        let data = try Data(contentsOf: mgr.plistURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        )
        XCTAssertEqual(plist["Label"] as? String, LaunchPreferences.launchAgentLabel)
        XCTAssertEqual(plist["RunAtLoad"] as? Bool, true)
        XCTAssertEqual(plist["KeepAlive"] as? Bool, false)
        XCTAssertEqual(plist["LimitLoadToSessionType"] as? String, "Aqua")
        XCTAssertEqual(
            plist["ProgramArguments"] as? [String],
            ["/usr/bin/open", "-a", "/Applications/Chaka.app", "--args", "--silent"]
        )

        // Disable removes plist cleanly
        let removed = try mgr.syncLaunchAgent(enabled: false, bundlePath: "/Applications/Chaka.app")
        XCTAssertTrue(removed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: mgr.plistURL.path))
    }

    func testShouldStartSilentlyMatrix() {
        XCTAssertFalse(LaunchPreferences.shouldStartSilently(arguments: ["Chaka", "--silent"], silentLaunchEnabled: false, hasBoundAccountOnDisk: false))
        XCTAssertFalse(LaunchPreferences.shouldStartSilently(arguments: ["Chaka", "--silent"], silentLaunchEnabled: false, hasBoundAccountOnDisk: true))
        XCTAssertFalse(LaunchPreferences.shouldStartSilently(arguments: ["Chaka", "--silent"], silentLaunchEnabled: true, hasBoundAccountOnDisk: false))
        XCTAssertTrue(LaunchPreferences.shouldStartSilently(arguments: ["Chaka", "--silent"], silentLaunchEnabled: true, hasBoundAccountOnDisk: true))

        XCTAssertFalse(LaunchPreferences.shouldStartSilently(arguments: ["Chaka"], silentLaunchEnabled: false, hasBoundAccountOnDisk: false))
        XCTAssertFalse(LaunchPreferences.shouldStartSilently(arguments: ["Chaka"], silentLaunchEnabled: false, hasBoundAccountOnDisk: true))
        XCTAssertFalse(LaunchPreferences.shouldStartSilently(arguments: ["Chaka"], silentLaunchEnabled: true, hasBoundAccountOnDisk: false))
        XCTAssertTrue(LaunchPreferences.shouldStartSilently(arguments: ["Chaka"], silentLaunchEnabled: true, hasBoundAccountOnDisk: true))
    }

    @MainActor
    func testAppStoreAutoEnablesStartupPreferencesAfterSignIn() async throws {
        let suite = "xyz.asumi.chaka.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("chaka-store-la-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let mgr = LaunchAgentManager(agentsDir: tmp)
        let transport = MockTransport()

        let store = AppStore(
            transport: transport,
            defaults: defaults,
            launchAgentManager: mgr,
            bundlePath: "/Applications/Chaka.app",
            hasBoundAccountOnDisk: false
        )

        // Fresh unbound store keeps both startup options disabled and writes no plist.
        XCTAssertFalse(store.launchAtLogin)
        XCTAssertFalse(store.silentLaunch)
        XCTAssertFalse(FileManager.default.fileExists(atPath: mgr.plistURL.path))

        // Failed sign-in leaves both disabled, unset, and without a plist.
        transport.shouldFailBind = true
        let failed = await store.bindAccount("bad-pass")
        XCTAssertFalse(failed)
        XCTAssertFalse(store.launchAtLogin)
        XCTAssertFalse(store.silentLaunch)
        XCTAssertFalse(LaunchPreferences.hasExplicitLaunchAtLogin(defaults: defaults))
        XCTAssertFalse(LaunchPreferences.hasExplicitSilentLaunch(defaults: defaults))
        XCTAssertFalse(FileManager.default.fileExists(atPath: mgr.plistURL.path))

        // Successful sign-in auto-enables, persists, and writes the LaunchAgent plist.
        transport.shouldFailBind = false
        let bound = await store.bindAccount("valid-pass")
        XCTAssertTrue(bound)
        XCTAssertTrue(store.launchAtLogin)
        XCTAssertTrue(store.silentLaunch)
        XCTAssertTrue(LaunchPreferences.hasExplicitLaunchAtLogin(defaults: defaults))
        XCTAssertTrue(LaunchPreferences.hasExplicitSilentLaunch(defaults: defaults))
        XCTAssertTrue(FileManager.default.fileExists(atPath: mgr.plistURL.path))

        // Explicit user opt-outs remove the plist and survive subsequent sign-ins.
        store.setLaunchAtLogin(false)
        store.silentLaunch = false
        XCTAssertFalse(FileManager.default.fileExists(atPath: mgr.plistURL.path))

        let rebound = await store.bindAccount("valid-pass-again")
        XCTAssertTrue(rebound)
        XCTAssertFalse(store.launchAtLogin)
        XCTAssertFalse(store.silentLaunch)
        XCTAssertFalse(FileManager.default.fileExists(atPath: mgr.plistURL.path))
    }
}

private final class MockTransport: CoreTransport, @unchecked Sendable {
    var shouldFailBind = false

    func call<P: Encodable & Sendable, R: Decodable & Sendable>(
        method: String,
        params: P?
    ) async throws -> R {
        _ = params
        if method == "account.bind" {
            if shouldFailBind {
                throw RPCError(code: "bind_failed", message: "Invalid access pass")
            }
            guard let typed = try Self.decodeSnapshot(bound: true) as? R else {
                throw RPCError(code: "type_mismatch", message: "Unexpected return type")
            }
            return typed
        }
        if method == "state.get" {
            guard let typed = try Self.decodeSnapshot(bound: false) as? R else {
                throw RPCError(code: "type_mismatch", message: "Unexpected return type")
            }
            return typed
        }
        throw RPCError(code: "unsupported", message: "Unexpected method: \(method)")
    }

    private static func decodeSnapshot(bound: Bool) throws -> StateSnapshot {
        let json = """
        {
          "connected": false,
          "trayState": "off",
          "mode": "rule",
          "tunnelMode": "system_proxy",
          "selectedNode": "",
          "account": {
            "bound": \(bound ? "true" : "false"),
            "quota": { "uploadBytes": 0, "downloadBytes": 0, "totalBytes": 0, "expireUnix": 0 }
          },
          "groups": [],
          "tailnets": [],
          "systemTailscaleAvailable": false,
          "updatedAtUnix": 1798383005
        }
        """
        return try JSONDecoder().decode(StateSnapshot.self, from: Data(json.utf8))
    }
}
