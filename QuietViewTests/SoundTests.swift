import Testing
import UIKit
import WebKit
@testable import QuietView

/// Plays a film in the app's page, lets another website open in Safari, and checks that the film goes on.
@MainActor
struct SoundTests {
    private let browser = Browser.shared

    @Test(.timeLimit(.minutes(5))) func soundGoesOnInTheBackground() async throws {
        // Not a video of the website: that often asks GitHub's computers to sign in
        browser.webView.loadHTMLString(
            "<video src='https://media.w3.org/2010/05/sintel/trailer.mp4' playsinline loop></video>",
            baseURL: URL(string: "https://m.youtube.com/watch"))
        try await wait(60) { try await js("return document.querySelector('video') !== null") as? Bool == true }
        try await js("""
            const video = document.querySelector('video');
            window.log = [];
            const start = Date.now();
            const hidden = Object.getOwnPropertyDescriptor(Document.prototype, 'hidden').get;
            const note = name => log.push(name + ' at ' + (Date.now() - start) + ' ms');
            for (const name of ['pause', 'play', 'playing']) { video.addEventListener(name, () => note(name)); }
            document.addEventListener('visibilitychange', () => note('the page saw visibilitychange'));
            let was = false;
            setInterval(() => {
                if (hidden.call(document) !== was) { was = !was; note('really hidden ' + was); }
            }, 20);
            // Not awaited: it never ends when the video does not start
            video.play().catch(error => note('play failed ' + error));
            return 0;
            """)
        try await wait(30) { try await position() > 1 }
        #expect(try await position() > 1, "The film plays")

        browser.load(URL(string: "https://example.com")!)
        try await wait(60) { UIApplication.shared.applicationState == .background }
        #expect(UIApplication.shared.applicationState == .background)
        say("in the background, the page is still \(browser.webView.url?.host() ?? "")")
        try await Task.sleep(for: .seconds(5))
        // The film starts again at its end, so this counts the seconds that really played
        var played = 0.0, last = try await position()
        for _ in 0..<20 {
            try await Task.sleep(for: .seconds(1))
            let now = try await position()
            if now > last { played += now - last }
            last = now
        }
        say("played \(played) of 20 seconds")
        say("events: \(try await js("return log.join('; ')") ?? "")")
        #expect(browser.webView.url?.host() == "m.youtube.com")
        #expect(UIApplication.shared.applicationState == .background)
        #expect(played > 15)
    }

    private func position() async throws -> Double {
        try #require(await js("return document.querySelector('video').currentTime") as? Double)
    }

    @discardableResult
    private func js(_ script: String) async throws -> Any? {
        try await browser.webView.callAsyncJavaScript(script, contentWorld: .page)
    }

    private func wait(_ seconds: Double, until done: () async throws -> Bool) async throws {
        let end = Date.now.addingTimeInterval(seconds)
        while try await !done(), Date.now < end { try await Task.sleep(for: .milliseconds(200)) }
    }

    private func say(_ text: String) { FileHandle.standardError.write(Data("REPORT \(text)\n".utf8)) }
}
