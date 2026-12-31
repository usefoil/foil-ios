import SwiftUI

struct PrivacyPolicyView: View {
    @Environment(\.foilFinish) private var finish
    static let policy = Bundle.main.url(forResource: "PrivacyPolicy", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let policy = Self.policy {
                    ForEach(policy.components(separatedBy: "\n\n"), id: \.self) { section in
                        let lines = section.split(separator: "\n", maxSplits: 1)
                        if let heading = lines.first {
                            Text(verbatim: String(heading)).font(.headline).accessibilityAddTraits(.isHeader)
                        }
                        if lines.count == 2 { Text(verbatim: String(lines[1])) }
                    }
                } else {
                    Text("Privacy policy unavailable. Contact the developer through TestFlight.")
                }
                Link("Groq data handling", destination: URL(string: "https://console.groq.com/docs/your-data")!)
            }
            .textSelection(.enabled)
            .padding()
        }
        .background(finish.canvas)
        .navigationTitle("Privacy policy")
        .navigationBarTitleDisplayMode(.inline)
    }
}
