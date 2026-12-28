import Foundation
import XCTest
@testable import ChakaKit

final class LaunchPreferencesTests: XCTestCase {
    func testDefaultsAreEnabledWhenUnset() {
        let suite = "xyz.asumi.chaka.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertTrue(LaunchPreferences.isLaunchAtLoginEnabled(defaults: defaults))
        XCTAssertTrue(LaunchPreferences.isSilentLaunchEnabled(defaults: defaults))
        defaults.set(false, forKey: LaunchPreferences.launchAtLoginKey)
        XCTAssertFalse(LaunchPreferences.isLaunchAtLoginEnabled(defaults: defaults))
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
        XCTAssertTrue(LaunchPreferences.shouldStartSilently(arguments: ["Chaka", "--silent"], silentLaunchEnabled: false, hasBoundAccountOnDisk: false))
        XCTAssertTrue(LaunchPreferences.shouldStartSilently(arguments: ["Chaka"], silentLaunchEnabled: true, hasBoundAccountOnDisk: true))
        XCTAssertFalse(LaunchPreferences.shouldStartSilently(arguments: ["Chaka"], silentLaunchEnabled: true, hasBoundAccountOnDisk: false))
        XCTAssertFalse(LaunchPreferences.shouldStartSilently(arguments: ["Chaka"], silentLaunchEnabled: false, hasBoundAccountOnDisk: true))
    }
}
