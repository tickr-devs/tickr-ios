#if os(macOS)
import SwiftUI
import Testing
@testable import TickrDesign

/// The Mac's Positions card around a close, laid out offscreen: the small Close all in its header, and
/// one Close for the position shown. Wherever the pointer finished a hold on Close, no card that comes to
/// stand there takes the next press at once.
@MainActor @Suite struct HoldGuardMacLayoutTests {
  /// The row of a position's commands (`BotControls.columns`).
  static let columns = 2
  nonisolated static let widths: [CGFloat] = [720, 300]
  /// What stands between the header and Close, in points.
  static let above: CGFloat = 220
  static let start = Date(timeIntervalSince1970: 1_700_000_000)
  /// Steps between the tried points, in points.
  static let grid: CGFloat = 8
  /// The commands by their title.
  static let closeAll = "Close all"
  static let closed = "Close MVLD"
  static let next = "Close QRTZ"

  /// The frames the commands got, by their title.
  @MainActor private final class Frames {
    private(set) var all: [String: CGRect] = [:]

    /// Notes the frame; the clear view it returns stands behind the card.
    func note(_ title: String, _ frame: CGRect) -> Color {
      all[title] = frame
      return .clear
    }
  }

  private func card(_ title: String, compact: Bool, in frames: Frames) -> some View {
    let words = Text(verbatim: title)
    return ActionCard(words, done: words, consequence: words, symbol: Symbols.failure, tone: .loss,
      press: .hold(seconds: Tokens.Hold.closeSeconds), compact: compact ? words : nil) {}
      .background {
        GeometryReader { geometry in
          frames.note(title, geometry.frame(in: .global))
        }
      }
  }

  /// The card with the position whose Close is `title`, Close all in its header while `closeAll`.
  private func frames(_ title: String, closeAll: Bool, width: CGFloat) -> [String: CGRect] {
    let frames = Frames()
    let renderer = ImageRenderer(content: VStack(alignment: .leading, spacing: Tokens.Space.m) {
      HStack {
        Text(verbatim: title)
        Spacer()
        if closeAll { card(Self.closeAll, compact: true, in: frames).fixedSize() }
      }
      Color.clear.frame(height: Self.above)
      CommandColumns(columns: Self.columns) { card(title, compact: false, in: frames) }
    }
    .frame(width: width))
    #expect(renderer.cgImage != nil)
    return frames.all
  }

  @Test("After Close is held, the next position's Close waits where it comes under the pointer", arguments: widths)
  func closeThenTheNext(width: CGFloat) throws {
    let before = frames(Self.closed, closeAll: true, width: width)
    let held = try #require(before[Self.closed])
    // Three positions became two, and two became one: then Close all left the header too.
    let two = frames(Self.next, closeAll: true, width: width)
    let one = frames(Self.next, closeAll: false, width: width)
    try #require(two.count == 2 && one.count == 1)
    #expect(two[Self.next] == held, "the next Close takes exactly the held one's place")
    for (layout, name) in [(two, "two left"), (one, "one left")] {
      let frame = try #require(layout[Self.next])
      var reached = 0
      for x in stride(from: held.minX, to: held.maxX, by: Self.grid) {
        for y in stride(from: held.minY, to: held.maxY, by: Self.grid) where frame.contains(CGPoint(x: x, y: y)) {
          reached += 1
          let holds = HoldGuard()
          holds.fingerLanded(at: Self.start.addingTimeInterval(-Tokens.Hold.closeSeconds))
          holds.held(UUID(), in: held, at: Self.start)
          // The button stayed down until the card came.
          let came = Self.start.addingTimeInterval(4)
          holds.fingerLifted(at: came)
          let press = came.addingTimeInterval(1)
          #expect(!holds.allows(UUID(), in: frame, placed: came, since: came, at: press), "\(name) at \(x), \(y)")
        }
      }
      #expect(reached > 0, "\(name): the next Close does come under the pointer")
    }
  }

  @Test("Close all in the header is never where the pointer held Close", arguments: widths)
  func closeAllStandsApart(width: CGFloat) throws {
    let layout = frames(Self.closed, closeAll: true, width: width)
    let close = try #require(layout[Self.closed])
    let all = try #require(layout[Self.closeAll])
    #expect(!all.insetBy(dx: -Tokens.Hold.touchReach, dy: -Tokens.Hold.touchReach).intersects(close))
  }
}
#endif
