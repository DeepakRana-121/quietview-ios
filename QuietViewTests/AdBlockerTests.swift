import Testing
import WebKit
@testable import QuietView

/// Compares the same pages without and with the ad blocker, on a fresh install.
@MainActor
struct AdBlockerTests {
    private let browser = Browser.shared

    @Test(.timeLimit(.minutes(15)))
    func blocksAds() async throws {
        var report: [String: Any] = [:]
        defer { save(report) }

        try await wait(seconds: 120) { if case .asking = browser.adBlocker.state { true } else { false } }
        guard case .asking(let permissions) = browser.adBlocker.state else {
            Issue.record("The app did not ask for permission: \(browser.adBlocker.state)")
            return
        }
        report["permissions"] = permissions
        let requestsBefore = try await adRequests()
        report["1 requests without blocker"] = requestsBefore
        report["2 video without blocker"] = try await videoPage("without")

        let start = Date.now
        await browser.adBlocker.allow(permissions)
        report["3 seconds to start"] = Date.now.timeIntervalSince(start)
        report["3 state"] = "\(browser.adBlocker.state)"
        report["3 level"] = "\(browser.adBlocker.level)"
        #expect(browser.adBlocker.state == .ready)

        let requestsAfter = try await adRequests()
        report["4 requests with blocker"] = requestsAfter
        report["5 video with blocker"] = try await videoPage("with")

        try await browser.adBlocker.setLevel(.complete)
        report["6 level"] = "\(browser.adBlocker.level)"
        report["7 video with blocker, complete"] = try await videoPage("complete")
        try await browser.adBlocker.setLevel(.optimal)

        #expect(requestsBefore["doubleclick"] as? String == "loaded")
        #expect(requestsAfter["doubleclick"] as? String == "blocked")
        #expect(requestsAfter["not an ad"] as? String == "loaded")
        let video = try #require(report["5 video with blocker"] as? [String: Any])
        #expect(video["removes ad data"] as? Bool == true)
    }

    /// Asks for well-known ad files from a simple page.
    private func adRequests() async throws -> [String: Any] {
        try await open("https://example.com")
        return try await run("""
            const urls = {
                'doubleclick': 'https://securepubads.g.doubleclick.net/tag/js/gpt.js',
                'youtube ad check': 'https://static.doubleclick.net/instream/ad_status.js',
                'googlesyndication': 'https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js',
                'analytics': 'https://www.google-analytics.com/analytics.js',
                'taboola': 'https://cdn.taboola.com/libtrc/loader.js',
                'not an ad': 'https://www.gstatic.com/generate_204',
            };
            const result = {};
            await Promise.all(Object.entries(urls).map(async ([name, url]) => {
                try {
                    await fetch(url, { mode: 'no-cors', cache: 'no-store', signal: AbortSignal.timeout(20000) });
                    result[name] = 'loaded';
                } catch (error) {
                    result[name] = error.name === 'TimeoutError' ? 'timeout' : 'blocked';
                }
            }));
            return result;
            """)
    }

    /// Opens a video, tries to play it, and looks for ads.
    private func videoPage(_ name: String) async throws -> [String: Any] {
        try await open("https://m.youtube.com/watch?v=dQw4w9WgXcQ")
        try await Task.sleep(for: .seconds(8))
        _ = try? await run("document.querySelector('video')?.play().catch(() => {}); return {};")
        try await Task.sleep(for: .seconds(12))
        let image = try? await browser.webView.takeSnapshot(configuration: nil)
        try? image?.pngData()?.write(to: .documentsDirectory.appending(path: "video-\(name).png"))
        return try await run("""
            const player = window.ytInitialPlayerResponse;
            const sample = JSON.parse('{"playerResponse":{"adPlacements":[1],"playerAds":[1],"adSlots":[1]}}');
            const video = document.querySelector('video');
            const count = selector => document.querySelectorAll(selector).length;
            return {
                'title': document.title,
                'player data found': !!player,
                'playable': player?.playabilityStatus?.status ?? '',
                'reason': player?.playabilityStatus?.reason ?? '',
                'adPlacements': player?.adPlacements?.length ?? 0,
                'playerAds': player?.playerAds?.length ?? 0,
                'adSlots': player?.adSlots?.length ?? 0,
                'removes ad data': !sample.playerResponse?.adPlacements,
                'ad is playing': count('.ad-showing, .ad-interrupting') > 0,
                'ads on the page': count('ad-slot-renderer, ytm-companion-slot, ytm-promoted-video-renderer, ytm-promoted-sparkles-web-renderer'),
                'video time': video?.currentTime ?? -1,
                'video length': video?.duration || -1,
            };
            """)
    }

    private func open(_ address: String) async throws {
        browser.load(try #require(URL(string: address)))
        try await wait(seconds: 60) { !browser.webView.isLoading }
    }

    private func run(_ script: String) async throws -> [String: Any] {
        try #require(await browser.webView.callAsyncJavaScript(script, contentWorld: .page) as? [String: Any])
    }

    private func wait(seconds: Double, until done: () -> Bool) async throws {
        let end = Date.now.addingTimeInterval(seconds)
        while !done(), Date.now < end { try await Task.sleep(for: .milliseconds(200)) }
    }

    private func save(_ report: [String: Any]) {
        let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try? data?.write(to: .documentsDirectory.appending(path: "report.json"))
    }
}
