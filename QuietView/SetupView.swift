import SwiftUI

/// Covers the web page until the ad blocker is ready: waiting, asking for permission, or an error.
struct SetupView: View {
    let adBlocker: AdBlocker

    private static let meanings: [String: LocalizedStringKey] = [
        "<all_urls>": "Read and change every website you open in this app",
        "activeTab": "See the page that is open",
        "alarms": "Do small jobs at set times",
        "declarativeNetRequest": "Block ads and trackers",
        "declarativeNetRequestWithHostAccess": "Change or redirect ad requests",
        "scripting": "Remove ads inside pages",
        "storage": "Save its settings on this iPhone",
        "unlimitedStorage": "Save large filter lists on this iPhone",
    ]

    var body: some View {
        VStack(spacing: 20) {
            switch adBlocker.state {
            case .loading, .ready:
                ProgressView()
                Text("Setting up ad blocker…")
            case .asking(let permissions):
                Text("Allow the ad blocker?").font(.title2.bold())
                Text("uBlock Origin Lite asks for these permissions. They work only inside this app.")
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(permissions, id: \.self) { permission in
                            VStack(alignment: .leading) {
                                if let meaning = Self.meanings[permission] { Text(meaning) }
                                Text(permission).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .multilineTextAlignment(.leading)
                }
                Button("Allow") { Task { await adBlocker.allow(permissions) } }
                    .buttonStyle(.borderedProminent)
                Button("Don't allow") { adBlocker.deny() }
            case .failed(let message):
                Text(message)
                Button("Retry") { Task { await adBlocker.start() } }
                    .buttonStyle(.borderedProminent)
            }
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }
}
