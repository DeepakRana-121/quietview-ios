import AVFAudio
import Combine
import SwiftUI
import WebKit

/// Owns the one web page of the app and its ad blocker.
@MainActor @Observable
final class Browser: NSObject {
    static let home = URL(string: "https://m.youtube.com")!
    static let shared = Browser()

    let adBlocker = AdBlocker()
    let webView: WKWebView
    /// From 0 to 1 while a page loads.
    private(set) var progress: Double?
    /// Why the page could not be shown.
    private(set) var problem: String?

    @ObservationIgnored private var retryURL = Browser.home
    @ObservationIgnored private var lastCrash = Date.distantPast
    @ObservationIgnored private var subscriptions: [AnyCancellable] = []

    private override init() {
        let configuration = WKWebViewConfiguration()
        // Must be set before the web view is made, or the ad blocker cannot see the page
        configuration.webExtensionController = adBlocker.controller
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        // Without this, websites do not see a full browser, and Google refuses the sign-in
        configuration.applicationNameForUserAgent = "Version/\(UIDevice.current.systemVersion) Safari/604.1"
        let script = try! String(contentsOf: Bundle.main.url(forResource: "page", withExtension: "js")!, encoding: .utf8)
        configuration.userContentController.addUserScript(
            WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()

        adBlocker.window = ExtensionWindow(webView: webView)
        // Sound goes on in the background and with the silent switch on
        try? AVAudioSession.sharedInstance().setCategory(.playback)

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        // No white flash in the dark theme
        webView.isOpaque = false
        webView.backgroundColor = UIColor(named: "Background")

        let refresh = UIRefreshControl()
        refresh.addAction(UIAction { [webView] _ in webView.reload() }, for: .valueChanged)
        webView.scrollView.refreshControl = refresh

        webView.publisher(for: \.isLoading)
            .combineLatest(webView.publisher(for: \.estimatedProgress))
            .sink { [unowned self] isLoading, value in
                progress = isLoading ? value : nil
                if !isLoading { refresh.endRefreshing() }
            }
            .store(in: &subscriptions)
        // YouTube opens a Short without loading a new page
        webView.publisher(for: \.url)
            .compactMap { $0.flatMap(withoutShorts) }
            .sink { [webView] video in webView.evaluateJavaScript("location.replace('\(video)')") }
            .store(in: &subscriptions)
    }

    func load(_ url: URL) {
        problem = nil
        webView.load(URLRequest(url: url))
    }

    func retry() {
        load(retryURL)
    }

    func clearData() async {
        await WKWebsiteDataStore.default().removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        load(Self.home)
    }
}

extension Browser: WKNavigationDelegate, WKUIDelegate {
    /// WebKit's own value "allow without trying app link": the page stays here even if the YouTube app is installed.
    private static let allowInApp = WKNavigationActionPolicy(rawValue: WKNavigationActionPolicy.allow.rawValue + 2)!

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, action.targetFrame?.isMainFrame != false else { return .allow }
        if let video = withoutShorts(url) {
            load(video)
            return .cancel
        }
        if opensInApp(url) { return Self.allowInApp }
        if url.scheme == "https" || url.scheme == "http" { await UIApplication.shared.open(url) }
        return .cancel
    }

    /// The app has one page, so a link for a new tab opens in the same page.
    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = action.request.url { load(url) }
        return nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        // Other errors here only mean that another page took over
        guard let error = error as? URLError, error.code != .cancelled else { return }
        retryURL = error.failingURL ?? Self.home
        let noInternet: [URLError.Code] = [
            .notConnectedToInternet, .dataNotAllowed, .networkConnectionLost, .timedOut,
            .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
        ]
        problem = noInternet.contains(error.code)
            ? "No internet.\nCheck your Wi-Fi or mobile data, then try again."
            : "This page could not be opened (error \(error.errorCode))."
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if lastCrash.timeIntervalSinceNow > -10 {
            retryURL = webView.url ?? Self.home
            problem = "This page keeps closing.\nWait a moment, then try again."
        } else {
            webView.reload()
        }
        lastCrash = .now
    }
}

/// Shows a web page in SwiftUI.
struct BrowserView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}
