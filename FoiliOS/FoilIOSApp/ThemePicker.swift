import SwiftUI

/// Kept above the tabs so an update never recreates navigation or session state.
@MainActor @Observable
final class FoilAppearance {
    private(set) var finish = FoilTheme.current()

    func select(_ choice: FoilTheme) {
        FoilTheme.save(choice)
        finish = FoilTheme.current()
    }

    var switchTint: Color? { finish.switchTint }
}

struct ThemePicker: View {
    @Environment(FoilAppearance.self) private var appearance
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var showing = false
    @FocusState private var rowFocused: Bool
    @AccessibilityFocusState private var rowAnnounced: Bool
    @AccessibilityFocusState private var announcedOption: FoilTheme?

    var body: some View {
        Button {
            showing = true
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack {
                    title.fixedSize()
                    Spacer(minLength: 8)
                    value.fixedSize()
                }
                VStack(alignment: .leading, spacing: 6) {
                    title
                    value
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets())
        .focused($rowFocused)
        .accessibilityFocused($rowAnnounced)
        .accessibilityLabel("Theme")
        .accessibilityValue(appearance.finish.title)
        .accessibilityHint("Choose the finish for Foil and Foil Keyboard.")
        .accessibilityIdentifier("foil-theme")
        .popover(isPresented: $showing, attachmentAnchor: .point(.top), arrowEdge: .bottom) {
            VStack(spacing: 0) {
                if textSize.isAccessibilitySize {
                    HStack {
                        Text("Theme").font(.headline).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button("Cancel") { showing = false }
                    }.padding()
                }
                options
            }
            .onAppear { announcedOption = appearance.finish }
            .presentationCompactAdaptation(textSize.isAccessibilitySize ? .sheet : .popover)
            .presentationBackground(appearance.finish.canvas)
            .onDisappear {
                announcedOption = nil
                rowFocused = true
                rowAnnounced = true
            }
        }
    }

    private var title: some View {
        HStack(spacing: 16) {
            Image(systemName: "sparkles").frame(width: 24)
            Text("Theme")
        }
    }

    private var value: some View {
        HStack(spacing: 7) {
            ThemePreview(finish: appearance.finish, chip: true)
            Text(appearance.finish.title)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
            Image(systemName: "chevron.up.chevron.down")
                .font(.footnote.weight(.medium))
        }.foregroundStyle(Color(uiColor: appearance.finish == .system ? .secondaryLabel : FoilTheme.secondary))
    }

    private var options: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(FoilTheme.allCases, id: \.self) { finish in
                    option(finish)
                }
            }.padding(6)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(idealWidth: 288)
        .fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: !textSize.isAccessibilitySize)
    }

    private func option(_ finish: FoilTheme) -> some View {
        let selected = appearance.finish == finish
        let selection = appearance.finish == .system ? Color(uiColor: .secondarySystemBackground) : appearance.finish.row
        return Button {
            appearance.select(finish)
            showing = false
        } label: {
            HStack(spacing: 12) {
                if !textSize.isAccessibilitySize { ThemePreview(finish: finish) }
                VStack(alignment: .leading, spacing: 4) {
                    if textSize.isAccessibilitySize { ThemePreview(finish: finish) }
                    Text(finish.title)
                        .font(.body.weight(selected ? .semibold : .regular))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark").font(.body.bold())
                        .foregroundStyle(appearance.finish.accent)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(appearance.finish == .system ? Color.primary : Color(uiColor: FoilTheme.inkColor))
            .background(selected ? selection : .clear, in: .rect(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityFocused($announcedOption, equals: finish)
        .accessibilityLabel(finish.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("foil-theme-\(finish.rawValue)")
    }
}
