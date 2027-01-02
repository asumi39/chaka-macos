import Darwin
import XCTest
@testable import ChakaKit

final class TransportTests: XCTestCase {
    func testStateSnapshotDecodesNativeBackendWireFormat() throws {
        let json = """
        {
          "connected": true,
          "trayState": "proxy_tailnet",
          "mode": "rule",
          "tunnelMode": "system_proxy",
          "selectedNode": "🇺🇸DR-Hysteria2",
          "account": {
            "bound": true,
            "code": "alice",
            "expiresAt": "2027-01-01",
            "baseUrl": "https://example.com",
            "title": "Chaka",
            "configEtag": "\\"deadbeef01234567\\"",
            "updateIntervalSecs": 86400,
            "lastRefreshUnix": 1798383000,
            "quota": {
              "uploadBytes": 1073741824,
              "downloadBytes": 2147483648,
              "totalBytes": 214748364800,
              "expireUnix": 1800000000
            },
            "dailyTraffic": [
              { "day": "2026-12-27", "uploadBytes": 500, "downloadBytes": 1500 }
            ]
          },
          "groups": [
            {
              "id": "us_direct",
              "label": "United States",
              "nodes": [
                {
                  "name": "🇺🇸DR-Hysteria2",
                  "title": "Hysteria2",
                  "subtitle": "Fast UDP",
                  "region": "us",
                  "regionFlag": "🇺🇸",
                  "tier": "direct",
                  "protocol": "hysteria2",
                  "encrypted": false,
                  "delayMs": 142
                }
              ]
            }
          ],
          "tailnets": [
            {
              "id": "home-abcd",
              "name": "Home",
              "driver": "embedded",
              "acceptRoutes": true,
              "active": true,
              "status": "connected"
            }
          ],
          "activeTailnetId": "home-abcd",
          "systemTailscaleAvailable": false,
          "updatedAtUnix": 1798383005
        }
        """
        let snap = try JSONDecoder().decode(StateSnapshot.self, from: Data(json.utf8))
        XCTAssertTrue(snap.connected)
        XCTAssertEqual(snap.trayState, .proxyTailnet)
        XCTAssertEqual(snap.account.displayName, "alice")
        XCTAssertEqual(snap.account.dailyTraffic?.count, 1)
        XCTAssertEqual(snap.selectedNodeItem?.displayTitle, "Hysteria2")
        XCTAssertEqual(snap.activeTailnet?.name, "Home")
        XCTAssertEqual(snap.account.quota.totalLabel, "200.0 GB")
    }

    func testStateSnapshotDecodesUpdateInfoRequiredAndAvailable() throws {
        let json = """
        {
          "connected": false,
          "trayState": "off",
          "mode": "rule",
          "tunnelMode": "system_proxy",
          "selectedNode": "",
          "account": {
            "bound": true,
            "quota": { "uploadBytes": 0, "downloadBytes": 0, "totalBytes": 0, "expireUnix": 0 }
          },
          "groups": [],
          "tailnets": [],
          "systemTailscaleAvailable": false,
          "update": {
            "status": "update_required",
            "currentVersion": "0.2.0",
            "latestVersion": "0.3.1",
            "minVersion": "0.3.0",
            "downloadUrl": "https://example.com/Chaka-0.3.1.dmg",
            "source": "backend",
            "autoCheck": true
          },
          "updatedAtUnix": 1798383005
        }
        """
        let snap = try JSONDecoder().decode(StateSnapshot.self, from: Data(json.utf8))
        XCTAssertEqual(snap.update?.status, .updateRequired)
        XCTAssertEqual(snap.update?.displayMinVersion, "v0.3.0")
        XCTAssertEqual(snap.update?.displayLatestVersion, "v0.3.1")
        XCTAssertEqual(snap.update?.actionURL?.absoluteString, "https://example.com/Chaka-0.3.1.dmg")
    }

    func testStateSnapshotDecodesAnnouncementAndClamping() throws {
        let json = """
        {
          "connected": false,
          "trayState": "off",
          "mode": "rule",
          "tunnelMode": "system_proxy",
          "selectedNode": "",
          "account": {
            "bound": true,
            "quota": { "uploadBytes": 0, "downloadBytes": 0, "totalBytes": 0, "expireUnix": 0 }
          },
          "groups": [],
          "tailnets": [],
          "systemTailscaleAvailable": false,
          "announcement": {
            "id": "ann-test-1",
            "title": "Notice",
            "url": "https://notice.example.com/h5",
            "dismissible": true,
            "once": true,
            "width": 999,
            "height": 200
          },
          "updatedAtUnix": 1798383005
        }
        """
        let snap = try JSONDecoder().decode(StateSnapshot.self, from: Data(json.utf8))
        let ann = try XCTUnwrap(snap.announcement)
        XCTAssertEqual(ann.id, "ann-test-1")
        XCTAssertEqual(ann.validURL?.absoluteString, "https://notice.example.com/h5")
        XCTAssertEqual(ann.resolvedWidth, 720)
        XCTAssertEqual(ann.resolvedHeight, 340)
        XCTAssertFalse(ann.isExpired)
    }

    func testVersionInfoAndHelperInfoDecodeAndEquality() throws {
        let verJSON = """
        {
          "coreVersion": "0.2.0",
          "protocolVersion": "1.0",
          "minMihomoVersion": "1.19.13",
          "kernelMode": "mihomo/v1.19.36",
          "binarySha256": "deadbeef",
          "pid": 4321
        }
        """
        let ver = try JSONDecoder().decode(VersionInfo.self, from: Data(verJSON.utf8))
        XCTAssertEqual(ver.binarySha256, "deadbeef")
        XCTAssertEqual(ver.pid, 4321)

        let makeSnap: (String, Int64) throws -> StateSnapshot = { status, ts in
            let s = """
            {
              "connected": false,
              "trayState": "off",
              "mode": "rule",
              "tunnelMode": "system_proxy",
              "selectedNode": "",
              "account": {
                "bound": true,
                "quota": { "uploadBytes": 0, "downloadBytes": 0, "totalBytes": 0, "expireUnix": 0 }
              },
              "groups": [],
              "tailnets": [],
              "systemTailscaleAvailable": false,
              "helper": {
                "status": "\(status)",
                "installed": true,
                "upToDate": \(status == "ready"),
                "mihomoVersion": "v1.19.36"
              },
              "updatedAtUnix": \(ts)
            }
            """
            return try JSONDecoder().decode(StateSnapshot.self, from: Data(s.utf8))
        }

        let ready1 = try makeSnap("ready", 100)
        let ready2 = try makeSnap("ready", 200)
        let outdated = try makeSnap("outdated", 200)
        let legacy = try makeSnap("legacy", 200)

        XCTAssertTrue(ready1.isSemanticallyEqual(to: ready2))
        XCTAssertFalse(ready1.isSemanticallyEqual(to: outdated))
        XCTAssertFalse(ready1.helper?.needsUpgrade ?? true)
        XCTAssertTrue(outdated.helper?.needsUpgrade ?? false)
        XCTAssertTrue(legacy.helper?.needsUpgrade ?? false)
    }

    func testLiveDaemonSocketRoundTripWhenConfigured() async throws {
        guard let sock = ProcessInfo.processInfo.environment["CHAKA_E2E_SOCKET"], !sock.isEmpty else {
            throw XCTSkip("Set CHAKA_E2E_SOCKET to run cross-language Go <-> Swift IPC test")
        }
        let transport = DaemonSocketTransport(socketPath: sock)
        let info = try await transport.version()
        XCTAssertEqual(info.protocolVersion, "1.0")

        let initial = try await transport.fetchState()
        XCTAssertEqual(initial.trayState, .off)

        let added = try await transport.addEmbeddedTailnet(
            AddEmbeddedTailnetParams(name: "SwiftE2E", hostname: "chaka-mac", acceptRoutes: true)
        )
        XCTAssertEqual(added.name, "SwiftE2E")

        let switched = try await transport.switchTailnet(id: added.id)
        XCTAssertEqual(switched.activeTailnetId, added.id)

        let cleared = try await transport.disconnectTailnet()
        XCTAssertNil(cleared.activeTailnetId)
    }

    func testSendShutdownAndKernelStopSync() throws {
        let missingSock = "/tmp/ck-missing-\(UUID().uuidString.prefix(8)).sock"
        XCTAssertFalse(DaemonSocketTransport.sendShutdownSync(socketPath: missingSock, timeoutSeconds: 1))
        XCTAssertFalse(DaemonSocketTransport.sendKernelStopSync(socketPath: missingSock, timeoutSeconds: 1))

        let sockPath = "/tmp/ck-test-\(UUID().uuidString.prefix(8)).sock"
        defer { Darwin.unlink(sockPath) }

        let serverFD = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        XCTAssertGreaterThanOrEqual(serverFD, 0)
        defer { Darwin.close(serverFD) }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(sockPath.utf8)
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            raw.initializeMemory(as: UInt8.self, repeating: 0)
            for (i, b) in bytes.enumerated() { raw[i] = b }
        }
        Darwin.unlink(sockPath)
        let bound = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.bind(serverFD, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        XCTAssertEqual(bound, 0)
        XCTAssertEqual(Darwin.listen(serverFD, 4), 0)

        let ready = expectation(description: "server handled two requests")
        let queue = DispatchQueue(label: "ck.test.unix")
        queue.async {
            for _ in 0..<2 {
                let clientFD = Darwin.accept(serverFD, nil, nil)
                guard clientFD >= 0 else { continue }
                var buf = [UInt8](repeating: 0, count: 1024)
                _ = Darwin.read(clientFD, &buf, buf.count)
                let reply = Array("{\"id\":\"ok\",\"version\":\"1.0\",\"result\":{\"ok\":true}}\n".utf8)
                _ = reply.withUnsafeBytes { raw in
                    Darwin.write(clientFD, raw.baseAddress, raw.count)
                }
                Darwin.close(clientFD)
            }
            ready.fulfill()
        }

        XCTAssertTrue(DaemonSocketTransport.sendShutdownSync(socketPath: sockPath, timeoutSeconds: 2))
        XCTAssertTrue(DaemonSocketTransport.sendKernelStopSync(socketPath: sockPath, timeoutSeconds: 2))
        wait(for: [ready], timeout: 3.0)
    }

    func testLogsResultDecodesAndClientLogBufferWraps() throws {
        let json = """
        {
          "entries": [
            { "seq": 1, "time": "2027-01-02T15:30:00.000Z", "level": "info", "source": "core", "message": "started" }
          ],
          "nextSeq": 1,
          "logLevel": "info",
          "stats": {
            "coreVersion": "0.2.0",
            "goos": "darwin",
            "goarch": "arm64",
            "pid": 1234,
            "uptimeSeconds": 10,
            "heapAllocBytes": 1048576,
            "heapSysBytes": 4194304,
            "numGC": 3,
            "goroutines": 12,
            "gomaxprocs": 4,
            "uploadBytes": 100,
            "downloadBytes": 200,
            "connections": 2,
            "mobileMode": false
          }
        }
        """
        let res = try JSONDecoder().decode(LogsResult.self, from: Data(json.utf8))
        XCTAssertEqual(res.entries?.count, 1)
        XCTAssertEqual(res.entries?.first?.source, "core")
        XCTAssertEqual(res.stats?.coreVersion, "0.2.0")
        XCTAssertEqual(res.stats?.pid, 1234)

        let buf = ClientLogBuffer(capacity: 3)
        buf.append(level: "info", message: "a")
        buf.append(level: "warn", message: "b")
        buf.append(level: "error", message: "c")
        buf.append(level: "debug", message: "d")
        let snap = buf.snapshot()
        XCTAssertEqual(snap.map(\.message), ["b", "c", "d"])
        XCTAssertEqual(snap.first?.source, "client")
        buf.clear()
        XCTAssertTrue(buf.snapshot().isEmpty)
    }
}
