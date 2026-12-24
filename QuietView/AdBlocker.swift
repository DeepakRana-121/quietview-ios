import SwiftUI
import WebKit

/// Loads uBlock Origin Lite and connects it to the web page.
@MainActor @Observable
final class AdBlocker: NSObject {
    enum State: Equatable {
        case loading
        case asking([String])
        case ready
        case failed(String)
    }

    /// The filtering levels of uBlock Origin Lite.
    enum Level: Int {
        case off, basic, optimal, complete
    }

    private(set) var state = State.loading
    private(set) var level = AdBlocker.saved("level") {
        didSet {
            UserDefaults.standard.set(level.rawValue, forKey: "level")
            if level != .off { UserDefaults.standard.set(level.rawValue, forKey: "lastLevel") }
        }
    }
    /// The level to go back to when the ad blocker is switched on again.
    var lastLevel: Level { Self.saved("lastLevel") }
    /// A page of the extension that carries messages, only there while a message is sent.
    private(set) var helper: WKWebView?

    private static let scheme = "safari-web-extension"

    let controller = WKWebExtensionController()
    @ObservationIgnored var window: ExtensionWindow?
    @ObservationIgnored private(set) var context: WKWebExtensionContext?

    override init() {
        super.init()
        WKWebExtension.MatchPattern.registerCustomURLScheme(Self.scheme)
        controller.delegate = self
    }

    private static func saved(_ key: String) -> Level {
        (UserDefaults.standard.object(forKey: key) as? Int).flatMap(Level.init) ?? .optimal
    }

    /// Loads the extension with the saved level, or asks first when it needs permissions the user has not accepted yet.
    func start() async {
        state = .loading
        do {
            // Off means not loaded: the extension's own "off" makes iOS prepare all filters again, twice
            if let context, context.isLoaded {
                if level == .off { try controller.unload(context) }
            } else {
                let blocker = try await WKWebExtension(resourceBaseURL: Bundle.main.bundleURL.appending(path: "uBOLite/"))
                let permissions = (blocker.requestedPermissionMatchPatterns.map(\.string)
                    + blocker.requestedPermissions.map(\.rawValue)).sorted()
                guard UserDefaults.standard.stringArray(forKey: "acceptedPermissions") == permissions else {
                    state = .asking(permissions)
                    return
                }
                let context = WKWebExtensionContext(for: blocker)
                self.context = context
                if level != .off { try load(context) }
            }
            // The extension answers only after it has set up its filters
            if level != .off { try await send(["what": "setDefaultFilteringMode", "level": level.rawValue]) }
            state = .ready
        } catch {
            // Retry loads it again
            if let context, context.isLoaded { try? controller.unload(context) }
            state = .failed("The ad blocker could not start.\n\n\(error.localizedDescription)")
        }
    }

    func allow(_ permissions: [String]) async {
        UserDefaults.standard.set(permissions, forKey: "acceptedPermissions")
        await start()
    }

    func deny() {
        state = .failed("The ad blocker cannot work without these permissions.")
    }

    func setLevel(_ level: Level) async {
        self.level = level
        await start()
    }

    private func load(_ context: WKWebExtensionContext) throws {
        // A fixed name keeps the extension's settings when the app starts again
        context.uniqueIdentifier = "uBOLite"
        // uBlock Origin Lite uses its Safari fixes only when its address starts like this.
        // A new address every time: with the old one, iOS can start it in the process that it is just closing.
        context.baseURL = URL(string: "\(Self.scheme)://\(UUID().uuidString.lowercased())/")!
        for permission in context.webExtension.requestedPermissions {
            context.setPermissionStatus(.grantedExplicitly, for: permission)
        }
        for pattern in context.webExtension.requestedPermissionMatchPatterns {
            context.setPermissionStatus(.grantedExplicitly, for: pattern)
        }
        try controller.load(context)
    }

    /// Only pages of the extension can send it messages, so this opens its settings page for a moment.
    private func send(_ message: [String: Any]) async throws {
        guard let context, let url = context.optionsPageURL, let configuration = context.webViewConfiguration else {
            throw CocoaError(.featureUnsupported)
        }
        let page = WKWebView(frame: .zero, configuration: configuration)
        helper = page
        defer { helper = nil }
        page.load(URLRequest(url: url))
        while page.isLoading { try await Task.sleep(for: .milliseconds(50)) }
        let answer = try await page.callAsyncJavaScript("""
            const pause = time => new Promise(resolve => setTimeout(resolve, time));
            const ask = (message, time) => Promise.race([browser.runtime.sendMessage(message), pause(time)]);
            let done = false;
            (async () => {
                while (!done) {
                    // iOS stops an extension after 30 seconds without messages, even in the middle of its first setup.
                    // When there is no answer, this stays quiet for longer, so that iOS replaces a page that hangs.
                    await ask({ what: 'app:awake' }, 40000).catch(() => {});
                    await pause(5000);
                }
            })();
            const end = Date.now() + 300000;
            try {
                while (Date.now() < end) {
                    const answer = await ask(message, end - Date.now());
                    // An empty answer means that the extension was not listening yet
                    if (answer !== undefined && answer !== null) { return answer; }
                    await pause(500);
                }
            } finally {
                done = true;
            }
            """, arguments: ["message": message], contentWorld: .page)
        guard answer != nil else { throw NoAnswer() }
    }
}

private struct NoAnswer: LocalizedError {
    var errorDescription: String? { "It took too long. Please try again." }
}

extension AdBlocker: WKWebExtensionControllerDelegate {
    func webExtensionController(
        _ controller: WKWebExtensionController, openWindowsFor extensionContext: WKWebExtensionContext
    ) -> [any WKWebExtensionWindow] {
        window.map { [$0] } ?? []
    }

    func webExtensionController(
        _ controller: WKWebExtensionController, focusedWindowFor extensionContext: WKWebExtensionContext
    ) -> (any WKWebExtensionWindow)? {
        window
    }
}
