import XCTest
@testable import FoilIOS

@MainActor
final class FoilThemeTests: XCTestCase {
    func testStableIDsAndFallbacks() throws {
        let name = "tests.foil.theme.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertEqual(FoilTheme.allCases.map(\.rawValue), ["ink", "brushed", "folded", "chrome"])
        XCTAssertEqual(FoilTheme.allCases.map(\.title), ["Ink", "Brushed Aluminum", "Folded Foil", "Black Chrome"])
        XCTAssertEqual(FoilTheme.read(from: nil, phone: true), .ink)
        XCTAssertEqual(FoilTheme.read(from: defaults, phone: true), .ink)
        for invalid: Any in ["studio", "unknown", "", 1, ["brushed"]] {
            defaults.set(invalid, forKey: FoilTheme.key)
            XCTAssertEqual(FoilTheme.read(from: defaults, phone: true), .ink)
        }
        for theme in FoilTheme.allCases {
            defaults.set(theme.rawValue, forKey: FoilTheme.key)
            XCTAssertEqual(FoilTheme.read(from: defaults, phone: true), theme)
            XCTAssertEqual(FoilTheme.read(from: defaults, phone: false), .ink)
        }
    }

    func testSelectionRoundTripsThroughAppGroupAndDoesNotWriteOnTablet() throws {
        let store = try XCTUnwrap(UserDefaults(suiteName: FoilIOSConstants.appGroupIdentifier))
        let previous = store.object(forKey: FoilTheme.key)
        defer { store.set(previous, forKey: FoilTheme.key) }
        store.set("brushed", forKey: FoilTheme.key)
        let appearance = FoilAppearance()
        let phone = UIDevice.current.userInterfaceIdiom == .phone
        XCTAssertEqual(FoilTheme.canChoose, phone)
        XCTAssertEqual(appearance.finish, phone ? .brushed : .ink)
        for choice in FoilTheme.allCases {
            appearance.select(choice)
            XCTAssertEqual(appearance.finish, phone ? choice : .ink)
            XCTAssertEqual(store.string(forKey: FoilTheme.key), phone ? choice.rawValue : "brushed")
            XCTAssertEqual(FoilAppearance().finish, appearance.finish)
        }
    }

    func testContrastInBothAppearancesAndAcrossAluminumStops() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let paper = FoilTheme.paper.resolvedColor(with: traits)
            let ink = FoilTheme.inkColor.resolvedColor(with: traits)
            let secondary = FoilTheme.secondary.resolvedColor(with: traits)
            for surface in [paper, FoilTheme.side.resolvedColor(with: traits)] {
                checkContrast(ink, surface)
                checkContrast(secondary, surface)
            }
            for stop in FoilTheme.brushedStops(dark: style == .dark) {
                checkContrast(FoilTheme.color(0x0C0D10), stop)
            }
            for finish in [FoilTheme.ink, .brushed] {
                let track = finish.switchTrack.resolvedColor(with: traits)
                checkContrast(.white, track, minimum: 3)
                checkContrast(track, FoilTheme.side.resolvedColor(with: traits), minimum: 3)
            }
            let brushed = KeyboardPalette(theme: .brushed, traits: traits)
            checkContrast(brushed.keyText, brushed.key)
            checkContrast(.white, brushed.stop)
            checkContrast(brushed.micIcon, brushed.micFill)
        }
    }

    private func checkContrast(_ text: UIColor, _ fill: UIColor, minimum: CGFloat = 4.5) {
        func luminance(_ color: UIColor) -> CGFloat {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            XCTAssertTrue(color.getRed(&r, green: &g, blue: &b, alpha: &a))
            XCTAssertEqual(a, 1)
            func linear(_ c: CGFloat) -> CGFloat {
                c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        }
        let a = luminance(text), b = luminance(fill)
        XCTAssertGreaterThanOrEqual((max(a, b) + 0.05) / (min(a, b) + 0.05), minimum)
    }
}
