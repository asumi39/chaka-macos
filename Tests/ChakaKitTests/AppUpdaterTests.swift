import XCTest
@testable import ChakaKit

final class AppUpdaterTests: XCTestCase {
    func testSHA256ValidationAndCanAutoStage() {
        let validHash = String(repeating: "a", count: 64)
        XCTAssertTrue(AppUpdater.isValidSHA256Hex(validHash))
        XCTAssertFalse(AppUpdater.isValidSHA256Hex("short"))
        XCTAssertFalse(AppUpdater.isValidSHA256Hex(String(repeating: "z", count: 64)))
        XCTAssertTrue(AppUpdater.isValidArchiveURL(URL(string: "https://example.com/Chaka-0.3.0.zip")!))
        XCTAssertTrue(AppUpdater.isValidArchiveURL(URL(string: "https://example.com/Chaka-0.3.0.dmg")!))
        XCTAssertFalse(AppUpdater.isValidArchiveURL(URL(string: "http://example.com/Chaka-0.3.0.zip")!))
        XCTAssertFalse(AppUpdater.isValidArchiveURL(URL(string: "https://example.com/notes")!))

        let fm = FileManager.default
        let writableDir = fm.temporaryDirectory.appendingPathComponent("chaka-stage-check-\(UUID().uuidString)", isDirectory: true)
        let fakeBundle = writableDir.appendingPathComponent("Chaka.app", isDirectory: true)
        try? fm.createDirectory(at: fakeBundle, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: writableDir) }

        let withSHA = UpdateInfo(
            status: .updateAvailable,
            currentVersion: "0.2.0",
            latestVersion: "0.3.0",
            minVersion: nil,
            downloadUrl: "https://example.com/Chaka-0.3.0.zip",
            notesUrl: nil,
            releaseNotes: nil,
            sha256: validHash,
            feedUrl: nil,
            source: "backend",
            autoCheck: true,
            checkedAtUnix: nil,
            error: nil
        )
        XCTAssertTrue(AppUpdater.shared.canAutoStage(info: withSHA, bundleURL: fakeBundle))

        let withoutSHA = UpdateInfo(
            status: .updateAvailable,
            currentVersion: "0.2.0",
            latestVersion: "0.3.0",
            minVersion: nil,
            downloadUrl: "https://example.com/Chaka-0.3.0.zip",
            notesUrl: nil,
            releaseNotes: nil,
            sha256: nil,
            feedUrl: nil,
            source: "backend",
            autoCheck: true,
            checkedAtUnix: nil,
            error: nil
        )
        XCTAssertFalse(AppUpdater.shared.canAutoStage(info: withoutSHA, bundleURL: fakeBundle))
        XCTAssertTrue(AppUpdater.shared.canInteractiveInstall(info: withoutSHA, bundleURL: fakeBundle))
    }

    func testVerifyAndStageLocalZipArchive() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("chaka-zip-test-\(UUID().uuidString)", isDirectory: true)
        let appDir = root.appendingPathComponent("src/Chaka.app", isDirectory: true)
        let macOSDir = appDir.appendingPathComponent("Contents/MacOS", isDirectory: true)
        try fm.createDirectory(at: macOSDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>CFBundleIdentifier</key>
            <string>xyz.asumi.chaka</string>
            <key>CFBundleExecutable</key>
            <string>ChakaMacOS</string>
        </dict>
        </plist>
        """
        try plist.write(to: appDir.appendingPathComponent("Contents/Info.plist"), atomically: true, encoding: .utf8)

        let stubScript = "#!/bin/sh\nexit 0\n"
        for name in ["ChakaMacOS", "chaka-daemon"] {
            let exec = macOSDir.appendingPathComponent(name)
            try stubScript.write(to: exec, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: exec.path)
        }

        let zipURL = root.appendingPathComponent("Chaka-0.3.0.zip")
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-c", "-k", "--keepParent", appDir.path, zipURL.path]
        try ditto.run()
        ditto.waitUntilExit()
        XCTAssertEqual(ditto.terminationStatus, 0)

        let realSHA = try XCTUnwrap(DaemonManager.sha256Hex(ofFile: zipURL))
        let badSHA = String(repeating: "f", count: 64)
        let destApp = root.appendingPathComponent("staged/Chaka.app", isDirectory: true)

        XCTAssertThrowsError(
            try AppUpdater.verifyAndStageLocalArchive(archiveURL: zipURL, expectedSHA256: badSHA, destinationAppURL: destApp)
        )
        XCTAssertFalse(fm.fileExists(atPath: destApp.path))

        try AppUpdater.verifyAndStageLocalArchive(archiveURL: zipURL, expectedSHA256: realSHA, destinationAppURL: destApp)
        XCTAssertTrue(fm.fileExists(atPath: destApp.appendingPathComponent("Contents/MacOS/chaka-daemon").path))
    }
}
