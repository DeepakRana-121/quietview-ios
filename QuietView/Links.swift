import Foundation

/// Google sign-in also passes through country addresses such as accounts.google.co.in
private let googleSignInHost = /(accounts|consent|gds)\.google\.(com|[a-z]{2}|com?\.[a-z]{2})/

/// YouTube and Google sign-in stay in the app, other websites open in Safari.
func opensInApp(_ url: URL) -> Bool {
    if url.absoluteString == "about:blank" { return true }
    guard url.scheme == "https" || url.scheme == "http", let host = url.host()?.lowercased() else { return false }
    return host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com")
        || host.wholeMatch(of: googleSignInHost) != nil
}

/// Turns a Shorts link into the same video on the normal page, or returns nil for any other link.
func withoutShorts(_ url: URL) -> URL? {
    guard let id = url.absoluteString.firstMatch(of: /^https?:\/\/[^\/]+\/shorts\/([\w-]+)/)?.output.1 else { return nil }
    return URL(string: "https://m.youtube.com/watch?v=\(id)")
}
