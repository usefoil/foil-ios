import SwiftUI
import VisionKit

struct MacInvitationScanner: UIViewControllerRepresentable {
    enum ScanResult: Equatable {
        case invitation(String), demo, unrecognized

        init(_ payload: String?) {
            guard let payload else { self = .unrecognized; return }
            if (try? WiFiInvitation(code: payload)) != nil {
                self = .invitation(payload)
            } else if let object = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any],
                      object["protocol"] as? String == "foil.localBridge" {
                self = .demo
            } else {
                self = .unrecognized
            }
        }
    }

    @Binding var hint: String
    let finish: (String?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(hint: $hint, finish: finish) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])],
                                                recognizesMultipleItems: false, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        guard !controller.isScanning, !context.coordinator.finished else { return }
        do { try controller.startScanning() }
        catch { Task { @MainActor in context.coordinator.complete(nil) } }
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
        controller.delegate = nil
    }

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        @Binding private var hint: String
        private let finish: (String?) -> Void
        private(set) var finished = false
        init(hint: Binding<String>, finish: @escaping (String?) -> Void) {
            _hint = hint
            self.finish = finish
        }

        func complete(_ code: String?) {
            guard !finished else { return }
            finished = true
            finish(code)
        }

        func dataScanner(_ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            recognize(addedItems, scanner: scanner)
        }

        func dataScanner(_ scanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            recognize(updatedItems, scanner: scanner)
        }

        private func recognize(_ items: [RecognizedItem], scanner: DataScannerViewController) {
            guard !finished else { return }
            for case let .barcode(item) in items {
                guard let payload = item.payloadStringValue else { continue }
                switch ScanResult(payload) {
                case .invitation(let code):
                    complete(code)
                    scanner.stopScanning()
                    return
                case .demo:
                    hint = "That’s the Local Bridge demo. On your Mac, open Settings → iPhone Dictation → Pair iPhone."
                case .unrecognized:
                    hint = "Use the QR code with a countdown in Foil → Settings → iPhone Dictation on your Mac."
                }
            }
        }

        func dataScanner(_ scanner: DataScannerViewController,
                         becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            complete(nil)
        }
    }
}
