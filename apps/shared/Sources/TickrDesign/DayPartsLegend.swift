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
