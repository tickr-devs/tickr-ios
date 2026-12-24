import Foundation
import Testing
@testable import TickrKit

/// Under the title of a capped list's sheet: how many rows it holds and what comes first.
@Suite struct ListWordsTests {
  @Test("A list by count never says its latest row comes first")
  func order() {
    let latest = ListWords.all(23, order: .latestFirst)
    let most = ListWords.all(10, order: .mostFirst)
    #expect(latest.key == "kit.list.allLatestFirst")
    #expect(most.key == "kit.list.allMostFirst")
    #expect(String(localized: most).contains("10"))
    #expect(ListWords.all(4, order: .asSent).key == "kit.list.all")
  }
}
