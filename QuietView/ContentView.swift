import SwiftUI

/// The main screen.
struct ContentView: View {
    @State private var browser = Browser()

    var body: some View {
        BrowserView(webView: browser.webView)
            .onAppear { browser.load(Browser.home) }
    }
}
