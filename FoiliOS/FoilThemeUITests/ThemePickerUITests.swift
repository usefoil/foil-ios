#if targetEnvironment(simulator)
import XCTest
import UIKit

@MainActor
final class ThemePickerUITests: XCTestCase {
    private let app = XCUIApplication()
    private let choices = ["ink", "brushed", "folded", "chrome", "system"]
    private let titles = ["Ink", "Brushed Aluminum", "Folded Foil", "Black Chrome", "System"]

    private var row: XCUIElement { app.buttons["foil-theme"] }
    private var options: [XCUIElement] { choices.map { app.buttons["foil-theme-" + $0] } }
    private var permissions: XCUIElement { app.buttons["Permissions"].firstMatch }

    private func capture(_ name: String) {
        XCTAssertEqual(app.state, .runningForeground)
        // The app snapshot can remain cropped to its pre-rotation window on iPad.
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "settings-" + name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func showSettings(largeText: Bool = false) {
        let settings = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        let target = UIDevice.current.userInterfaceIdiom == .pad ? permissions : row
        if largeText {
            for _ in 0..<8 {
                if target.exists && target.isHittable && target.frame.maxY < app.frame.maxY - 110 { break }
                app.swipeUp(velocity: .slow)
            }
        } else if !permissions.exists || !permissions.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        XCTAssertTrue(target.isHittable)
    }

    private func checkTabletSettings() {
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
            if !permissions.isHittable { app.swipeUp() }
            XCTAssertTrue(permissions.isHittable)
            XCTAssertFalse(row.exists)
            capture(landscape ? "ink-ipad-landscape" : "ink-ipad-portrait")
        }
    }

    private func currentChoice() throws -> Int {
        try XCTUnwrap(titles.firstIndex(of: row.value as? String ?? ""))
    }

    private func checkRow(_ index: Int) {
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        XCTAssertTrue(row.isHittable)
        XCTAssertTrue(row.isEnabled)
        XCTAssertEqual(row.label, "Theme")
        XCTAssertEqual(row.value as? String, titles[index])
        XCTAssertGreaterThanOrEqual(row.frame.height, 44)
    }

    private func open(_ x: CGFloat) {
        XCTAssertTrue(row.isHittable)
        row.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)).tap()
        XCTAssertTrue(options[0].waitForExistence(timeout: 4))
    }

    private func checkMenu(_ index: Int) {
        XCTAssertEqual(options.map(\.label), titles)
        XCTAssertEqual(options.map(\.isSelected), choices.indices.map { $0 == index })
        let positions = options.map { $0.frame.midY }
        XCTAssertEqual(positions, positions.sorted())
        for option in options {
            XCTAssertTrue(option.isHittable)
            XCTAssertGreaterThanOrEqual(option.frame.height, 44)
        }
    }

    private func select(_ index: Int) {
        options[index].tap()
        XCTAssertTrue(options[0].waitForNonExistence(timeout: 4))
        checkRow(index)
    }

    func testThemePickerSelectionDismissalAndPersistence() throws {
        continueAfterFailure = false
        app.launch()
        showSettings()
        if UIDevice.current.userInterfaceIdiom == .pad {
            checkTabletSettings()
            return
        }

        XCTAssertLessThanOrEqual(row.frame.height, permissions.frame.height * 1.6)
        XCTAssertLessThan(row.frame.maxY, permissions.frame.midY)
        let initial = try currentChoice()
        for index in choices.indices {
            open(0.94)
            select(index)
            capture(choices[index] + "-selected")
            open(0.06)
            checkMenu(index)
            capture(choices[index] + "-open")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.15)).tap()
            XCTAssertTrue(options[0].waitForNonExistence(timeout: 4))
            checkRow(index)
            capture(choices[index] + "-dismissed")
            app.terminate()
            app.launch()
            showSettings()
            checkRow(index)
        }
        open(0.5)
        checkMenu(choices.count - 1)
        select(initial)
    }

    func testLargeTextSettings() throws {
        continueAfterFailure = false
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityExtraLarge.rawValue]
        app.launch()
        showSettings(largeText: true)
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertFalse(row.exists)
            XCTAssertGreaterThan(permissions.frame.height, 52)
            capture("ink-ipad-large")
            return
        }

        let initial = try currentChoice()
        open(0.5)
        select(1)
        // The longest title should wrap or stack when the font grows.
        XCTAssertGreaterThan(row.frame.height, 70)
        XCTAssertGreaterThanOrEqual(row.frame.minX, app.frame.minX)
        XCTAssertLessThanOrEqual(row.frame.maxX, app.frame.maxX)
        capture("brushed-large")
        open(0.5)
        XCTAssertEqual(options.map(\.label), titles)
        XCTAssertEqual(options.map(\.isSelected), choices.indices.map { $0 == 1 })
        XCTAssertTrue(options[1].isHittable)
        XCTAssertGreaterThan(options[1].frame.height, 52)
        capture("brushed-large-open")
        XCTAssertTrue(options[0].isHittable)
        select(0)
        if initial != 0 {
            open(0.5)
            if !options[initial].isHittable { app.swipeUp() }
            select(initial)
        }
    }

    func testHistorySearchAndSetupNavigation() throws {
        continueAfterFailure = false
        app.launch()
        showSettings()
        if UIDevice.current.userInterfaceIdiom == .pad {
            // On iPad search lives in History instead of a standalone tab.
            app.buttons["History"].firstMatch.tap()
            exerciseSearch(tablet: true)
            showSettings()
            XCTAssertFalse(row.exists)
            return
        }

        let initial = try currentChoice()
        for index in choices.indices {
            open(0.5)
            select(index)
            app.buttons["History"].firstMatch.tap()
            let connection = app.buttons["studio.connection"].firstMatch
            XCTAssertTrue(connection.waitForExistence(timeout: 5))
            XCTAssertTrue(connection.isHittable)
            capture(choices[index] + "-history")
            connection.tap()
            // Inspect only the unpaired steps. Never start a scan, request access or pair.
            XCTAssertTrue(app.buttons["mac-scan"].waitForExistence(timeout: 5))
            capture(choices[index] + "-pairing")
            app.navigationBars.buttons["Setup & tools"].firstMatch.tap()
            let tools = app.navigationBars["Setup & tools"]
            XCTAssertTrue(tools.waitForExistence(timeout: 5))
            capture(choices[index] + "-tools")
            tools.buttons["Done"].tap()
            XCTAssertTrue(tools.waitForNonExistence(timeout: 5))
            app.navigationBars.buttons["History"].firstMatch.tap()
            XCTAssertTrue(connection.waitForExistence(timeout: 5))
            app.buttons["Search"].firstMatch.tap()
            exerciseSearch(tablet: false, finish: choices[index])
            showSettings()
            checkRow(index)
        }
        open(0.5)
        select(initial)
    }

    private func exerciseSearch(tablet: Bool, finish: String = "ink") {
        let search = tablet ? app.textFields.firstMatch : app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        let done: XCUIElement
        if #available(iOS 18, *) {
            done = app.buttons["history-search-done"]
        } else {
            done = tablet ? app.buttons["history-search-done"] : app.buttons["Cancel"].firstMatch
        }
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertTrue(done.isHittable)
        capture(finish + "-search")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertTrue(search.isHittable)
    }
}
#endif
