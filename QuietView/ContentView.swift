import SwiftUI

/// The main screen: the web page, covered until the ad blocker is ready.
struct ContentView: View {
    private let browser = Browser.shared

    var body: some View {
        let adBlocker = browser.adBlocker
        ZStack {
            // Hidden behind the web page, iOS may pause a page that is not on the screen
            if let helper = adBlocker.helper {
                BrowserView(webView: helper).accessibilityHidden(true)
            }
            BrowserView(webView: browser.webView)
            if adBlocker.state != .ready {
                SetupView(adBlocker: adBlocker)
            }
        }
        .task { await adBlocker.start() }
        .onChange(of: adBlocker.state) {
            if adBlocker.state == .ready { browser.load(Browser.home) }
        }
    }
}
