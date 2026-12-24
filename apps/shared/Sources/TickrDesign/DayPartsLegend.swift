import SwiftUI
import TickrKit

/// The Today ring's legend (board PTodayRing): one line per part of the day that is not zero, a
/// dot in its sign's colour before "Closed −$37.84" or "Open +$158.90". While the result waits for
/// prices, the lines of `waiting` (`Board.todayPartsWaiting`) as skeletons, so nothing below them
/// moves when the figures come.
public struct DayPartsLegend: View {
  let parts: Board.DayParts?
  let waiting: Board.DayParts?
  let amount: (Decimal) -> String
  let font: Font

  public init(
    _ parts: Board.DayParts?, waiting: Board.DayParts? = nil, font: Font, amount: @escaping (Decimal) -> String
  ) {
    self.parts = parts
    self.waiting = waiting
    // A figure inside "Closed +$82.73" never breaks across lines when the line wraps.
    self.amount = { Money.unbroken(amount($0)) }
    self.font = font
  }

  public var body: some View {
    if let lines = (parts ?? waiting)?.legend(amount), !lines.isEmpty {
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        ForEach(lines.indices, id: \.self) { index in
          // A line too long for the width breaks after its word; an amount wider than that takes a
          // smaller text size.
          SizedToFit {
            HStack(spacing: Tokens.Space.xs) {
              Circle()
                .fill(Tone.result(lines[index].result).fill)
                .frame(width: Tokens.Size.dot, height: Tokens.Size.dot)
              WholeWords(lines[index].text)
                .font(font)
                .foregroundStyle(Palette.textSecondary)
            }
          }
          .skeleton(parts == nil)
        }
      }
      .accessibilityElement(children: .combine)
    }
  }
}

/// The same parts in one line under a result that includes both: "Closed +$133.38 · Open +$16.53",
/// or each part on its own line where one does not hold both, so a word keeps its sum. Nothing
/// while no position is open, since the result is then the closed trades' alone; a skeleton while
/// the open part waits for prices.
public struct DayPartsLine: View {
  let parts: Board.DayParts?
  let waiting: Board.DayParts?

  static let separator = " · "

  public init(_ parts: Board.DayParts?, waiting: Board.DayParts?) {
    self.parts = parts
    self.waiting = waiting
  }

  public var body: some View {
    if let waiting, waiting.open != 0 {
      let words = (parts ?? waiting).words(Self.amount)
      ViewThatFits(in: .horizontal) {
        Text(verbatim: words.joined(separator: Self.separator))
        VStack(alignment: .leading, spacing: 0) {
          ForEach(words, id: \.self) { Text(verbatim: $0) }
        }
      }
      .font(Tokens.Typography.caption)
      .monospacedDigit()
      .foregroundStyle(Palette.textTertiary)
      .fixedSize(horizontal: false, vertical: true)
      .skeleton(parts == nil)
    }
  }

  private static func amount(_ value: Decimal) -> String { Money.unbroken(Money.signedUSD(value)) }
}
