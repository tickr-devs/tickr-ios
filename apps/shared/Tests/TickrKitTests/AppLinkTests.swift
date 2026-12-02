import Foundation
import Testing
@testable import TickrKit

/// The Live Activity buttons' links (`AppLink`): each opens its tab, and nothing else is one.
struct AppLinkTests {
  @Test func eachLinkReadsBackAsItself() {
    for link in AppLink.allCases {
      #expect(link.url.absoluteString == "tickr://\(link.rawValue)")
      #expect(AppLink(url: link.url) == link)
    }
  }

  @Test func anyOtherURLIsNoLink() throws {
    for text in ["tickr://home", "https://positions", "tickr:positions", "other://chart"] {
      let url = try #require(URL(string: text))
      #expect(AppLink(url: url) == nil)
    }
  }
}
