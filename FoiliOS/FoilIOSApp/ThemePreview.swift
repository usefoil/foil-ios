import SwiftUI

struct BrushedSurface: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let stops = FoilTheme.brushedStops(dark: scheme == .dark)
        if contrast == .increased {
            Color(uiColor: stops[2])
        } else {
            LinearGradient(stops: zip(stops, [0.0, 0.26, 0.39, 0.71, 1.0]).map {
                .init(color: Color(uiColor: $0.0), location: $0.1)
            }, startPoint: .init(x: 0, y: 0.33), endPoint: .init(x: 1, y: 0.67))
            .overlay {
                Canvas { context, size in
                    for y in stride(from: 0, to: size.height, by: 2) {
                        let stripe = CGRect(x: 0, y: y, width: size.width, height: 0.5)
                        context.fill(Path(stripe), with: .color(.white.opacity(0.18)))
                        context.fill(Path(stripe.offsetBy(dx: 0, dy: 0.5)), with: .color(.black.opacity(0.08)))
                    }
                }
            }
        }
    }
}

/// The chip and the larger menu preview are rendered from the same finish.
struct ThemePreview: View {
    let finish: FoilTheme
    var chip = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var edge: Color {
        Color(uiColor: finish == .ink || contrast == .increased ? FoilTheme.inkColor : FoilTheme.edge)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: chip ? .circular : .continuous)
        ZStack {
            face
            if !chip {
                Circle().fill(dial)
                    .overlay {
                        Image(systemName: "mic.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(glyph)
                    }.frame(width: 24, height: 24)
            }
        }
        .frame(width: chip ? 18 : 50, height: chip ? 18 : 36)
        .clipShape(shape)
        .overlay(shape.strokeBorder(edge, lineWidth: contrast == .increased ? 2 : 1))
        .accessibilityHidden(true)
    }

    @ViewBuilder private var face: some View {
        switch finish {
        case .system:
            Color(uiColor: chip ? .systemBlue : .secondarySystemGroupedBackground)
        case .ink:
            if chip {
                LinearGradient(stops: [.init(color: .white, location: 0.49), .init(color: .black, location: 0.51)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            } else {
                Color(uiColor: FoilTheme.paper)
            }
        case .brushed:
            BrushedSurface()
        case .folded:
            let dark = scheme == .dark
            if contrast == .increased {
                Color(uiColor: FoilTheme.side)
            } else {
                AngularGradient(colors: [0.95, 0.71, 0.94, 0.99, 0.72, 0.86, 1, 0.68, 0.95].map {
                    Color(white: dark ? (1 - $0) + 0.035 : $0)
                }, center: .init(x: 0.68, y: 0.45), angle: .degrees(225))
                .overlay {
                    Canvas { context, size in
                        let fold = Path { path in
                            path.move(to: CGPoint(x: 0, y: size.height * 0.84))
                            path.addLine(to: CGPoint(x: size.width * 0.7, y: 0))
                            path.addLine(to: CGPoint(x: size.width, y: size.height * 0.8))
                            path.closeSubpath()
                        }
                        context.fill(fold, with: .color(.black.opacity(0.12)))
                    }
                }
            }
        case .chrome:
            Color(white: 0.07)
                .overlay {
                    if chip {
                        if contrast == .increased { Circle().strokeBorder(.white, lineWidth: 3) }
                        else { Circle().strokeBorder(steel, lineWidth: 3) }
                    }
                }
        }
    }

    private var steel: AngularGradient {
        AngularGradient(colors: [0.68, 1, 0.64, 0.92, 0.62, 1, 0.69, 0.96, 0.68].map {
            Color(white: $0)
        }, center: .center)
    }

    private var dial: AnyShapeStyle {
        switch finish {
        case .system: AnyShapeStyle(Color(uiColor: FoilTheme.systemAction))
        case .ink: AnyShapeStyle(Color(uiColor: FoilTheme.inkColor))
        case .brushed where contrast == .standard:
            AnyShapeStyle(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.03)],
                                        startPoint: .top, endPoint: .bottom))
        case .chrome where contrast == .standard: AnyShapeStyle(steel)
        case .chrome: AnyShapeStyle(.white)
        default: AnyShapeStyle(.black)
        }
    }

    private var glyph: Color {
        switch finish {
        case .ink: Color(uiColor: FoilTheme.paper)
        case .chrome: .black
        default: .white
        }
    }
}
