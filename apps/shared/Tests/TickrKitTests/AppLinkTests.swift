import Foundation
import Testing
@testable import TickrKit

/// The Live Activity buttons' links (`AppLink`): each opens its tab, and nothing else is one.
struct AppLinkTests {
  @Test func eachLinkReadsBackAsItself() {
    for link in AppLink.allCases {
      #expect(link.url.absoluteString == "tickrbot://\(link.rawValue)")
      #expect(AppLink(url: link.url) == link)
    }
  }

  @Test func anyOtherURLIsNoLink() throws {
    let others = ["tickrbot://home", "tickr://positions", "https://positions", "tickrbot:positions", "other://chart"]
    for text in others {
      let url = try #require(URL(string: text))
      #expect(AppLink(url: url) == nil)
    }
  }
}
