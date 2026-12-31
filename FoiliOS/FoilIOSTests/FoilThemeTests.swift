import SwiftUI
import XCTest
@testable import FoilIOS

@MainActor
final class FoilThemeTests: XCTestCase {
    func testSystemUsesNativeSurfacesAndLetsIOSStyleSwitches() {
        let finish = FoilTheme.system
        XCTAssertNil(finish.switchTint)
        let surfaces: [(Color, UIColor)] = [
            (finish.canvas, .systemBackground), (finish.grouped, .systemGroupedBackground),
            (finish.row, .secondarySystemGroupedBackground), (finish.separator, .separator),
            (finish.headerText, .label), (finish.accent, .systemBlue)
        ]
        for style in [UIUserInterfaceStyle.light, .dark] {
            var environment = EnvironmentValues()
            environment.colorScheme = style == .dark ? .dark : .light
            for (actual, expected) in surfaces {
                XCTAssertEqual(actual.resolve(in: environment), Color(uiColor: expected).resolve(in: environment))
            }
            for contrast in [UIAccessibilityContrast.normal, .high] {
                let traits = UITraitCollection {
                    $0.userInterfaceStyle = style
                    $0.accessibilityContrast = contrast
                }
                checkContrast(.white, FoilTheme.systemAction.resolvedColor(with: traits))
            }
        }
    }

    func testStableIDsAndFallbacks() throws {
        let name = "tests.foil.theme.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertEqual(FoilTheme.allCases.map(\.rawValue), ["ink", "brushed", "folded", "chrome", "system"])
        XCTAssertEqual(FoilTheme.allCases.map(\.title), ["Ink", "Brushed Aluminum", "Folded Foil", "Black Chrome", "System"])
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

    func testContrastAcrossAllFinishesInBothAppearances() {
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
            for stop in FoilTheme.foldedStops(dark: style == .dark) {
                checkContrast(ink, stop)
            }
            for stop in FoilTheme.chromeStops(dark: style == .dark) {
                checkContrast(.white, stop)
            }
            for stop in FoilTheme.chromeButtonStops(dark: style == .dark) {
                checkContrast(FoilTheme.color(0x060607), stop)
            }
            for finish in FoilTheme.allCases {
                if let track = finish.switchTrack?.resolvedColor(with: traits) {
                    checkContrast(.white, track, minimum: 3)
                    checkContrast(track, FoilTheme.side.resolvedColor(with: traits), minimum: 3)
                } else {
                    XCTAssertEqual(finish, .system)
                }
                let palette = KeyboardPalette(theme: finish, traits: traits)
                checkContrast(palette.keyText.resolvedColor(with: traits), palette.key.resolvedColor(with: traits))
                checkContrast(.white, palette.stop)
                checkContrast(palette.micIcon.resolvedColor(with: traits), palette.micFill.resolvedColor(with: traits))
                checkContrast(palette.detail.resolvedColor(with: traits), palette.face.resolvedColor(with: traits))
            }
        }
    }

    func testKeyboardTextAgainstMetalAndKeyFills() throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let dark = style == .dark
            let key = UIButton.keyboardTextKey()
            for finish in FoilTheme.allCases {
                let palette = KeyboardPalette(theme: finish, traits: traits)
                let faceStops: [UIColor] = switch finish {
                case .ink, .system: [palette.face]
                case .brushed: FoilTheme.brushedStops(dark: dark)
                case .folded: FoilTheme.foldedStops(dark: dark)
                case .chrome: FoilTheme.chromeStops(dark: dark)
                }
                for stop in faceStops {
                    checkContrast(palette.mutedShortcut, stop.resolvedColor(with: traits))
                }
                palette.styleKey(key)
                let keyFill = palette.key.resolvedColor(with: traits)
                checkContrast(try XCTUnwrap(key.titleColor(for: .highlighted)), keyFill)
                palette.styleAction(key)
                let fills = finish == .chrome || finish == .folded ? FoilTheme.chromeButtonStops(dark: dark) : [keyFill]
                for fill in fills {
                    checkContrast(try XCTUnwrap(key.titleColor(for: .highlighted)), fill)
                }
            }
        }
    }

    func testClearAndDiscardStayLegibleWhilePressed() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let keyboard = TestKeyboard()
        window.addSubview(keyboard.view)
        defer { keyboard.view.removeFromSuperview() }
        let button = keyboard.clear
        for theme in FoilTheme.allCases {
            for style in [UIUserInterfaceStyle.light, .dark] {
                for contrast in [UIAccessibilityContrast.normal, .high] {
                    window.overrideUserInterfaceStyle = style
                    window.traitOverrides.accessibilityContrast = contrast
                    window.layoutIfNeeded()
                    keyboard.applyTheme(theme)
                    let traits = button.traitCollection
                    let fill = try XCTUnwrap(button.backgroundColor).resolvedColor(with: traits)
                    for pressed in [false, true] {
                        button.isHighlighted = pressed
                        let label = try XCTUnwrap(button.currentTitleColor).resolvedColor(with: traits)
                        checkContrast(label, fill)
                    }
                    button.isHighlighted = false
                }
            }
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
