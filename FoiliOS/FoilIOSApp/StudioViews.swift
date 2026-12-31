import SwiftUI

struct StudioBrand: View {
    var finish: FoilTheme = .ink
    private var metal: Bool { finish != .ink && finish != .system }

    var body: some View {
        HStack(spacing: 5) {
            Image(uiImage: Studio.mark).accessibilityHidden(true)
            Text("Foil").font(.headline)
        }
        .foregroundStyle(finish.headerText)
        .padding(.horizontal, metal ? 10 : 0)
        .padding(.vertical, metal ? 5 : 0)
        .background {
            if metal { FinishSurface(finish: finish).clipShape(Capsule()) }
        }
    }
}

struct StudioStatus: Equatable {
    let state: String
    let title: String
    let detail: String
    let connected: Bool
    let compactTitle: String

    init(useMac: Bool, paired: Bool, verified: MacConnection?, failed: Bool) {
        if !useMac {
            (state, title, detail, connected) = ("Setup", "Dictation", "Keyboard and provider options", false)
        } else if !paired {
            (state, title, detail, connected) = ("Set up", "Pair your Mac", "Dictate over Wi-Fi", false)
        } else if failed {
            (state, title, detail, connected) = ("Offline", "Paired Mac", "Check connection", false)
        } else if let verified {
            (state, title, detail, connected) = ("Connected", verified.name, verified.model, true)
        } else {
            (state, title, detail, connected) = ("Checking…", "Paired Mac", "Checking Wi-Fi", false)
        }
        compactTitle = useMac && paired ? state : title
    }

    @MainActor init(_ provider: TranscriptionController) {
        self.init(useMac: provider.useMac, paired: provider.mac != nil,
                  verified: provider.verifiedMac, failed: provider.connectionFailed)
    }
}

struct StudioConnection: View {
    @Environment(\.foilFinish) private var finish
    let status: StudioStatus
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Circle().frame(width: 8, height: 8)
                        Text(status.state).font(.subheadline.weight(.medium))
                    }
                    .fontWeight(.semibold)
                    Text(status.title).font(.title3.bold()).privacySensitive()
                    Text(status.detail).font(.subheadline)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !size.isAccessibilitySize {
                    StudioWave().frame(width: 84, height: 58)
                }
                Image(systemName: "chevron.right").font(.subheadline.weight(.semibold)).opacity(0.75)
            }
            .padding(18)
            .finishHeader(finish)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("studio.connection")
        .accessibilityHint("Open keyboard setup")
    }
}

private struct StudioWave: View {
    @Environment(\.foilFinish) private var finish
    var body: some View {
        Canvas { context, size in
            let heights: [CGFloat] = [10, 20, 37, 24, 58, 80, 64, 32, 74, 96, 48, 68, 35, 21, 38, 18, 9]
            let step = size.width / CGFloat(heights.count)
            for (index, fraction) in heights.enumerated() {
                let height = fraction * size.height / 100
                let rect = CGRect(x: CGFloat(index) * step, y: (size.height - height) / 2,
                                  width: step * 0.56, height: height)
                let color = (finish == .system ? finish.accent : finish.headerText).opacity((7...9).contains(index) ? 1 : 0.6)
                context.fill(Path(roundedRect: rect, cornerRadius: step / 2), with: .color(color))
            }
        }.accessibilityHidden(true)
    }
}

struct StudioPairingArt: View {
    @Environment(\.foilFinish) private var finish
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: Studio.isPad ? "ipad" : "iphone")
                .font(.system(size: 70))
                .overlay { Image(systemName: "qrcode").font(.system(size: 18)) }
            Image(systemName: "wifi").font(.system(size: 26, weight: .medium))
                .symbolRenderingMode(.monochrome)
            Image(systemName: "laptopcomputer")
                .font(.system(size: 74))
                .overlay { Image(uiImage: Studio.mark).scaleEffect(1.4) }
        }
        .frame(maxWidth: .infinity, minHeight: 130)
        .finishHeader(finish)
        .accessibilityHidden(true)
    }
}

struct StudioPairingSteps: View {
    @Environment(\.foilFinish) private var finish
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            step(1, "Connect your \(Studio.deviceName) and Mac to the **same Wi-Fi network**.")
            step(2, "On your Mac, click Foil in the menu bar. Open **Settings** and choose **iPhone Dictation** under Connections.")
            step(3, "Click **Pair iPhone** or **Pair another iPhone**, then scan the QR code here.")
            Text("No pairing button? Start a local model in **Transcription** and enable **Allow iPhone connections** if shown.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(String(number)).font(.subheadline.bold())
                .foregroundStyle(finish.actionText)
                .padding(6).frame(minWidth: 28)
                .background { FinishSurface(finish: finish, action: true).clipShape(Circle()) }
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

struct HistorySearch: ViewModifier {
    @Binding var query: String
    @FocusState private var editing: Bool

    func body(content: Content) -> some View {
        let list = content
            .scrollDismissesKeyboard(.interactively)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search history")
        if #available(iOS 18, *) {
            list.searchFocused($editing)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if editing {
                        Button("Done") { editing = false }
                            .font(.body.weight(.semibold))
                            .studioProminent()
                            .buttonBorderShape(.capsule)
                            .controlSize(.large)
                            .accessibilityIdentifier("history-search-done")
                            .padding(.horizontal).padding(.vertical, 4)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .background(.regularMaterial)
                    }
                }
        } else {
            list
        }
    }
}
