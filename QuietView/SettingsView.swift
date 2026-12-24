import SwiftUI

struct SettingsView: View {
    let browser: Browser
    @AppStorage("lightTheme") private var lightTheme = false
    @State private var asksToClear = false
    @State private var cleared = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let adBlocker = browser.adBlocker
        NavigationStack {
            Form {
                Section {
                    Picker("Filtering level", selection: Binding(
                        get: { adBlocker.level },
                        set: { level in Task { await adBlocker.setLevel(level) } }
                    )) {
                        Text("Off").tag(AdBlocker.Level.off)
                        Text("Basic").tag(AdBlocker.Level.basic)
                        Text("Optimal").tag(AdBlocker.Level.optimal)
                        Text("Complete").tag(AdBlocker.Level.complete)
                    }
                    .disabled(adBlocker.state != .ready)
                } header: {
                    Text("Ad blocker")
                } footer: {
                    Text("Basic blocks ad requests only, so video ads can still play. Optimal also removes ads inside pages. Complete removes the most, but can break some pages.")
                }
                Section {
                    Toggle("Use light theme", isOn: $lightTheme)
                    Button("Clear cookies and cache", role: .destructive) { asksToClear = true }
                        .confirmationDialog(
                            "Clear cookies and cache? You will be signed out of Google. Ad blocker settings are kept.",
                            isPresented: $asksToClear, titleVisibility: .visible
                        ) {
                            Button("Clear", role: .destructive) {
                                Task {
                                    await browser.clearData()
                                    cleared = true
                                }
                            }
                        }
                        .alert("Cookies and cache cleared.", isPresented: $cleared) {}
                }
                Section {
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                    LabeledContent("uBlock Origin Lite", value: adBlocker.context?.webExtension.version ?? "")
                    NavigationLink("Open-source licences") { LicencesView() }
                }
            }
            .navigationTitle("Settings")
            .toolbar { Button("Done") { dismiss() } }
        }
        .preferredColorScheme(lightTheme ? .light : .dark)
    }
}

private struct LicencesView: View {
    private let licence = try? String(
        contentsOf: Bundle.main.bundleURL.appending(path: "uBOLite/LICENSE.txt"), encoding: .utf8)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("QuietView is free software under the GNU General Public License, version 3.")
                Link("Source code of QuietView", destination: URL(string: "https://github.com/DeepakRana-121/quietview-ios")!)
                Text("The ad blocker is uBlock Origin Lite by Raymond Hill and its contributors, under the same licence. The only change: its filter lists are off in manifest.json until it switches them on itself.")
                Link("Source code of uBlock Origin Lite", destination: URL(string: "https://github.com/uBlockOrigin/uBOL-home")!)
                Text(licence ?? "").font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle("Open-source licences")
        .navigationBarTitleDisplayMode(.inline)
    }
}
