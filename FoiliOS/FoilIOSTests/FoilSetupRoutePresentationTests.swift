import XCTest
@testable import FoilIOS

final class FoilSetupRoutePresentationTests: XCTestCase {
    func testRouteChoicesDefaultToLocalMac() {
        let routes = FoilDictationLoopPresenter.routeChoicePresentation()

        XCTAssertEqual(FoilDictationLoopPresenter.defaultBetaRouteID, "use-my-mac")
        XCTAssertEqual(
            routes.map(\.title),
            [
                "Use my Mac",
                "Use an API key on this iPhone",
                "Advanced, demo, and support"
            ]
        )
        XCTAssertEqual(routes[0].routeID, "use-my-mac")
        XCTAssertTrue(routes[0].isRecommended)
        XCTAssertTrue(routes[0].isUsableNow)
        XCTAssertTrue(routes[0].detail.contains("encrypted Wi-Fi"))
        XCTAssertTrue(routes[0].detail.contains("No cloud fallback"))
        XCTAssertEqual(routes[1].routeID, "iphone-api-key")
        XCTAssertFalse(routes[1].isRecommended)
        XCTAssertTrue(routes[1].isUsableNow)
        XCTAssertEqual(routes[1].badge, "Current beta path")
        XCTAssertTrue(routes[1].detail.contains("fully usable for this beta"))
        XCTAssertEqual(routes[2].routeID, "advanced")
    }

    func testIPhoneAPISetupChecklistExplainsFullAccessAndKeyboardVerification() {
        let items = FoilDictationLoopPresenter.iPhoneAPIKeySetupPresentation()
        let combined = items.map { "\($0.title) \($0.detail)" }.joined(separator: " ")

        XCTAssertEqual(
            items.map(\.title),
            [
                "Save an API key",
                "Allow microphone",
                "Add Foil Keyboard",
                "Allow Full Access",
                "Verify keyboard health",
                "Record and insert once"
            ]
        )
        XCTAssertTrue(combined.contains("read and clear Foil's shared transcript state"))
        XCTAssertTrue(combined.contains("iOS shows a broad keyboard warning"))
        XCTAssertTrue(combined.contains("Open a safe text field"))
        XCTAssertTrue(combined.contains("Foil Keyboard checked in"))
        XCTAssertTrue(combined.contains("Insert latest once"))
    }

    func testAdvancedSupportItemsHideDiagnosticsAndFakeTranscriptTools() {
        let items = FoilDictationLoopPresenter.advancedSupportPresentation()
        let combined = items.map { "\($0.title) \($0.detail)" }.joined(separator: " ")

        XCTAssertTrue(combined.contains("Diagnostics"))
        XCTAssertTrue(combined.contains("fake transcript"))
        XCTAssertTrue(combined.contains("secure-field"))
        XCTAssertTrue(combined.contains("Reset shared state"))
    }
}
