import AVFoundation
import SwiftUI
import VisionKit

struct MacPairingView: View {
    @Environment(\.foilFinish) private var finish
    @ObservedObject var transcription: TranscriptionController
    @State private var name = Studio.deviceName
    @State private var code = ""
    @State private var message = ""
    @State private var scanning = false
    @State private var showSettingsLink = false
    @State private var scanHint = ""
    @State private var operation: Task<Void, Never>?
    @State private var comparison: Int?
    @State private var confirmingForget = false
    @State private var retry: PairingRetry?

    private var validName: Bool {
        WiFiJoin(name: name, number: 100000).isValid
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let comparison {
                Text("Check the code on your Mac").font(.headline)
                Text(String(comparison)).font(.largeTitle.monospacedDigit().bold()).privacySensitive()
                    .accessibilityIdentifier("mac-comparison")
                Text("Click **Allow connection** on your Mac only if both codes match.")
                Button("Cancel pairing") { operation?.cancel() }
            } else {
                if transcription.mac != nil {
                    Label(transcription.verifiedMac?.summary ?? "Paired Mac", systemImage: "desktopcomputer")
                        .font(.headline)
                    if let checked = transcription.lastMacCheck {
                        Text("Last connected \(checked, style: .relative) ago").font(.caption).foregroundStyle(.secondary)
                    }
                    if let mac = transcription.verifiedMac, mac.activityVersion == 1,
                       let name = mac.phoneName, let tag = mac.phoneTag {
                        Label("\(name) · \(tag)", systemImage: Studio.isPad ? "ipad" : "iphone")
                            .accessibilityIdentifier("mac-phone-label")
                        Button("Identify on Mac", systemImage: "iphone.radiowaves.left.and.right") {
                            connect(nil, identify: true)
                        }
                        .accessibilityIdentifier("mac-identify")
                    }
                    Button("Check connection", systemImage: "arrow.clockwise") { connect(nil) }
                        .accessibilityIdentifier("mac-verify")
                    DisclosureGroup("Change Mac") {
                        pairingControls.padding(.top, 12)
                        Button("Forget Mac", role: .destructive) { confirmingForget = true }
                            .padding(.top, 12)
                    }
                } else {
                    pairingControls
                }
            }
            if !message.isEmpty { Text(message).accessibilityIdentifier("mac-verification") }
            if let retry, retry.isFresh() {
                Button("Retry pairing", systemImage: "arrow.clockwise") {
                    guard retry.isFresh() else { self.retry = nil; return }
                    connect(retry.code, started: retry.started)
                }
                .studioProminent()
                .disabled(!validName)
                .accessibilityIdentifier("mac-pairing-retry")
            }
            if showSettingsLink { FoilSettingsLink() }
        }
        .disabled((operation != nil && comparison == nil) || (transcription.checkingMac && operation == nil))
        .confirmationDialog("Forget this Mac?", isPresented: $confirmingForget, titleVisibility: .visible) {
            Button("Forget Mac", role: .destructive, action: forget)
        } message: {
            Text("You’ll need to pair again to dictate with this Mac.")
        }
        .sheet(isPresented: $scanning) {
            NavigationStack {
                MacInvitationScanner(hint: $scanHint) { value in
                    scanning = false
                    if let value { connect(value) }
                    else { showSettingsLink = true; message = "Camera unavailable. Enter the invitation manually." }
                }
                .safeAreaInset(edge: .bottom) {
                    Text(scanHint)
                        .font(.callout.weight(.medium))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.regularMaterial)
                }
                .navigationTitle("Scan Foil QR code")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { scanning = false }
                    }
                }
            }
        }
        .task(id: retry?.started) {
            guard let retry else { return }
            do { try await Task.sleep(for: .seconds(max(0, 120 - Date().timeIntervalSince(retry.started)))) }
            catch { return }
            self.retry = nil
        }
        .onDisappear { operation?.cancel(); retry = nil }
    }

    private var pairingControls: some View {
        VStack(alignment: .leading, spacing: 18) {
            StudioPairingSteps()
            LabeledContent("Name shown on Mac") {
                TextField(Studio.deviceName, text: $name)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("Name shown on Mac")
            }
            .padding(12)
            .background(finish.row, in: .rect(cornerRadius: 14))
            if !validName { Text("Enter a name with 1–40 characters.") }
            Button(action: startScan) {
                Label("Scan QR code", systemImage: "qrcode.viewfinder").frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .studioProminent()
            .disabled(!validName || transcription.checkingMac)
            .accessibilityIdentifier("mac-scan")
            DisclosureGroup("Pairing options") {
                VStack(alignment: .leading, spacing: 10) {
                    SecureField("Paste invitation from Mac", text: $code)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("mac-pairing-code")
                    Button("Request connection") { connect(code) }
                        .disabled(code.isEmpty || !validName)
                }
                .padding(.top, 10)
            }
        }
    }

    private func startScan() {
        showSettingsLink = false
        retry = nil
        Task {
            guard DataScannerViewController.isSupported,
                  await AVCaptureDevice.requestAccess(for: .video),
                  DataScannerViewController.isAvailable else {
                showSettingsLink = true
                message = "Camera unavailable. Allow camera access in Settings or enter the invitation manually."
                return
            }
            scanHint = "Point at the QR code on your Mac. Allow Local Network access if asked."
            scanning = true
        }
    }

    private func connect(_ invitation: String?, started: Date = Date(), identify: Bool = false) {
        guard operation == nil else { return }
        retry = nil
        showSettingsLink = false
        let join = WiFiJoin(name: name.trimmingCharacters(in: .whitespaces))
        code = ""
        comparison = invitation == nil ? nil : join.number
        message = invitation == nil ? "Checking Wi-Fi…" : ""
        operation = Task {
            defer { operation = nil; comparison = nil }
            do {
                if let invitation {
                    try await transcription.pairMac(code: invitation, request: join)
                } else {
                    try await transcription.verifyMac(identify: identify)
                }
                message = identify ? "Highlighted in iPhone Dictation on your Mac." : "Mac connected."
            } catch _ where Task.isCancelled {
                message = "Pairing canceled."
            } catch WiFiWireError.denied {
                message = "Connection declined. Create a new invitation to try again."
            } catch WiFiWireError.invalidPairing {
                message = "Use a new invitation from iPhone Dictation on your Mac."
            } catch {
                showSettingsLink = true
                if let invitation {
                    retry = PairingRetry(code: invitation, started: started)
                }
                message = "Check Wi-Fi and allow Local Network in Settings. If the code expired, scan a new one."
            }
        }
    }

    private func forget() {
        do {
            try transcription.forgetMac()
            message = "Mac forgotten. Revoke this \(Studio.deviceName) on your Mac to remove its approval."
        } catch { message = "Couldn’t remove the saved Mac." }
    }
}

/// The server enforces the actual expiry. Keep one short-lived, in-memory
/// retry only for connection failures while the iOS permission prompt is up.
struct PairingRetry {
    let code: String
    let started: Date

    func isFresh(at now: Date = Date()) -> Bool {
        (0..<120).contains(now.timeIntervalSince(started))
    }
}
