import Testing
import UIKit
import WebKit
@testable import QuietView

/// Uses the real page in the real app, one feature after the other.
@MainActor @Suite(.serialized)
struct FeatureTests {
    private let browser = Browser.shared
    private let video = "https://m.youtube.com/watch?v=aqz-KE-bpKQ"

    init() async throws {
        if case .ready = browser.adBlocker.state { return }
        try await wait(120) { if case .loading = browser.adBlocker.state { false } else { true } }
        if case .asking(let permissions) = browser.adBlocker.state { await browser.adBlocker.allow(permissions) }
        try await wait(60) { browser.adBlocker.state == .ready && browser.webView.url != nil && !browser.webView.isLoading }
        try #require(browser.adBlocker.state == .ready)
    }

    @Test func hidesShorts() async throws {
        try await open(searchLink("cat shorts").absoluteString)
        try await Task.sleep(for: .seconds(10))
        let links = try await number("return document.querySelectorAll('[href^=\"/shorts/\"]').length")
        let visible = try await number("return [...document.querySelectorAll('[href^=\"/shorts/\"], .pivot-shorts')].filter(e => e.offsetHeight).length")
        let videos = try await number("return [...document.querySelectorAll('a[href^=\"/watch\"]')].filter(e => e.offsetHeight).length")
        say("shorts: \(links) links, \(visible) visible, \(videos) normal videos visible")
        await photo("search")
        #expect(visible == 0)
        #expect(videos > 0)
    }

    @Test func shortsOpenAsNormalVideos() async throws {
        browser.load(URL(string: "https://m.youtube.com/shorts/aqz-KE-bpKQ")!)
        try await wait(30) { browser.webView.url?.path() == "/watch" }
        #expect(browser.webView.url?.query()?.contains("aqz-KE-bpKQ") == true)

        try await open("https://m.youtube.com")
        try await js("history.pushState({}, '', '/shorts/aqz-KE-bpKQ'); return 0")
        try await wait(30) { browser.webView.url?.path() == "/watch" }
        #expect(browser.webView.url?.path() == "/watch")
    }

    @Test func backGoesBack() async throws {
        try await open("https://m.youtube.com")
        try await open(video)
        #expect(browser.webView.allowsBackForwardNavigationGestures)
        browser.webView.goBack()
        try await wait(30) { browser.webView.url?.path() == "/" }
        #expect(browser.webView.url?.path() == "/")
    }

    @Test func saysWhenThePageCannotOpen() async throws {
        browser.load(URL(string: "https://this-does-not-exist.youtube.com")!)
        try await wait(60) { browser.problem != nil }
        #expect(browser.problem?.hasPrefix("No internet") == true)
        browser.load(Browser.home)
        #expect(browser.problem == nil)
        try await wait(60) { !browser.webView.isLoading }
        #expect(browser.problem == nil)
    }

    @Test func reloadsAfterACrash() async throws {
        try await open("https://m.youtube.com")
        try await crash()
        try await wait(60) { !browser.webView.isLoading }
        #expect(try await number("return document.body.childElementCount") > 0)
        #expect(browser.problem == nil)
        // Twice within 10 seconds, however long the reload above took
        try await crash()
        if browser.problem == nil { try await crash() }
        try await wait(10) { browser.problem != nil }
        #expect(browser.problem?.hasPrefix("This page keeps closing") == true)
        browser.retry()
        try await wait(60) { !browser.webView.isLoading }
        #expect(browser.problem == nil)
    }

    @Test func clearingDataKeepsTheFilteringLevel() async throws {
        await browser.adBlocker.setLevel(.basic)
        #expect(browser.adBlocker.state == .ready)
        try await open("https://m.youtube.com")
        try await js("document.cookie = 'quietviewtest=1; path=/; max-age=9999'; return 0")
        let cookies = browser.webView.configuration.websiteDataStore.httpCookieStore
        try await Task.sleep(for: .seconds(1))
        #expect(await cookies.allCookies().contains { $0.name == "quietviewtest" })
        await browser.clearData()
        #expect(await !cookies.allCookies().contains { $0.name == "quietviewtest" })

        await browser.adBlocker.start()
        #expect(browser.adBlocker.state == .ready)
        #expect(browser.adBlocker.level == .basic)
        await browser.adBlocker.setLevel(.off)
        #expect(browser.adBlocker.lastLevel == .basic)
        await browser.adBlocker.setLevel(.optimal)
        #expect(browser.adBlocker.level == .optimal)
    }

    /// Must be last: another website opens in Safari, so the app leaves the screen while a video plays.
    @Test(.timeLimit(.minutes(3))) func soundGoesOnInTheBackground() async throws {
        // Not a video of the website: that often asks GitHub's computers to sign in
        browser.webView.loadHTMLString(
            "<video src='https://media.w3.org/2010/05/sintel/trailer.mp4' playsinline></video>",
            baseURL: URL(string: "https://m.youtube.com/watch"))
        try await Task.sleep(for: .seconds(8))
        try await js("""
            const video = document.querySelector('video');
            window.log = [];
            const start = Date.now();
            const hidden = Object.getOwnPropertyDescriptor(Document.prototype, 'hidden').get;
            const note = name => log.push(name + ' at ' + (Date.now() - start) + ' ms, really hidden ' + hidden.call(document));
            for (const name of ['pause', 'play', 'playing']) { video.addEventListener(name, () => note(name)); }
            document.addEventListener('visibilitychange', () => note('the page saw visibilitychange'));
            // Not awaited: it never ends when the video does not start
            video.play().catch(error => note('play failed ' + error));
            return 0;
            """)
        try await Task.sleep(for: .seconds(4))
        await photo("video")
        let before = try await number("return document.querySelector('video').currentTime")
        browser.load(URL(string: "https://example.com")!)
        try await wait(15) { UIApplication.shared.applicationState == .background }
        say("app state \(UIApplication.shared.applicationState.rawValue) (2 = background), the page is still \(browser.webView.url?.host() ?? "")")
        for _ in 0..<5 {
            try await Task.sleep(for: .seconds(5))
            say("sound: \(before) then \(try await number("return document.querySelector('video').currentTime")) at \(Date.now.formatted(date: .omitted, time: .standard))")
        }
        say("events: \(try await browser.webView.callAsyncJavaScript("return log.join('; ')", contentWorld: .page) ?? "")")
        let after = try await number("return document.querySelector('video').currentTime")
        #expect(browser.webView.url?.host() == "m.youtube.com")
        #expect(UIApplication.shared.applicationState == .background)
        #expect(after - before > 15)
    }

    private func crash() async throws {
        func process() -> pid_t { browser.webView.value(forKey: "_webProcessIdentifier") as! pid_t }
        try await wait(10) { process() > 0 }
        // Number 0 would stop the app itself
        try #require(process() > 0)
        kill(process(), SIGKILL)
        try await Task.sleep(for: .seconds(2))
    }

    private func open(_ address: String) async throws {
        browser.load(try #require(URL(string: address)))
        try await wait(60) { !browser.webView.isLoading }
    }

    @discardableResult
    private func js(_ script: String) async throws -> Any? {
        try await browser.webView.callAsyncJavaScript(script, contentWorld: .page)
    }

    private func number(_ script: String) async throws -> Double {
        try #require(await js(script) as? Double)
    }

    private func photo(_ name: String) async {
        let image = try? await browser.webView.takeSnapshot(configuration: nil)
        try? image?.pngData()?.write(to: .documentsDirectory.appending(path: "\(name).png"))
    }

    private func wait(_ seconds: Double, until done: () -> Bool) async throws {
        let end = Date.now.addingTimeInterval(seconds)
        while !done(), Date.now < end { try await Task.sleep(for: .milliseconds(200)) }
    }

    /// Written at once, so nothing is lost when a test stops early.
    private func say(_ text: String) { FileHandle.standardError.write(Data("REPORT \(text)\n".utf8)) }
}
