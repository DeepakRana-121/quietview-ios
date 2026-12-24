import SwiftUI
import WebKit

/// Owns the one web page of the app and its ad blocker.
@MainActor @Observable
final class Browser {
    static let home = URL(string: "https://m.youtube.com")!
    static let shared = Browser()

    let adBlocker: AdBlocker
    let webView: WKWebView

    private init() {
        let adBlocker = AdBlocker()
        let configuration = WKWebViewConfiguration()
        // Must be set before the web view is made, or the ad blocker cannot see the page
        configuration.webExtensionController = adBlocker.controller
        let webView = WKWebView(frame: .zero, configuration: configuration)
        adBlocker.window = ExtensionWindow(webView: webView)
        self.adBlocker = adBlocker
        self.webView = webView
    }

    func load(_ url: URL) {
        webView.load(URLRequest(url: url))
    }
}

/// Shows a web page in SwiftUI.
struct BrowserView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}
