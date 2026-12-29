import Foundation
import XCTest
@testable import ChakaKit

final class AppIdentityTests: XCTestCase {
    func testResolveBundleIDOnlyUsesAppBundles() {
        let nonAppURL = URL(fileURLWithPath: "/tmp/xctest")
        XCTAssertEqual(
            AppIdentity.resolveBundleID(bundleURL: nonAppURL, infoBundleID: "com.example.custom"),
            AppIdentity.defaultBundleID
        )

        let appURL = URL(fileURLWithPath: "/Applications/Chaka.app")
        XCTAssertEqual(
            AppIdentity.resolveBundleID(bundleURL: appURL, infoBundleID: "com.example.custom"),
            "com.example.custom"
        )
        XCTAssertEqual(
            AppIdentity.resolveBundleID(bundleURL: appURL, infoBundleID: "   "),
            AppIdentity.defaultBundleID
        )
        XCTAssertEqual(
            AppIdentity.resolveBundleID(bundleURL: appURL, infoBundleID: nil),
            AppIdentity.defaultBundleID
        )
    }

    func testSelectKernelHelperBackendMatrix() {
        XCTAssertEqual(
            AppIdentity.selectKernelHelperBackend(isDeveloperSigned: true, hasBundledPlist: true),
            .smAppService
        )
        XCTAssertEqual(
            AppIdentity.selectKernelHelperBackend(isDeveloperSigned: true, hasBundledPlist: false),
            .legacyHelper
        )
        XCTAssertEqual(
            AppIdentity.selectKernelHelperBackend(isDeveloperSigned: false, hasBundledPlist: true),
            .legacyHelper
        )
        XCTAssertEqual(
            AppIdentity.selectKernelHelperBackend(isDeveloperSigned: false, hasBundledPlist: true, forceSMAppService: true),
            .smAppService
        )
        XCTAssertEqual(
            AppIdentity.selectKernelHelperBackend(isDeveloperSigned: false, hasBundledPlist: false, forceSMAppService: true),
            .legacyHelper
        )
    }

    func testSMAppServiceApprovalErrorDetection() {
        let approvalErr = NSError(
            domain: "SMAppServiceErrorDomain",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Operation not permitted"]
        )
        XCTAssertTrue(DaemonManager.isSMAppServiceApprovalError(approvalErr))

        let textErr = NSError(
            domain: "OtherDomain",
            code: 42,
            userInfo: [NSLocalizedDescriptionKey: "Item requires approval in Login Items"]
        )
        XCTAssertTrue(DaemonManager.isSMAppServiceApprovalError(textErr))

        let unrelatedErr = NSError(
            domain: "OtherDomain",
            code: 2,
            userInfo: [NSLocalizedDescriptionKey: "Network unreachable"]
        )
        XCTAssertFalse(DaemonManager.isSMAppServiceApprovalError(unrelatedErr))
    }
}
