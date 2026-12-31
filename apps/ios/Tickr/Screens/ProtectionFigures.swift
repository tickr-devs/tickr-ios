import SwiftUI
import TickrDesign
import TickrKit

/// The three figures of a position's protection: the planned loss, the distance to the stop, and the
/// worst and best result it has had. In a row where they fit it, else one under another.
struct ProtectionFigures: View {
  /// Digits after the point of the distance to the stop, in percent.
  static let percentDigits = 1

  let entry: Decimal
  let stop: Decimal?
  let quantity: Decimal
  let marks: PositionMarks?

  /// "−0.6 / +1.2 R", or the whole position's dollars while R is undefined (a close took the stop
  /// off, or there was none); a dash without bars (a live bid alone cannot say how far the price went).
  static func excursion(_ marks: PositionMarks?) -> String {
    guard let marks, let adverse = marks.adverse, let favorable = marks.favorable else { return Format.missing }
    if let adverseR = marks.adverseR, let favorableR = marks.favorableR {
      return Money.signed(adverseR, fractionDigits: 1) + Format.slash + Risk.text(favorableR)
    }
    return Money.unbroken(Money.signedUSD(adverse)) + Format.slash + Money.unbroken(Money.signedUSD(favorable))
  }

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .top, spacing: Tokens.Space.s) { figures(whole: true) }
      // A long value still wraps here: at large text sizes it is wider than the screen, and would
      // push the whole tab off its left edge.
      VStack(alignment: .leading, spacing: Tokens.Space.s) { figures(whole: false) }
    }
  }

  @ViewBuilder private func figures(whole: Bool) -> some View {
    figure(L10n.Positions.maxLoss,
      Risk.plannedLoss(entry: entry, stop: stop, quantity: quantity).map(Money.usd) ?? Format.missing, whole: whole)
    figure(L10n.Positions.toStop, Risk.toStop(last: marks?.last, stop: stop).map {
      Percent.signed(fraction: $0, fractionDigits: Self.percentDigits)
    } ?? Format.missing, whole: whole)
    figure(L10n.Positions.excursion, Self.excursion(marks), whole: whole)
  }

  /// One figure: its name over a bold mono value, as on the board; `whole` keeps the value on one line.
  private func figure(_ label: LocalizedStringResource, _ value: String, whole: Bool) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(label)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textTertiary)
      Text(verbatim: value)
        .font(Tokens.Typography.subheadlineMonoBold)
        .foregroundStyle(Palette.textPrimary)
        .contentTransition(.numericText())
        .fixedSize(horizontal: whole, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}
