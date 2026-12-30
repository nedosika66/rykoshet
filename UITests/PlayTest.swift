import XCTest

final class PlayTest: XCTestCase {
    let app = XCUIApplication()

    /// y відраховано від центру екрана вгору, як у коді гри.
    func tap(_ y: Double, x: Double = 0) {
        let f = app.frame
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + x / f.width, dy: 0.5 - y / f.height)).tap()
        sleep(2)
    }

    func alive() { XCTAssertEqual(app.state, .runningForeground) }

    func testPlay() {
        app.launch()
        sleep(3)
        tap(18); tap(-207, x: 130); tap(-207)
        tap(-134); tap(25); tap(-200)
        tap(-58)
        sleep(3)
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 40, dy: -140)), withVelocity: .fast, thenHoldForDuration: 1)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + (app.frame.width / 2 - 32) / app.frame.width, dy: 81 / app.frame.height)).tap()
        sleep(2)
        alive()
        app.terminate()
        app.launchArguments = ["-bot", "-god"]
        app.launch()
        sleep(70)
        alive()
        app.terminate()
        app.launchArguments = []
        app.launch()
        sleep(4)
        app.terminate()
        for level in [7, 10, 17, 22, 27, 32, 37, 42, 47, 50] {
            app.launchArguments = ["-bot", "-god", "-start\(level)"]
            app.launch()
            sleep(9)
            alive()
            app.terminate()
        }
    }
}
