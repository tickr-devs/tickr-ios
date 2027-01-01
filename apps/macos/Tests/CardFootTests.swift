import AppKit
import FactoryTesting
import SwiftUI
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

/// A card's foot: under the last thing it draws stands the card's own padding, as at its sides.
@MainActor
@Suite(.container) struct CardFootTests {
  /// Width, in points, of the card: about a column of the window's first size.
  static let width: CGFloat = 380
  /// Rows, in points, over the card's foot that hold its outline, not its content.
  static let outline: CGFloat = 4
  /// What drawing and rounding to pixels may add to the padding, in points.
  static let rounding: CGFloat = 2
  /// How far a colour's parts may stand from the card's fill and still be the fill, of 1.
  static let sameColour: CGFloat = 0.02
  /// How often the fixtures are looked for.
  static let poll: Duration = .milliseconds(50)

  @Test("The risk room ends with the card's padding under Limits", .timeLimit(.minutes(1)))
  func riskRoom() async throws {
    let model = PreviewAPI.model()
    while model.status == nil || model.settings == nil || model.watching == nil { try await Task.sleep(for: Self.poll) }
    let foot = try emptyFoot(RiskRoomCard().environment(model))
    #expect(abs(foot - Tokens.Space.l) <= Self.rounding)
  }

  /// The height, in points, of the rows at the foot of `card` that hold nothing but its fill.
  private func emptyFoot(_ card: some View) throws -> CGFloat {
    let hosted = NSHostingView(rootView: card.frame(width: Self.width))
    hosted.appearance = NSAppearance(named: .aqua)
    hosted.frame = CGRect(origin: .zero, size: hosted.fittingSize)
    hosted.layoutSubtreeIfNeeded()
    let bitmap = try #require(hosted.bitmapImageRepForCachingDisplay(in: hosted.bounds))
    hosted.cacheDisplay(in: hosted.bounds, to: bitmap)
    let scale = CGFloat(bitmap.pixelsHigh) / hosted.bounds.height
    let inset = Int(Tokens.Space.l * scale)
    let first = bitmap.pixelsHigh - 1 - Int(Self.outline * scale)
    let fill = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: first))
    let drawn = stride(from: first, through: 0, by: -1).first { row in
      (inset..<bitmap.pixelsWide - inset).contains { column in
        bitmap.colorAt(x: column, y: row).map { !Self.same($0, fill) } ?? false
      }
    }
    return CGFloat(bitmap.pixelsHigh - 1 - (try #require(drawn))) / scale
  }

  private static func same(_ one: NSColor, _ other: NSColor) -> Bool {
    abs(one.redComponent - other.redComponent) < sameColour && abs(one.greenComponent - other.greenComponent) < sameColour
      && abs(one.blueComponent - other.blueComponent) < sameColour
  }
}
