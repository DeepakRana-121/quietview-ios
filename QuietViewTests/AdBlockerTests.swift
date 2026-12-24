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
        // GitHub's computers sometimes hang for minutes, so this taps Retry once
        if case .failed(let message) = browser.adBlocker.state {
            report["3 first try"] = message
            await browser.adBlocker.start()
        }
        report["3 state"] = "\(browser.adBlocker.state)"
        report["3 level"] = "\(browser.adBlocker.level)"
        report["3 inside the blocker"] = try await insideBlocker()
        #expect(browser.adBlocker.state == .ready)

        let requestsAfter = try await adRequests()
        report["4 requests with blocker"] = requestsAfter
        report["5 video with blocker"] = try await videoPage("with")
        report["5 requests from the video page"] = try await requests(from: browser.webView)

        report["5 inside the blocker, later"] = try await insideBlocker()
        await browser.adBlocker.setLevel(.off)
        #expect(try await adRequests()["taboola"] as? String == "loaded")
        report["6 on again"] = try await secondsToBlock { await browser.adBlocker.setLevel(.optimal) }
        report["6 inside the blocker, on again"] = try await insideBlocker()

        await browser.adBlocker.setLevel(.complete)
        report["7 video with blocker, complete"] = try await videoPage("complete")
        await browser.adBlocker.setLevel(.optimal)
        #expect(browser.adBlocker.state == .ready)

        // The blocker swaps the other ad files for harmless ones, so those count as loaded
        #expect(requestsBefore["taboola"] as? String == "loaded")
        #expect(requestsAfter["taboola"] as? String == "blocked")
        #expect(requestsAfter["not an ad"] as? String == "loaded")
        let video = try #require(report["5 video with blocker"] as? [String: Any])
        #expect(video["removes ad data"] as? Bool == true)
    }

    /// Until the app says ready, and until an ad request is really blocked.
    private func secondsToBlock(after work: () async -> Void) async throws -> [Double] {
        let start = Date.now
        await work()
        #expect(browser.adBlocker.state == .ready)
        let ready = Date.now.timeIntervalSince(start)
        while try await adRequests()["taboola"] as? String != "blocked" {
            guard Date.now.timeIntervalSince(start) < 150 else { Issue.record("Ads are not blocked"); break }
            try await Task.sleep(for: .seconds(1))
        }
        return [ready, Date.now.timeIntervalSince(start)]
    }

    /// Asks for well-known ad files from a simple page. The app itself opens only YouTube, so this uses its own web view.
    private func adRequests() async throws -> [String: Any] {
        let configuration = WKWebViewConfiguration()
        configuration.webExtensionController = browser.adBlocker.controller
        let page = WKWebView(frame: .zero, configuration: configuration)
        page.load(URLRequest(url: try #require(URL(string: "https://example.com"))))
        try await wait(seconds: 180) { !page.isLoading }
        try #require(!page.isLoading, "The simple page did not load, so this says nothing about ads")
        return try await requests(from: page)
    }

    private func requests(from page: WKWebView) async throws -> [String: Any] {
        let answers = try await page.callAsyncJavaScript("""
            const urls = {
                'doubleclick': 'https://securepubads.g.doubleclick.net/tag/js/gpt.js',
                'youtube ad check': 'https://static.doubleclick.net/instream/ad_status.js',
                'googlesyndication': 'https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js',
                'analytics': 'https://www.google-analytics.com/analytics.js',
                'taboola': 'https://cdn.taboola.com/libtrc/loader.js',
                'not an ad': 'https://i.ytimg.com/vi/dQw4w9WgXcQ/default.jpg',
                'not an ad 2': 'https://www.wikipedia.org/',
                'not an ad 3': 'https://www.gstatic.com/generate_204',
            };
            const result = { 'page': location.href, 'errors': [] };
            const image = new Image();
            image.src = urls['not an ad'] + '?' + Date.now();
            result['not an ad, as an image'] = await image.decode().then(() => 'loaded', () => 'blocked');
            await Promise.all(Object.entries(urls).map(async ([name, url]) => {
                try {
                    await fetch(url, { mode: 'no-cors', cache: 'no-store', signal: AbortSignal.timeout(20000) });
                    result[name] = 'loaded';
                } catch (error) {
                    result[name] = error.name === 'TimeoutError' ? 'timeout' : 'blocked';
                    result.errors.push(name + ': ' + error);
                }
            }));
            return result;
            """, contentWorld: .page)
        return try #require(answers as? [String: Any])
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
                'ads on the page': [...document.querySelectorAll('ad-slot-renderer, ytm-companion-slot, ytm-promoted-video-renderer, ytm-promoted-sparkles-web-renderer')].map(e => e.localName + ' height ' + e.offsetHeight),
                'video time': video?.currentTime ?? -1,
                'video length': video?.duration || -1,
            };
            """)
    }

    /// Asks the parts of the extension what they see, each with its own time limit.
    private func insideBlocker() async throws -> [String: Any] {
        let context = try #require(browser.adBlocker.context)
        let page = WKWebView(frame: .zero, configuration: try #require(context.webViewConfiguration))
        page.load(URLRequest(url: try #require(context.optionsPageURL)))
        try await wait(seconds: 30) { !page.isLoading }
        let answers = try await page.callAsyncJavaScript("""
            const result = {};
            const ask = async (name, question) => {
                const limit = new Promise(resolve => setTimeout(resolve, 15000, 'NO ANSWER'));
                try { result[name] = await Promise.race([question(), limit]) ?? 'nothing'; }
                catch (error) { result[name] = 'ERROR ' + error.message; }
            };
            await ask('address', async () => browser.runtime.getURL(''));
            await ask('page scripts', async () => (await browser.scripting.getRegisteredContentScripts()).map(s => s.id + ' ' + s.world));
            await ask('filter lists', () => browser.declarativeNetRequest.getEnabledRulesets());
            await ask('saved settings', async () => Object.keys(await browser.storage.local.get(null)));
            await ask('session settings', async () => Object.keys(await browser.storage.session.get(null)));
            await ask('tabs', async () => (await browser.tabs.query({})).map(tab => tab.url));
            await ask('windows', async () => (await browser.windows.getAll()).map(w => w.type + ' private:' + w.incognito + ' focused:' + w.focused));
            await ask('answer', () => browser.runtime.sendMessage({ what: 'getDefaultFilteringMode' }));
            return result;
            """, contentWorld: .page)
        var result = try #require(answers as? [String: Any])
        result["errors"] = context.errors.prefix(12).map(\.localizedDescription)
        return result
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
