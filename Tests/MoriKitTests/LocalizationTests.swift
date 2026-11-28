import XCTest
@testable import MoriKitUI

final class LocalizationTests: XCTestCase {
    func testLookupFollowsRequestedLocale() {
        let ja = MoriStrings.lookup("Before", locale: Locale(identifier: "ja"))
        let en = MoriStrings.lookup("Before", locale: Locale(identifier: "en"))
        XCTAssertEqual(en, "Before")
        XCTAssertEqual(ja, "加工前")
        XCTAssertNotEqual(ja, en)
        XCTAssertEqual(MoriStrings(locale: Locale(identifier: "ja_JP")).face(2), "顔 2")
    }

    func testUnknownLanguageFallsBackToEnglish() {
        XCTAssertEqual(MoriStrings.lookup("Before", locale: Locale(identifier: "fr")), "Before")
    }
}
