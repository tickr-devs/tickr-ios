import SwiftUI
import TickrKit

/// The Today ring's legend (board PTodayRing): one line per part of the day that is not zero, a
/// dot in its sign's colour before "Closed −$37.84" or "Open +$158.90". Nothing while the result
/// waits for prices.
public struct DayPartsLegend: View {
  let parts: Board.DayParts?
  let amount: (Decimal) -> String
  let font: Font

  public init(_ parts: Board.DayParts?, font: Font, amount: @escaping (Decimal) -> String) {
    self.parts = parts
    self.amount = amount
    self.font = font
  }

  public var body: some View {
    if let lines = parts?.legend(amount), !lines.isEmpty {
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        ForEach(lines.indices, id: \.self) { index in
          HStack(spacing: Tokens.Space.xs) {
            Circle()
              .fill(Tone.result(lines[index].result).fill)
              .frame(width: Tokens.Size.dot, height: Tokens.Size.dot)
            Text(verbatim: lines[index].text)
              .font(font)
              .foregroundStyle(Palette.textSecondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }
      .accessibilityElement(children: .combine)
    }
  }
}
