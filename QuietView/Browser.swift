import SwiftUI
import WebKit

/// Owns the one web page of the app.
@MainActor @Observable
final class Browser {
    static let home = URL(string: "https://m.youtube.com")!

    let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())

    func load(_ url: URL) {
        webView.load(URLRequest(url: url))
    }
}

/// Shows the web page in SwiftUI.
struct BrowserView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}
