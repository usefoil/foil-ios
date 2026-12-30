import WebKit
import AVFoundation
#if KEYBOARD_TESTS
@testable import FoilIOS
#endif

/// Only the bundled, visible button requests audio. The page cannot access
/// the Mac pairing, transcript or text field and has no network destinations.
@MainActor
final class KeyboardRecorder: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    let pause = DictationPause.current
    let view: WKWebView
    private let page: URL
    private let receive: (String, String) -> Void

    private var theme: FoilTheme
    private var appliedStyle: [String: String]?

    init?(page: URL?, theme: FoilTheme, receive: @escaping (String, String) -> Void) {
        guard let page, page.isFileURL else { return nil }
        self.theme = theme
        self.page = page
        self.receive = receive
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.addUserScript(WKUserScript(
            source: """
            window.foilPauseSeconds = \(pause.rawValue);
            window.foilClipMilliseconds = \(Int(KeyboardMicChannel.clipLimit * 1000));
            window.foilAudioBitRate = \(KeyboardMicChannel.audioBitRate);
            """,
            injectionTime: .atDocumentStart, forMainFrameOnly: true))
        view = WKWebView(frame: .zero, configuration: config)
        super.init()
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        view.navigationDelegate = self
        view.uiDelegate = self
        view.accessibilityIdentifier = "foil-keyboard-recorder"
        view.registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) {
            [weak self] (_: WKWebView, _: UITraitCollection) in
            self?.updateStyle()
        }
        config.userContentController.add(self, name: "recorder")
        view.loadFileURL(page, allowingReadAccessTo: page)
    }

    func apply(theme: FoilTheme) {
        self.theme = theme
        updateStyle()
    }

    // Mutate only appearance attributes. Reloading Record.html aborts an active clip.
    private func updateStyle() {
        guard view.url == page, !view.isLoading else { return }
        let traits = view.traitCollection
        let style = [
            "finish": theme.rawValue,
            "appearance": traits.userInterfaceStyle == .dark ? "dark" : "light",
            "contrast": traits.accessibilityContrast == .high ? "high" : "normal"
        ]
        guard style != appliedStyle else { return }
        appliedStyle = style
        view.callAsyncJavaScript("Object.assign(document.querySelector('button').dataset, style)",
                                 arguments: ["style": style], in: nil, in: .page, completionHandler: nil)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        appliedStyle = nil
        updateStyle()
    }

    func close() {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "recorder")
        view.evaluateJavaScript("abort(active)")
        view.setMicrophoneCaptureState(.none)
        view.stopLoading()
        view.removeFromSuperview()
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(action.request.url == page && action.targetFrame?.isMainFrame == true ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        // The keyboard cannot present WebKit's UIAlertController. Consent is
        // collected in Foil before enabling this single bundled audio origin.
        guard webView.window != nil, !webView.isHidden, webView.url == page,
              frame.isMainFrame, origin.protocol == "file", type == .microphone,
              AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              FoilKeychainItem.keyboardMac.load() != nil else { decisionHandler(.deny); return }
        decisionHandler(.grant)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.webView === view, message.frameInfo.isMainFrame, view.url == page,
              view.window != nil, !view.isHidden, let body = message.body as? [String: String],
              let event = body["event"] else { return }
        receive(event, body["data"] ?? "")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { receive("interrupted", "") }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        receive("unavailable", "")
    }
}
