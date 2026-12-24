import SwiftUI

/// The main screen: the web page and the bottom bar, covered until the ad blocker is ready.
struct ContentView: View {
    private let browser = Browser.shared
    @AppStorage("lightTheme") private var lightTheme = false
    @State private var searches = false
    @State private var words = ""
    @State private var showsSettings = false

    var body: some View {
        let adBlocker = browser.adBlocker
        let isOn = adBlocker.level != .off
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                // Hidden behind the web page, iOS may pause a page that is not on the screen
                if let helper = adBlocker.helper {
                    BrowserView(webView: helper).accessibilityHidden(true)
                }
                BrowserView(webView: browser.webView)
                if let progress = browser.progress {
                    ProgressView(value: progress).accessibilityLabel("Loading")
                }
                if let problem = browser.problem {
                    MessageView(text: problem, retry: browser.retry)
                }
            }
            HStack {
                button("Home", "house") { browser.load(Browser.home) }
                button("Search videos", "magnifyingglass") { searches = true }
                button(isOn ? "Ad blocker is on" : "Ad blocker is off", isOn ? "shield.fill" : "shield.slash") {
                    Task { await adBlocker.setLevel(isOn ? .off : adBlocker.lastLevel) }
                }
                button("Settings", "gearshape") { showsSettings = true }
            }
        }
        // VoiceOver must not reach the buttons under the setup screen
        .accessibilityHidden(adBlocker.state != .ready)
        .overlay {
            if adBlocker.state != .ready { SetupView(adBlocker: adBlocker) }
        }
        .background(Color("Background"))
        .ignoresSafeArea(.keyboard)
        .alert("Search videos", isPresented: $searches) {
            TextField("Search videos", text: $words)
            Button("Cancel", role: .cancel) {}
            Button("Search") {
                if !words.isEmpty { browser.load(searchLink(words)) }
                words = ""
            }
        }
        .sheet(isPresented: $showsSettings) { SettingsView(browser: browser) }
        .preferredColorScheme(lightTheme ? .light : .dark)
        .task { await adBlocker.start() }
        .onChange(of: adBlocker.state == .ready ? adBlocker.level : nil) { _, readyLevel in
            if readyLevel != nil { browser.load(browser.webView.url ?? Browser.home) }
        }
    }

    private func button(_ name: LocalizedStringKey, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(name, systemImage: icon)
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
        }
    }
}

/// A message with a Retry button that covers the page.
struct MessageView: View {
    let text: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Text(text).multilineTextAlignment(.center)
            Button("Retry", action: retry).buttonStyle(.borderedProminent)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color("Background"))
    }
}
