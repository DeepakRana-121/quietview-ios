import WebKit

/// Shows the app to the extension as one normal window with one tab.
@MainActor
final class ExtensionWindow: NSObject, WKWebExtensionWindow {
    private let tab: ExtensionTab

    init(webView: WKWebView) {
        tab = ExtensionTab(webView: webView)
        super.init()
        tab.window = self
    }

    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] { [tab] }

    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? { tab }
}

/// The web page as a tab. Apple reads its address, title and loading state from the web view.
@MainActor
final class ExtensionTab: NSObject, WKWebExtensionTab {
    private let webView: WKWebView
    weak var window: ExtensionWindow?

    init(webView: WKWebView) {
        self.webView = webView
    }

    func webView(for context: WKWebExtensionContext) -> WKWebView? { webView }

    func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { window }
}
