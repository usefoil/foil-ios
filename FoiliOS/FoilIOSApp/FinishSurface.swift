import SwiftUI

extension EnvironmentValues {
    @Entry var foilFinish = FoilTheme.ink
}

extension FoilTheme {
    var accent: Color { Color(uiColor: self == .system ? .systemBlue : Self.inkColor) }
    var canvas: Color { Color(uiColor: self == .system ? .systemBackground : Self.paper) }
    var grouped: Color { Color(uiColor: self == .system ? .systemGroupedBackground : Self.paper) }
    var row: Color { Color(uiColor: self == .system ? .secondarySystemGroupedBackground : Self.side) }
    var separator: Color { Color(uiColor: self == .system ? .separator : Self.rule) }
    var switchTint: Color? { switchTrack.map { Color(uiColor: $0) } }

    var headerText: Color {
        switch self {
        case .system: Color(uiColor: .label)
        case .brushed: .black
        case .chrome: .white
        case .ink, .folded: Color(uiColor: Self.inkColor)
        }
    }

    var actionText: Color {
        switch self {
        case .system, .brushed: .white
        case .chrome, .folded: .black
        case .ink: Color(uiColor: Self.paper)
        }
    }
}

/// Metals are confined to headers and actions so text and transcripts stay on paper.
struct FinishSurface: View {
    let finish: FoilTheme
    var action = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let dark = scheme == .dark
        switch finish {
        case .system:
            if action { Color(uiColor: FoilTheme.systemAction) } else { finish.row }
        case .ink:
            Color(uiColor: action ? FoilTheme.inkColor : FoilTheme.paper)
        case .brushed where action:
            gradient([0x292930, 0x070708].map(FoilTheme.color))
        case .brushed:
            BrushedSurface()
        case .folded:
            folds(dark: dark && !action)
        case .chrome where action:
            gradient(FoilTheme.chromeButtonStops(dark: dark))
        case .chrome:
            gradient(FoilTheme.chromeStops(dark: dark), start: .topLeading, end: .bottomTrailing)
        }
    }

    @ViewBuilder private func gradient(_ colors: [UIColor], start: UnitPoint = .top, end: UnitPoint = .bottom) -> some View {
        if contrast == .increased {
            Color(uiColor: action && finish == .chrome ? .white : .black)
        } else {
            LinearGradient(colors: colors.map { Color(uiColor: $0) }, startPoint: start, endPoint: end)
        }
    }

    @ViewBuilder private func folds(dark: Bool) -> some View {
        if contrast == .increased {
            dark ? Color.black : Color.white
        } else {
            let colors = FoilTheme.foldedStops(dark: dark).map { Color(uiColor: $0) }
            Canvas { context, size in
                let w = size.width, h = size.height
                let point = CGPoint(x: w * 0.67, y: h * 0.46)
                let edges = [CGPoint.zero, CGPoint(x: w * 0.28, y: 0), CGPoint(x: w * 0.81, y: 0),
                             CGPoint(x: w, y: 0), CGPoint(x: w, y: h * 0.72), CGPoint(x: w, y: h),
                             CGPoint(x: w * 0.46, y: h), CGPoint(x: 0, y: h)]
                for index in edges.indices {
                    let a = edges[index], b = edges[(index + 1) % edges.count]
                    let face = Path { path in
                        path.move(to: point)
                        path.addLine(to: a)
                        path.addLine(to: b)
                        path.closeSubpath()
                    }
                    let shades = Gradient(colors: [colors[index], colors[(index + 3) % colors.count]])
                    context.fill(face, with: .linearGradient(shades, startPoint: a, endPoint: b))
                }
            }.background(colors[0])
        }
    }
}

struct FinishAction: ButtonStyle {
    @Environment(\.foilFinish) private var finish
    @Environment(\.isEnabled) private var enabled
    @Environment(\.controlSize) private var size
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: finish == .folded ? 11 : 25, style: .continuous)
        configuration.label
            .fontWeight(.semibold)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .frame(minHeight: size == .large ? 50 : 44)
            .foregroundStyle(finish.actionText)
            .background { FinishSurface(finish: finish, action: true).clipShape(shape) }
            .overlay {
                shape.strokeBorder(Color(uiColor: FoilTheme.inkColor), lineWidth: contrast == .increased ? 2 : 1)
            }
            .contentShape(shape)
            .opacity(enabled ? (configuration.isPressed ? 0.72 : 1) : 0.48)
    }
}

private struct FoilForm: ViewModifier {
    @Environment(\.foilFinish) private var finish

    func body(content: Content) -> some View {
        content.scrollContentBackground(.hidden).background(finish.grouped)
    }
}

private struct ProminentAction: ViewModifier {
    @Environment(\.foilFinish) private var finish

    func body(content: Content) -> some View {
        if finish == .system {
            content.buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Color(uiColor: FoilTheme.systemAction))
        } else {
            content.buttonStyle(FinishAction())
        }
    }
}

extension View {
    func foilForm() -> some View {
        modifier(FoilForm())
    }

    func studioProminent() -> some View {
        modifier(ProminentAction())
    }

    func finishHeader(_ finish: FoilTheme, radius: CGFloat = 20) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return foregroundStyle(finish.headerText)
            .background { FinishSurface(finish: finish).clipShape(shape) }
            .overlay {
                if finish != .system {
                    shape.strokeBorder(Color(uiColor: finish == .ink ? FoilTheme.inkColor : FoilTheme.edge))
                        .allowsHitTesting(false)
                }
            }
    }
}
