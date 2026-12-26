import Testing
@testable import TickrScreens
import UIKit

/// The iPad bar's calendar and gear carry their own size. Left to the bar, they shrink to the
/// symbol's default size while the status's age stands beside them.
@MainActor
@Suite("The iPad bar's symbols")
struct BarSymbolTests {
  @Test("The symbol carries the size it has alone in the bar", arguments: ["calendar", "gearshape"])
  func ownSize(name: String) throws {
    let bare = try #require(UIImage(systemName: name))
    let image = try #require(BarSymbol.image(name))
    #expect(image.size.width > bare.size.width)
    #expect(image.isSymbolImage)
  }
}
