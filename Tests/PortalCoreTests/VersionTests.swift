import XCTest
@testable import PortalCore

final class VersionTests: XCTestCase {
    func v(_ s: String) -> DottedVersion { DottedVersion(s)! }

    func testNumericNotLexicographic() { XCTAssertTrue(v("1.10.0") > v("1.9.0")) }
    func testTrailingZerosEqual() {
        XCTAssertEqual(v("1.0"), v("1.0.0"))
        XCTAssertFalse(v("1.0") < v("1.0.0"))
        XCTAssertEqual(v("1.0").hashValue, v("1.0.0").hashValue)
    }
    func testOrdering() {
        XCTAssertTrue(v("0.8.0") < v("1.0.0"))
        XCTAssertTrue(v("3.0.0") > v("2.9.9"))
        XCTAssertTrue(v("1.0.1") > v("1.0"))
    }
    func testInvalidRefused() {
        for s in ["", "1..0", "a.b", "1.0-beta", "-1", " 1.0", "1.2.3.4.5.6.7"] { XCTAssertNil(DottedVersion(s), s) }
    }
}
