import XCTest
@testable import FoilIOS

@MainActor
final class TestFlightReadinessTests: XCTestCase {
    func testPolicyAvailableOfflineAndCoversBothRoutes() throws {
        let text = try XCTUnwrap(PrivacyPolicyView.policy)
        for section in text.components(separatedBy: "\n\n") {
            let lines = section.split(separator: "\n", maxSplits: 1)
            XCTAssertEqual(lines.count, 2, "Every section needs a heading and body")
            XCTAssertLessThan(lines.first?.count ?? 100, 70)
        }
        for detail in ["Mac", "Groq", "Full Access", "storage", "deletion", "Keychain", "microphone", "WebKit", "Use app", "Dictate in place"] {
            XCTAssertTrue(text.localizedCaseInsensitiveContains(detail), detail)
        }
    }

    func testConsoleTranscriptionAndRetryAlwaysAskFirst() {
        for action in [FoilAppPrimaryAction.createTranscript, .retryTranscript] {
            var requests = 0
            FoilContentCommandRouter.perform(action, bridge: FoilKeyboardBridge(),
                                             audioCapture: AudioCaptureController(),
                                             requestTranscription: { requests += 1 }, refresh: {})
            XCTAssertEqual(requests, 1)
        }
    }

    func testAppAndKeyboardDeclarePrivateAndSharedPreferences() throws {
        let keyboard = try XCTUnwrap(Bundle.main.builtInPlugInsURL).appendingPathComponent("Foil Keyboard.appex")
        for bundle in [Bundle.main.bundleURL, keyboard] {
            let file = bundle.appendingPathComponent("PrivacyInfo.xcprivacy")
            let data = try Data(contentsOf: file)
            let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            XCTAssertEqual(plist?["NSPrivacyTracking"] as? Bool, false)
            let entries = try XCTUnwrap(plist?["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
            let defaults = entries.first { $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults" }
            let reasons = try XCTUnwrap(defaults?["NSPrivacyAccessedAPITypeReasons"] as? [String])
            XCTAssertEqual(Set(reasons), ["CA92.1", "1C8F.1"])
        }
    }
}
