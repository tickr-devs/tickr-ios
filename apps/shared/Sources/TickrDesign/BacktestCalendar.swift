import SwiftUI
import TickrKit

/// Chooses the first and the last day of a backtest among the days there is history for, each with
/// its result where the chosen rules have one.
public struct BacktestCalendar: View {
  let model: BacktestModel
  /// Told when the person is done, with the days chosen or without.
  let done: @MainActor () -> Void
  @State private var period: BacktestPeriod
  @State private var month: DayCalendar.Month

  /// Nil without a past day.
  public init?(model: BacktestModel, done: @escaping @MainActor () -> Void) {
    guard let period = BacktestPeriod(days: model.catalog?.days.map(\.day) ?? [], first: model.first, last: model.last)
    else { return nil }
    self.model = model
    self.done = done
    _period = State(initialValue: period)
    _month = State(initialValue: DayCalendar.Month(period.last))
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      header
      grid
      Text(period.half ? BacktestText.tapLast : BacktestText.tapFirst)
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
      ChipFlow(spacing: Tokens.Space.s) {
        ForEach(BacktestPeriod.quick.filter { $0 <= period.days.count }, id: \.self) { count in
          Button {
            period.takeLast(count)
            month = DayCalendar.Month(period.last)
          } label: { Text(BacktestText.lastDays(count)).font(Tokens.Typography.callout.weight(.semibold)) }
            .buttonStyle(.chip(selected: !period.half && period.quickChoice == count))
        }
      }
      Button {
        model.choose(from: period.first, to: period.last)
        done()
      } label: {
        VStack(spacing: Tokens.Space.xxs) {
          Text(period.first == period.last ? DayPickWords.show : BacktestText.showDays)
          Text(verbatim: BacktestFigures.period(period.first, period.last)).font(Tokens.Typography.captionMono)
        }
        .frame(maxWidth: .infinity)
      }
      .buttonStyle(.action(.primary))
    }
  }

  private var header: some View {
    let months = period.months, place = months.firstIndex(of: month)
    return HStack(spacing: Tokens.Space.s) {
      arrow(Symbols.previous, DayPickWords.previousMonth, place.flatMap { $0 > 0 ? months[$0 - 1] : nil })
      Spacer(minLength: .zero)
      if let first = month.firstDay {
        Text(verbatim: first.formatted(TradingDayPicker.monthStyle))
          .font(Tokens.Typography.calloutMono.bold())
          .foregroundStyle(Palette.textPrimary)
      }
      Spacer(minLength: .zero)
      arrow(Symbols.next, DayPickWords.nextMonth, place.flatMap { $0 + 1 < months.count ? months[$0 + 1] : nil })
    }
    .buttonStyle(.glyph)
  }

  private func arrow(_ symbol: String, _ name: LocalizedStringResource, _ target: DayCalendar.Month?) -> some View {
    Button { if let target { month = target } } label: {
      Image(systemName: symbol)
        .font(Tokens.Typography.chevron)
        .foregroundStyle(Palette.infoText)
        .frame(minWidth: Tokens.Size.touchTarget, minHeight: Tokens.Size.touchTarget)
        .dimmedWhenDisabled()
    }
    .disabled(target == nil)
    .accessibilityLabel(Text(name))
  }

  private var grid: some View {
    Grid(horizontalSpacing: Tokens.Space.xs, verticalSpacing: Tokens.Space.xs) {
      GridRow {
        ForEach(DayPickGrid.weekdays, id: \.self) { name in
          Text(verbatim: name)
            .font(Tokens.Typography.label)
            .foregroundStyle(Palette.textQuaternary)
            .frame(maxWidth: .infinity)
        }
      }
      .accessibilityHidden(true)
      ForEach(Array(BacktestPeriod.weeks(of: month).enumerated()), id: \.offset) { _, week in
        GridRow {
          ForEach(Array(week.enumerated()), id: \.offset) { _, day in
            if let day {
              cell(day)
            } else {
              Color.clear.frame(maxWidth: .infinity, minHeight: DayPickCell.height)
            }
          }
        }
      }
    }
    .dynamicTypeSize(...TradingDayPicker.largestGridText)
  }

  private func cell(_ day: WireDate) -> some View {
    let known = period.days.contains(day), chosen = known && period.holds(day)
    let net = model.result(of: day)?.netUsd.value
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.small, style: .continuous)
    return Button { period.press(day) } label: {
      VStack(spacing: Tokens.Space.xxs) {
        Text(verbatim: String(day.day))
          .font(Tokens.Typography.calloutMono.bold())
          .foregroundStyle(known ? Palette.textPrimary : Palette.textQuaternary)
        if known, let net {
          Text(verbatim: Money.signedWholeUSD(net))
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Tone.result(net, fractionDigits: 0).text)
            .fixedSize()
        }
      }
      .frame(maxWidth: .infinity, minHeight: DayPickCell.height)
      .background(chosen ? Palette.selection : .clear, in: shape)
      .overlay(shape.strokeBorder(chosen ? Palette.info : known ? Palette.separatorStrong : .clear,
        lineWidth: Tokens.Stroke.thin))
      .contentShape(shape)
    }
    .buttonStyle(.glyph)
    .disabled(!known)
    .accessibilityLabel(Text(verbatim: DayText.day(day)))
    .accessibilityValue(Text(verbatim: net.map(Money.signedWholeUSD) ?? ""))
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }
}
