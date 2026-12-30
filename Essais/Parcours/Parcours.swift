import XCTest

final class Parcours: XCTestCase {
    func testOuvre() {
        let application = XCUIApplication()
        application.launch()
        XCTAssertEqual(application.state, .runningForeground)
    }
}
