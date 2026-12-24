import Testing
import WebKit
@testable import QuietView

struct SavedTests {
    @Test(.timeLimit(.minutes(12))) @MainActor func restart() async throws { try await probe(.default()) }
}

struct FreshTests {
    @Test(.timeLimit(.minutes(12))) @MainActor func restart() async throws { try await probe(.nonPersistent()) }
}

/// Finds the step that never ends when the extension wakes up or starts again.
@MainActor
private func probe(_ configuration: WKWebExtensionController.Configuration) async throws {
    let blocker = AdBlocker(configuration: configuration)
    let page = WKWebViewConfiguration()
    page.webExtensionController = blocker.controller
    let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700), configuration: page)
    blocker.window = ExtensionWindow(webView: webView)

    await blocker.start()
    guard case .asking(let permissions) = blocker.state else { Issue.record("not asking"); return }
    await timed("A allow") { await blocker.allow(permissions) }
    say("A state", "\(blocker.state)")
    await inspect("A", blocker)

    try await Task.sleep(for: .seconds(50))
    await inspect("B after sleeping", blocker)

    await timed("C second start") { await withDeadline(blocker) }
    say("C state", "\(blocker.state)")
    await inspect("C second start", blocker)
}

@MainActor private func withDeadline(_ blocker: AdBlocker) async {
    let work = Task { await blocker.start() }
    try? await Task.sleep(for: .milliseconds(300))
    for _ in 0..<60 where blocker.state != .ready { try? await Task.sleep(for: .milliseconds(500)) }
    work.cancel()
}

@MainActor private func timed(_ name: String, _ work: () async -> Void) async {
    let start = Date.now
    await work()
    say(name, String(format: "%.1f seconds", Date.now.timeIntervalSince(start)))
}

private func say(_ name: String, _ value: Any) {
    print("REPORT \(name): \(value)")
}

@MainActor private func inspect(_ name: String, _ blocker: AdBlocker) async {
    guard let context = blocker.context, let configuration = context.webViewConfiguration, let url = context.optionsPageURL else {
        say(name, "no context")
        return
    }
    let page = WKWebView(frame: .zero, configuration: configuration)
    page.load(URLRequest(url: url))
    for _ in 0..<100 where page.isLoading { try? await Task.sleep(for: .milliseconds(100)) }
    let script = """
        const lines = [];
        const ask = async (name, question, seconds = 8) => {
            const start = Date.now();
            const limit = new Promise(resolve => setTimeout(resolve, seconds * 1000, 'NO ANSWER'));
            let value;
            try { value = await Promise.race([question(), limit]); } catch (error) { value = 'ERROR ' + error; }
            lines.push(name + ' (' + (Date.now() - start) + ' ms): ' + (JSON.stringify(value) ?? 'undefined').slice(0, 300));
        };
        await ask('address', async () => browser.runtime.getURL(''));
        await ask('ping without waiting', () => browser.runtime.sendMessage({ what: 'x:ping' }));
        await ask('registered scripts', async () => (await browser.scripting.getRegisteredContentScripts()).map(s => s.id + ' ' + s.world));
        await ask('filter lists', () => browser.declarativeNetRequest.getEnabledRulesets());
        await ask('dynamic rules', async () => (await browser.declarativeNetRequest.getDynamicRules()).length);
        await ask('session rules', async () => (await browser.declarativeNetRequest.getSessionRules()).length);
        await ask('saved', async () => Object.keys(await browser.storage.local.get(null)));
        await ask('session', async () => Object.keys(await browser.storage.session.get(null)));
        await ask('managed', () => browser.storage.managed?.get(null) ?? 'none');
        await ask('permissions', () => browser.permissions.getAll());
        await ask('windows', () => browser.windows.getAll());
        await ask('tabs', () => browser.tabs.query({}));
        await ask('alarms', () => browser.alarms.getAll());
        await ask('real question', () => browser.runtime.sendMessage({ what: 'getDefaultFilteringMode' }), 12);
        let config, admin, rulesets, modes, scripts;
        await ask('open config', async () => { config = await import('/js/config.js'); return 'ok'; });
        await ask('step 1 loadRulesetConfig', async () => { await config.loadRulesetConfig(); return config.process; });
        await ask('open admin', async () => { admin = await import('/js/admin.js'); return 'ok'; });
        await ask('step 2 loadAdminConfig', async () => { await admin.loadAdminConfig(); return 'ok'; });
        await ask('open rulesets', async () => { rulesets = await import('/js/ruleset-manager.js'); return 'ok'; });
        await ask('step 3 enableRulesets', () => rulesets.enableRulesets(config.rulesetConfig.enabledRulesets));
        await ask('step 4 updateSessionRules', () => rulesets.updateSessionRules());
        await ask('open modes', async () => { modes = await import('/js/mode-manager.js'); return 'ok'; });
        await ask('step 5 syncWithBrowserPermissions', () => modes.syncWithBrowserPermissions());
        await ask('open scripts', async () => { scripts = await import('/js/scripting-manager.js'); return 'ok'; });
        await ask('step 6 registerContentScripts', () => scripts.registerContentScripts(), 20);
        await ask('real question again', () => browser.runtime.sendMessage({ what: 'getDefaultFilteringMode' }), 12);
        return lines.join('\\n');
        """
    do {
        let answer = try await page.callAsyncJavaScript(script, contentWorld: .page) as? String ?? "no text"
        for line in answer.split(separator: "\n") { say(name, line) }
    } catch {
        say(name, error)
    }
    for error in context.errors.prefix(8) { say(name + " error", error.localizedDescription) }
}
