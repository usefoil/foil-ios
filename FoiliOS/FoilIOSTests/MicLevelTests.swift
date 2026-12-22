import XCTest
@testable import FoilIOS

@MainActor
final class MicLevelTests: XCTestCase {
    func testSilenceSpeechAndClipping() {
        let samples: [Float] = [.nan, -.infinity, 0, 0.0009, 0.004, 0.04, 0.9, 4]
        XCTAssertEqual(samples.map { MicLevel.value(rms: $0) }, [0, 0, 0, 0, 3, 8, 12, 12])
        XCTAssertEqual(MicLevel.value(decibels: -.infinity), 0)
        for index in 0..<5 {
            XCTAssertGreaterThan(MicLevel.height(9, index: index), MicLevel.height(1, index: index))
        }
    }

    func testDisplayDecaysAndResetsBetweenClips() {
        let meter = KeyboardLevelMeter()
        XCTAssertTrue(meter.isHidden)
        meter.display(0)
        let initial = meter.subviews.map { $0.bounds.height }
        meter.display(11)
        XCTAssertFalse(meter.isHidden)
        if !UIAccessibility.isReduceMotionEnabled {
            XCTAssertGreaterThan(meter.subviews.first!.bounds.height, initial[0])
        }
        for _ in 0..<5 { meter.display(0) }
        XCTAssertEqual(meter.subviews.map { $0.bounds.height }, initial)
        meter.display(12)
        meter.display(nil)
        XCTAssertTrue(meter.isHidden)
        meter.display(0)
        XCTAssertEqual(meter.subviews.map { $0.bounds.height }, initial)
    }
}
