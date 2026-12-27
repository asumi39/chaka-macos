import XCTest
@testable import ChakaKit

final class LocalizationTests: XCTestCase {
    func testLanguageResolutionFollowsPreferredOrderAndFallback() {
        XCTAssertEqual(AppLanguage.system.resolve(preferredLanguages: ["en-US"]), .en)
        XCTAssertEqual(AppLanguage.system.resolve(preferredLanguages: ["zh-Hans-CN"]), .zhHans)
        XCTAssertEqual(AppLanguage.system.resolve(preferredLanguages: ["zh-CN"]), .zhHans)
        XCTAssertEqual(AppLanguage.system.resolve(preferredLanguages: ["zh"]), .zhHans)
        XCTAssertEqual(AppLanguage.system.resolve(preferredLanguages: ["zh-Hant-TW"]), .zhHant)
        XCTAssertEqual(AppLanguage.system.resolve(preferredLanguages: ["zh-HK", "en-US"]), .zhHant)
        XCTAssertEqual(AppLanguage.system.resolve(preferredLanguages: ["zh-MO"]), .zhHant)
        XCTAssertEqual(AppLanguage.system.resolve(preferredLanguages: ["ja-JP"]), .en)
        XCTAssertEqual(AppLanguage.system.resolve(preferredLanguages: []), .en)

        XCTAssertEqual(AppLanguage.en.resolve(preferredLanguages: ["zh-Hans-CN"]), .en)
        XCTAssertEqual(AppLanguage.zhHans.resolve(preferredLanguages: ["en-US"]), .zhHans)
        XCTAssertEqual(AppLanguage.zhHant.resolve(preferredLanguages: ["en-US"]), .zhHant)
    }

    func testAllLocaleTablesHaveFullKeyAndPlaceholderParity() {
        let en = L10n.table(for: .en)
        let hans = L10n.table(for: .zhHans)
        let hant = L10n.table(for: .zhHant)

        for key in L10n.Key.allCases {
            let enVal = en[key] ?? ""
            let hansVal = hans[key] ?? ""
            let hantVal = hant[key] ?? ""

            XCTAssertFalse(enVal.isEmpty, "Missing en string for \(key.rawValue)")
            XCTAssertFalse(hansVal.isEmpty, "Missing zh-Hans string for \(key.rawValue)")
            XCTAssertFalse(hantVal.isEmpty, "Missing zh-Hant string for \(key.rawValue)")

            let enSlots = enVal.components(separatedBy: "%@").count - 1
            let hansSlots = hansVal.components(separatedBy: "%@").count - 1
            let hantSlots = hantVal.components(separatedBy: "%@").count - 1
            XCTAssertEqual(enSlots, hansSlots, "Placeholder mismatch (en vs zh-Hans) for \(key.rawValue)")
            XCTAssertEqual(enSlots, hantSlots, "Placeholder mismatch (en vs zh-Hant) for \(key.rawValue)")
        }
    }

    func testRegionAndProtocolMetadataLocalization() {
        let en = L10n(locale: .en)
        let hans = L10n(locale: .zhHans)
        let hant = L10n(locale: .zhHant)

        XCTAssertEqual(en.groupLabel(id: "jp_residential", fallback: "Fallback"), "Japan Residential")
        XCTAssertEqual(hans.groupLabel(id: "jp_residential", fallback: "Fallback"), "日本家宽")
        XCTAssertEqual(hant.groupLabel(id: "jp_residential", fallback: "Fallback"), "日本家寬")
        XCTAssertEqual(hans.groupLabel(id: "unknown_group", fallback: "Custom"), "Custom")

        XCTAssertEqual(en.nodeSubtitle(protocol: "vless-reality", cleanSubtitle: "x"), "TLS Camouflage")
        XCTAssertEqual(hans.nodeSubtitle(protocol: "vless-reality", cleanSubtitle: "x"), "TLS 伪装")
        XCTAssertEqual(hant.nodeSubtitle(protocol: "vless-reality", cleanSubtitle: "x"), "TLS 偽裝")

        XCTAssertEqual(hans.format(.removeTailnetConfirmTitle, "Home"), "移除「Home」？")
        XCTAssertEqual(hant.format(.removeTailnetConfirmTitle, "Home"), "移除「Home」？")
    }
}
