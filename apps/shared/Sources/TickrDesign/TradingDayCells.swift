import SwiftUI
import TickrKit

/// One weekday of the trading day calendar: its date, a short result tinted by its size, and its
/// marks (½ for a half day, an amber dot for a day that needs a look); a closed day hatched, the
/// next session dashed, the picked day ringed in blue. VoiceOver reads it as one phrase.
struct DayPickCell: View {
  /// Least height of a day's cell, in points: a comfortable touch target.
  static let height: CGFloat = 48
  /// How far a cell presses in while held (none with Reduce Motion).
  static let pressedScale: CGFloat = 0.94
  /// Between the parts of a cell's spoken phrase.
  static let phraseSeparator = ", "

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let day: WireDate
  let kind: DayPick.Kind
  /// The month's largest result, by size, that the tint is scaled against.
  let largest: Decimal
  let chosen: Bool
  let action: () -> Void

  /// A recorded day, today or an available day can be picked; a closed day, the next session and
  /// an empty day can't.
  private var picks: Bool {
    switch kind {
    case .recorded, .today, .available: return true
    case .closed, .next, .empty: return false
    }
  }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.small, style: .continuous)
    Button(action: action) {
      // The words keep the column's width and wrap if they must, never push the month wider.
      VStack(spacing: Tokens.Space.xxs) {
        HStack(spacing: Tokens.Space.xxs) {
          Text(verbatim: String(day.day))
            .font(Tokens.Typography.calloutMono.bold())
          marks
        }
        caption
      }
      .padding(.vertical, Tokens.Space.xs)
      .padding(.horizontal, Tokens.Space.xxs)
      .frame(maxWidth: .infinity, minHeight: Self.height)
      .foregroundStyle(picks ? Palette.textPrimary : Palette.textQuaternary)
      .background { fill(shape) }
      .overlay { outline(shape) }
      .contentShape(shape)
    }
    .buttonStyle(DayPickPress(scale: reduceMotion ? 1 : Self.pressedScale))
    .disabled(!picks)
    // The grid stops growing at `TradingDayPicker.largestGridText`; a long
    // press shows the cell's words large, as the tab bar does.
    .accessibilityShowsLargeContentViewer()
    .accessibilityLabel(Text(verbatim: phrase))
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }

  @ViewBuilder
  private var marks: some View {
    if case .recorded(let summary, let half) = kind {
      if half {
        Text(DayPickWords.halfMark)
          .font(Tokens.Typography.annotationBold)
          .foregroundStyle(Palette.textTertiary)
      }
      if summary.clean.verdict == .notClean {
        Circle()
          .fill(Palette.warning)
          .frame(width: Tokens.Size.dotSmall, height: Tokens.Size.dotSmall)
      }
    }
  }

  @ViewBuilder
  private var caption: some View {
    switch kind {
    case .recorded(let summary, _):
      Text(verbatim: Money.signedWholeUSD(summary.resultUsd.value))
        .font(Tokens.Typography.annotationBold)
        .foregroundStyle(Tone.result(summary.resultUsd.value, fractionDigits: 0).text)
        .fixedSize(horizontal: false, vertical: true)
    case .closed:
      Text(DayPickWords.closed)
        .font(Tokens.Typography.annotation)
        .fixedSize(horizontal: false, vertical: true)
    case .next:
      Text(DayPickWords.next)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.infoText)
        .fixedSize(horizontal: false, vertical: true)
    case .today:
      Circle()
        .fill(Palette.accent)
        .frame(width: Tokens.Size.dotSmall, height: Tokens.Size.dotSmall)
    case .empty, .available:
      EmptyView()
    }
  }

  @ViewBuilder
  private func fill(_ shape: RoundedRectangle) -> some View {
    switch kind {
    case .recorded(let summary, _):
      shape.fill(Tone.result(summary.resultUsd.value, fractionDigits: 0).text
        .opacity(DayPick.tint(summary.resultUsd.value, largest: largest)))
    case .closed:
      shape.fill(Palette.surfaceSunken)
        .overlay { Hatch(Palette.textQuaternary, moving: false).clipShape(shape) }
    case .today, .next, .empty, .available:
      Color.clear
    }
  }

  @ViewBuilder
  private func outline(_ shape: RoundedRectangle) -> some View {
    if chosen {
      shape.strokeBorder(Palette.info, lineWidth: Tokens.Stroke.bold)
    } else if kind == .next {
      shape.strokeBorder(Palette.textQuaternary,
        style: StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dashFine))
    } else if kind == .today {
      shape.strokeBorder(Palette.accent, lineWidth: Tokens.Stroke.thin)
    } else if kind == .available {
      shape.strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin)
    }
  }

  /// "Friday, November 20, loss $92.02, 7 trades, needs a look".
  private var phrase: String {
    var style = Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day().locale(.app)
    style.timeZone = WireDate.newYork.timeZone
    var parts = [day.noonInNewYork.formatted(style)]
    switch kind {
    case .recorded(let summary, let half):
      parts.append(String(localized: Self.resultWords(summary.resultUsd.value)))
      parts.append(String(localized: DayPickWords.trades(summary.trades)))
      if half { parts.append(String(localized: DayPickWords.halfDay)) }
      if summary.clean.verdict == .notClean { parts.append(String(localized: DayPickWords.needsLook)) }
    case .closed: parts.append(String(localized: DayPickWords.closed))
    case .today: parts.append(String(localized: DayPickWords.todayWords))
    case .next: parts.append(String(localized: DayPickWords.nextSession))
    case .empty, .available: parts.append(String(localized: DayPickWords.noRecords))
    }
    return parts.joined(separator: Self.phraseSeparator)
  }

  /// "profit $17.40", "loss $92.02", "no gain or loss", as shown to the cent.
  static func resultWords(_ result: Decimal) -> LocalizedStringResource {
    let shown = Money.rounded(result, Money.centsDigits)
    let amount = Money.usd(abs(result))
    if shown > 0 { return DayPickWords.profitWords(amount) }
    if shown < 0 { return DayPickWords.lossWords(amount) }
    return DayPickWords.evenWords
  }
}

/// A day cell pressed in while held.
private struct DayPickPress: ButtonStyle {
  let scale: CGFloat

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? scale : 1)
      .animation(Tokens.Motion.quick, value: configuration.isPressed)
  }
}

/// What the cells' colours and marks mean, and the month's recorded days with their total.
struct DayPickLegend: View {
  /// Corner radius of a colour swatch, in points.
  static let swatchRadius: CGFloat = 2

  let days: Int
  let total: Decimal?

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.m) {
        items
        Spacer(minLength: 0)
        totalText
      }
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        HStack(spacing: Tokens.Space.m) { items }
        totalText
      }
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        items
        totalText
      }
    }
    .font(Tokens.Typography.annotation)
    .foregroundStyle(Palette.textTertiary)
  }

  @ViewBuilder
  private var items: some View {
    item(DayPickWords.profit) { swatch(Tone.profit.text) }
    item(DayPickWords.loss) { swatch(Tone.series.text) }
    item(DayPickWords.needsLook) {
      Circle().fill(Palette.warning).frame(width: Tokens.Size.dotSmall, height: Tokens.Size.dotSmall)
    }
    item(DayPickWords.halfDay) { Text(DayPickWords.halfMark).font(Tokens.Typography.annotationBold) }
  }

  @ViewBuilder
  private var totalText: some View {
    if let total {
      Text(DayPickWords.monthTotal(days, Money.signedUSD(total)))
        .foregroundStyle(Palette.result(total))
        // Wraps at the largest text sizes rather than widening the calendar past the screen.
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private func item<Mark: View>(_ title: LocalizedStringResource, @ViewBuilder mark: () -> Mark) -> some View {
    HStack(spacing: Tokens.Space.xs) {
      mark().accessibilityHidden(true)
      Text(title).fixedSize()
    }
  }

  private func swatch(_ color: Color) -> some View {
    RoundedRectangle(cornerRadius: Self.swatchRadius, style: .continuous)
      .fill(color.opacity(DayPick.mostTint))
      .frame(width: Tokens.Size.dot, height: Tokens.Size.dot)
  }
}

/// The picked day: its date, its trades, wins and losses, and its result, large.
struct DayPickSummary: View {
  /// Between the counts.
  static let separator = " · "

  let day: WireDate
  let summary: DaySummary?
  let today: WireDate

  var body: some View {
    // The result beside the day, or under it when both don't fit (the largest text sizes).
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.m) {
        words
        Spacer(minLength: Tokens.Space.s)
        result
      }
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        words
        result
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Tokens.Space.m)
    .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous))
    .accessibilityElement(children: .combine)
  }

  private var words: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(verbatim: DayText.day(day))
        .font(Tokens.Typography.bodyMedium)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
      Text(verbatim: counts)
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  @ViewBuilder
  private var result: some View {
    if let summary, day != today {
      Text(verbatim: Money.signedUSD(summary.resultUsd.value))
        .font(Tokens.Typography.headlineMono)
        .foregroundStyle(Palette.result(summary.resultUsd.value))
        .fixedSize()
    }
  }

  private var counts: String {
    // Only today is live; a past day without a record (a Lab replay day the journal lacks) says so.
    if day == today { return String(localized: DayPickWords.liveSummary) }
    guard let summary else { return String(localized: DayPickWords.noRecords) }
    return String(localized: DayPickWords.trades(summary.trades)) + Self.separator
      + String(localized: DayPickWords.winsLosses(summary.wins, summary.losses))
  }
}
