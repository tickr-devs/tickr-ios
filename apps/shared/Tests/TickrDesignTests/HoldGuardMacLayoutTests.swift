#if os(macOS)
import SwiftUI
import Testing
@testable import TickrDesign

/// The Mac's Positions card around a close, laid out offscreen: wherever the pointer finished a
/// hold on Close, no card that comes to stand there takes the next press at once.
@MainActor @Suite struct HoldGuardMacLayoutTests {
  /// The Mac's two commands of a position, side by side or, in a narrow window, stacked.
  static let columns = 2
  nonisolated static let widths: [CGFloat] = [720, 300]
  /// What stands above the commands, before and during the close (its steps leave the title row
  /// about this much lower), in points.
  static let above: CGFloat = 220
  static let aboveClosing: CGFloat = 198
  static let start = Date(timeIntervalSince1970: 1_700_000_000)
  /// Steps between the tried points, in points.
  static let grid: CGFloat = 8

  /// The frames the commands got, by their title.
  @MainActor private final class Frames {
    private(set) var all: [String: CGRect] = [:]

    /// Notes the frame; the clear view it returns stands behind the card.
    func note(_ title: String, _ frame: CGRect) -> Color {
      all[title] = frame
      return .clear
    }
  }

  private func frames(_ titles: [String], above: CGFloat, width: CGFloat) -> [String: CGRect] {
    let frames = Frames()
    let renderer = ImageRenderer(content: VStack(alignment: .leading, spacing: Tokens.Space.m) {
      Color.clear.frame(height: above)
      CommandColumns(columns: Self.columns) {
        ForEach(titles, id: \.self) { title in
          ActionCard(Text(verbatim: title), done: Text(verbatim: title), consequence: Text(verbatim: title),
            symbol: Symbols.failure, tone: .loss, press: .hold(seconds: Tokens.Hold.closeSeconds)) {}
            .background {
              GeometryReader { geometry in
                frames.note(title, geometry.frame(in: .global))
              }
            }
        }
      }
    }
    .frame(width: width))
    #expect(renderer.cgImage != nil)
    return frames.all
  }

  @Test("After Close is held, Close all and the next Close wait wherever they come under the pointer", arguments: widths)
  func closeThenAnotherCard(width: CGFloat) throws {
    let before = frames(["Close MVLD", "Close all"], above: Self.above, width: width)
    let held = try #require(before["Close MVLD"])
    let closing = frames(["Close all"], above: Self.aboveClosing, width: width)
    let after = frames(["Close QRTZ", "Close all"], above: Self.above, width: width)
    try #require(closing.count == 1 && after.count == 2)
    let close = UUID()
    var reached = 0
    for (later, seconds) in [(closing, 2.0), (after, 4.0)] {
      for (title, frame) in later where frame != before[title] {
        for x in stride(from: held.minX, to: held.maxX, by: Self.grid) {
          for y in stride(from: held.minY, to: held.maxY, by: Self.grid) where frame.contains(CGPoint(x: x, y: y)) {
            reached += 1
            let holds = HoldGuard()
            holds.fingerLanded(at: Self.start.addingTimeInterval(-Tokens.Hold.closeSeconds))
            holds.held(close, in: held, at: Self.start)
            // The button stayed down until the card came.
            let came = Self.start.addingTimeInterval(seconds)
            holds.fingerLifted(at: came)
            let press = came.addingTimeInterval(1)
            #expect(!holds.allows(UUID(), in: frame, placed: came, since: came, at: press), "\(title) at \(x), \(y)")
          }
        }
      }
    }
    #expect(reached > 0, "another card does come under the pointer")
  }
}
#endif
