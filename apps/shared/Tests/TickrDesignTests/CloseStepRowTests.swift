import Foundation
import SwiftUI
import Testing
@testable import TickrDesign
import TickrKit

/// The three steps of a close stand in a row only where each holds its longest word whole.
@MainActor
@Suite struct CloseStepRowTests {
  /// A six-figure count of shares, wider than any word of the steps.
  static let shares: Decimal = 123_456

  @Test("A count of shares is one word of its step")
  func countIsOneWord() {
    #expect(CloseProgress.words("Selling 123,456") == ["Selling", "123,456"])
    #expect(CloseProgress.words("Sold 4 of 123,456") == ["Sold", "4", "of", "123,456"])
  }

  @Test("A close whose stop is not confirmed off waits at its first step; nothing after it is done")
  func waitsAtItsStop() {
    #expect(CloseProgress.marks(.stopUnconfirmed) == [.failed, .waiting, .waiting])
    #expect(CloseProgress.marks(.held) == [.done, .failed, .waiting])
  }

  #if canImport(AppKit)
  @Test("One point too narrow for the longest words the steps stack; from there on they stand in a row")
  func stacksBeforeACountBreaks() throws {
    let least = Self.width("Stop", .regular) + Self.width("123,456", .semibold) + Self.width("Sold", .regular)
      + Tokens.Space.s * 2
    let narrow = try Self.height(width: least.rounded(.down) - 1)
    let wide = try Self.height(width: least.rounded(.up) + 1)
    // A stack has two more bars, one more line and two more gaps than a row of two-line steps.
    #expect(narrow > wide + CloseProgress.barHeight)
  }

  private static func height(width: CGFloat) throws -> CGFloat {
    let close = try JSONDecoder().decode(PositionCloseV1.self, from: Data("""
      {"symbol": "ABCD", "step": "selling", "sold_quantity": "0", "since": null}
      """.utf8))
    let steps = CloseProgress(close, quantity: shares).frame(width: width)
      .environment(\.locale, Locale(identifier: "en_US"))
    return NSHostingView(rootView: steps).fittingSize.height
  }

  private static func width(_ word: String, _ weight: Font.Weight) -> CGFloat {
    let text = Text(verbatim: word).font(Tokens.Typography.caption.weight(weight)).fixedSize()
    return NSHostingView(rootView: text).fittingSize.width
  }
  #endif
}
