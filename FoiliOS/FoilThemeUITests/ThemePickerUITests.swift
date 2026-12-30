#if targetEnvironment(simulator)
import XCTest
import UIKit

@MainActor
final class ThemePickerUITests: XCTestCase {
    private let app = XCUIApplication()

    private func capture(_ name: String) {
        XCTAssertEqual(app.state, .runningForeground)
        // The app snapshot can remain cropped to its pre-rotation window on iPad.
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "settings-" + name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func openSettings() throws {
        app.launch()
        let settings = app.buttons["Settings"].firstMatch
        guard settings.waitForExistence(timeout: 8) else {
            XCTFail("Settings tab missing")
            return
        }
        settings.tap()
        let permissions = app.buttons["Permissions"].firstMatch
        if !permissions.exists || !permissions.isHittable { app.swipeUp() }
        XCTAssertTrue(permissions.waitForExistence(timeout: 5))
    }

    func testThemePickerSelectionDismissalAndPersistence() throws {
        continueAfterFailure = false
        try openSettings()
        let row = app.buttons["foil-theme"]
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertTrue(app.buttons["Permissions"].firstMatch.isHittable)
            XCTAssertFalse(row.exists)
            let original = XCUIDevice.shared.orientation
            defer { XCUIDevice.shared.orientation = original.isLandscape ? original : .portrait }
            for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
                XCUIDevice.shared.orientation = orientation
                let landscape = orientation == .landscapeLeft
                let rotated = NSPredicate { [app] _, _ in
                    (app.frame.width > app.frame.height) == landscape
                }
                let done = XCTNSPredicateExpectation(predicate: rotated, object: nil)
                XCTAssertEqual(XCTWaiter.wait(for: [done], timeout: 5), .completed)
                if !app.buttons["Permissions"].firstMatch.isHittable { app.swipeUp() }
                XCTAssertTrue(app.buttons["Permissions"].firstMatch.isHittable)
                XCTAssertFalse(row.exists)
                capture(landscape ? "ink-ipad-landscape" : "ink-ipad-portrait")
            }
            return
        }

        let choices = ["ink", "brushed", "folded", "chrome"]
        let titles = ["Ink", "Brushed Aluminum", "Folded Foil", "Black Chrome"]
        let options = choices.map { app.buttons["foil-theme-" + $0] }
        func open(_ x: CGFloat) {
            XCTAssertTrue(row.exists)
            XCTAssertTrue(row.isHittable)
            row.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)).tap()
            XCTAssertTrue(options[0].exists || options[0].waitForExistence(timeout: 4))
        }

        func checkMenu(_ index: Int) {
            XCTAssertEqual(options.map(\.label), titles)
            XCTAssertEqual(options.map(\.isSelected), choices.indices.map { $0 == index })
            let positions = options.map { $0.frame.midY }
            XCTAssertEqual(positions, positions.sorted())
            for option in options {
                XCTAssertTrue(option.isHittable)
                XCTAssertGreaterThanOrEqual(option.frame.height, 44)
            }
        }

        func select(_ index: Int) {
            options[index].tap()
            XCTAssertTrue(options[0].waitForNonExistence(timeout: 4))
            XCTAssertTrue(row.isHittable)
            XCTAssertEqual(row.value as? String, titles[index])
        }

        XCTAssertEqual(row.label, "Theme")
        XCTAssertLessThanOrEqual(row.frame.height, app.buttons["Permissions"].firstMatch.frame.height * 1.6)
        XCTAssertLessThan(row.frame.maxY, app.buttons["Permissions"].firstMatch.frame.midY)
        let initial = try XCTUnwrap(titles.firstIndex(of: row.value as? String ?? ""))
        if initial != 0 {
            open(0.5)
            select(0)
        }
        for index in 0...1 {
            capture(choices[index] + "-selected")
            open(0.06)
            checkMenu(index)
            capture(choices[index] + "-open")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.15)).tap()
            XCTAssertTrue(options[0].waitForNonExistence(timeout: 4))
            XCTAssertEqual(row.value as? String, titles[index])
            XCTAssertTrue(row.isHittable)
            capture(choices[index] + "-dismissed")
            if index == 0 {
                open(0.94)
                select(1)
            }
        }
        app.terminate()
        try openSettings()
        XCTAssertEqual(row.value as? String, "Brushed Aluminum")
        open(0.5)
        checkMenu(1)
        select(initial)
    }
}
#endif
