import XCTest
@testable import BrinkpadCore

final class VersionTests: XCTestCase {
    func testComparesNumbersNotText() throws {
        XCTAssertLessThan(try XCTUnwrap(Version("0.2.9")), try XCTUnwrap(Version("v0.2.10")))
        XCTAssertLessThan(try XCTUnwrap(Version("0.9.9")), try XCTUnwrap(Version("1.0")))
        XCTAssertLessThan(try XCTUnwrap(Version("0.3")), try XCTUnwrap(Version("0.3.1")))
        XCTAssertEqual(Version("v0.3.0"), Version("0.3"))
        XCTAssertFalse(try XCTUnwrap(Version("0.2.2")) < XCTUnwrap(Version("0.2.2")))
    }

    func testDropsThePrefixOfTags() {
        XCTAssertEqual(Version("v0.3.0")?.description, "0.3.0")
    }

    func testRejectsAnythingElse() {
        for text in ["", "v", "dev", "0..3", "0.3-beta", "1.-2", "99999999999999999999", "0.3 <b>"] {
            XCTAssertNil(Version(text), text)
        }
    }

    func testChecksForUpdatesUnlessTurnedOff() throws {
        let decode = { try JSONDecoder().decode(Preferences.self, from: Data(($0 as String).utf8)) }
        XCTAssertTrue(try decode("{}").checksForUpdates)
        XCTAssertFalse(try decode(#"{"checksForUpdates": false}"#).checksForUpdates)
    }
}
