import Foundation
import Testing
@testable import QuietView

struct LinksTests {
    @Test(arguments: [
        "https://m.youtube.com/watch?v=abc",
        "https://youtu.be/abc?si=xyz",
        "https://YouTube.com/shorts/abc",
        "https://accounts.google.com/v3/signin",
        "https://accounts.google.co.in/accounts/SetSID",
        "https://accounts.youtube.com/accounts/SetSID",
        "about:blank",
    ])
    func staysInTheApp(_ link: String) throws {
        #expect(opensInApp(try #require(URL(string: link))))
    }

    @Test(arguments: [
        "https://example.com/?u=https://youtube.com",
        "https://notyoutube.com",
        "https://youtube.com.evil.com",
        "https://accounts.google.evil.com",
        "https://youtube.com@evil.com",
        "https://www.google.com/search",
        "youtube://watch?v=abc",
        "itms-apps://apps.apple.com/app/id544007664",
    ])
    func opensInSafari(_ link: String) throws {
        #expect(!opensInApp(try #require(URL(string: link))))
    }

    @Test func searchKeepsEverySign() {
        #expect(searchLink("c++ & é").absoluteString == "https://m.youtube.com/results?search_query=c%2B%2B%20%26%20%C3%A9")
    }

    @Test func shortsOpenAsNormalVideos() throws {
        let short = try #require(URL(string: "https://youtube.com/shorts/a-B_1?si=xyz"))
        #expect(withoutShorts(short)?.absoluteString == "https://m.youtube.com/watch?v=a-B_1")
        for link in ["https://m.youtube.com/watch?v=abc", "https://m.youtube.com/@NASA/shorts"] {
            #expect(withoutShorts(try #require(URL(string: link))) == nil)
        }
    }
}
