import AppIntents
import SwiftUI
import UIKit

/// A launch action lives only in this app process. Opening Foil normally or
/// switching back after a cancelled launch cannot replay an activation.
@MainActor @Observable
final class SessionShortcut {
    static let shared = SessionShortcut()
    static let action = "com.neonwatty.FoilIOS.start-mic-session"

    struct Request: Equatable {
        let id = UUID()
        let issued: Date
        var keyboard: KeyboardMicChannel.SessionRequest?

        func isFresh(at now: Date) -> Bool {
            keyboard?.isFresh(at: now) ?? (0..<10).contains(now.timeIntervalSince(issued))
        }
    }

    private(set) var pending: Request?

    @discardableResult
    func request(_ action: String, now: Date = Date()) -> Bool {
        guard action == Self.action else { return false }
        pending = Request(issued: now)
        return true
    }

    func accept(_ request: KeyboardMicChannel.SessionRequest, now: Date = Date()) {
        guard request.isFresh(at: now) else { return }
        pending = Request(issued: request.sent, keyboard: request)
    }

    func consume(_ id: UUID, now: Date = Date()) -> Request? {
        guard let pending, pending.id == id else { return nil }
        self.pending = nil
        return pending.isFresh(at: now) ? pending : nil
    }

    func cancel() { pending = nil }
}

final class FoilAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = FoilSceneDelegate.self
        return configuration
    }
}

final class FoilSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let action = options.shortcutItem { SessionShortcut.shared.request(action.type) }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        completionHandler(SessionShortcut.shared.request(shortcutItem.type))
    }
}

struct StartFoilSession: AppIntent {
    static let title: LocalizedStringResource = "Start Five-Minute Mic Session"
    static let description = IntentDescription("Open Foil and keep the mic active for five minutes. Tap the keyboard mic to dictate using your paired computer.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication
    static var openAppWhenRun: Bool { true }
    // Xcode 16 lacks IntentModes even when the property is availability-gated.
    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }
    #endif

    @MainActor func perform() async throws -> some IntentResult {
        SessionShortcut.shared.request(SessionShortcut.action)
        return .result()
    }
}

struct FoilShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartFoilSession(), phrases: [
            "Start a five minute mic session in \(.applicationName)",
            "Start \(.applicationName) dictation"
        ], shortTitle: "Start 5-Minute Mic", systemImageName: "mic.fill")
    }
}

extension ContentView {
    func activateShortcut(_ request: SessionShortcut.Request) async {
        let shortcut = SessionShortcut.shared
        defer { _ = shortcut.consume(request.id) }
        while transcription.checkingMac && request.isFresh(at: Date()) {
            do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
        }
        refresh()
        guard !Task.isCancelled, shortcut.pending == request, request.isFresh(at: Date()),
              UIApplication.shared.applicationState == .active,
              selectedRouteID == FoilDictationLoopPresenter.macRouteID,
              transcription.useMac, transcription.mac != nil, transcription.macRetryURL == nil,
              microphone == .allowed, keyboardHealth.fullAccessState == .enabled,
              session.status == nil, !session.starting, !showingTools,
              !audioCapture.isRecording, transcription.status != "Transcribing",
              snapshot.insertableTranscript() == nil else { return }
        #if DEBUG
        if request.keyboard != nil { showingSession = true }
        #endif
        await session.arm(provider: transcription, shortcut: request)
    }
}
