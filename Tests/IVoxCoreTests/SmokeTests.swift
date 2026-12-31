import XCTest
@testable import IVoxCore

final class SmokeTests: XCTestCase {
    func testModelsCompile() {
        XCTAssertEqual(DeviceKind.shuffle4G.rawValue, "shuffle4G")
    }
}
