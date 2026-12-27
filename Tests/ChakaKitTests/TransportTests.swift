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
            "baseUrl": "https://cdn.asumi.xyz",
            "title": "asumi",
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
}
