import Foundation

/// YouTube and Google sign-in stay in the app, other websites open in Safari.
func opensInApp(_ url: URL) -> Bool {
    if url.absoluteString == "about:blank" { return true }
    guard url.scheme == "https" || url.scheme == "http", let host = url.host()?.lowercased() else { return false }
    // Google sign-in also passes through country addresses such as accounts.google.co.in
    let googleSignIn = /(accounts|consent|gds)\.google\.(com|[a-z]{2}|com?\.[a-z]{2})/
    return host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com")
        || host.wholeMatch(of: googleSignIn) != nil
}

/// Turns a Shorts link into the same video on the normal page, or returns nil for any other link.
func withoutShorts(_ url: URL) -> URL? {
    guard let id = url.absoluteString.firstMatch(of: /^https?:\/\/[^\/]+\/shorts\/([\w-]+)/)?.output.1 else { return nil }
    return URL(string: "https://m.youtube.com/watch?v=\(id)")
}

func searchLink(_ words: String) -> URL {
    // Encodes every sign, or YouTube reads "c++" as "c"
    URL(string: "https://m.youtube.com/results?search_query=\(words.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)")!
}
