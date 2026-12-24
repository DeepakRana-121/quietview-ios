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
    private(set) var level = Level.optimal {
        didSet { if level != .off { UserDefaults.standard.set(level.rawValue, forKey: "lastLevel") } }
    }
    /// The level to go back to when the ad blocker is switched on again.
    var lastLevel: Level { (UserDefaults.standard.object(forKey: "lastLevel") as? Int).flatMap(Level.init) ?? .optimal }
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

    /// Loads the extension, or asks first when it needs permissions the user has not accepted yet.
    func start() async {
        state = .loading
        do {
            let blocker = try await WKWebExtension(resourceBaseURL: Bundle.main.bundleURL.appending(path: "uBOLite/"))
            let permissions = (blocker.requestedPermissionMatchPatterns.map(\.string)
                + blocker.requestedPermissions.map(\.rawValue)).sorted()
            guard UserDefaults.standard.stringArray(forKey: "acceptedPermissions") == permissions else {
                state = .asking(permissions)
                return
            }
            try load(blocker)
            // The extension answers only after it has set up its filters
            let answer = try await send(["what": "getDefaultFilteringMode"])
            level = (answer as? Int).flatMap(Level.init) ?? .optimal
            state = .ready
        } catch {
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
        state = .loading
        self.level = level
        do {
            try await send(["what": "setDefaultFilteringMode", "level": level.rawValue])
            state = .ready
        } catch {
            state = .failed("The filtering level could not be changed.\n\n\(error.localizedDescription)")
        }
    }

    private func load(_ blocker: WKWebExtension) throws {
        if let context { try? controller.unload(context) }
        let context = WKWebExtensionContext(for: blocker)
        // A fixed name keeps the extension's settings when the app starts again
        context.uniqueIdentifier = "uBOLite"
        // uBlock Origin Lite uses its Safari fixes only when its address looks like this
        context.baseURL = URL(string: "\(Self.scheme)://ubolite/")!
        for permission in blocker.requestedPermissions {
            context.setPermissionStatus(.grantedExplicitly, for: permission)
        }
        for pattern in blocker.requestedPermissionMatchPatterns {
            context.setPermissionStatus(.grantedExplicitly, for: pattern)
        }
        try controller.load(context)
        // uBlock Origin Lite switches its filters on when a window gets the focus
        controller.didFocusWindow(window)
        self.context = context
    }

    /// Only pages of the extension can send it messages, so this opens its settings page for a moment.
    @discardableResult
    private func send(_ message: [String: Any]) async throws -> Any? {
        guard let context, let url = context.optionsPageURL, let configuration = context.webViewConfiguration else {
            throw CocoaError(.featureUnsupported)
        }
        let page = WKWebView(frame: .zero, configuration: configuration)
        helper = page
        defer { helper = nil }
        page.load(URLRequest(url: url))
        while page.isLoading { try await Task.sleep(for: .milliseconds(50)) }
        return try await page.callAsyncJavaScript("""
            const pause = time => new Promise(resolve => setTimeout(resolve, time));
            // iOS stops an extension after 30 seconds without messages, even in the middle of its first setup
            const awake = setInterval(() => browser.runtime.sendMessage({ what: 'app:awake' }), 5000);
            const end = Date.now() + 300000;
            try {
                while (Date.now() < end) {
                    const answer = await Promise.race([browser.runtime.sendMessage(message), pause(end - Date.now())]);
                    // An empty answer means that the extension was not listening yet
                    if (answer !== undefined && answer !== null) { return answer; }
                    await pause(500);
                }
                throw new Error('The ad blocker does not answer.');
            } finally {
                clearInterval(awake);
            }
            """, arguments: ["message": message], contentWorld: .page)
    }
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
