import SwiftUI
import TickrKit

/// Why the stock was bought, over its chart: a button for every rule of the set with a tick where it
/// held at the buy and a cross where it did not, and under them the indicators the set does not
/// use. A press shades where that one held during the day.
struct BacktestSignals: View {
  @Binding var chart: BacktestChart
  let wide: Bool

  var body: some View {
    if wide {
      // Beside the chat of a small window the card is as narrow as a phone's.
      ViewThatFits(in: .horizontal) {
        rows(wide: true)
          .frame(minWidth: Tokens.Backtest.signalsBeside, idealWidth: Tokens.Backtest.signalsBeside,
            maxWidth: .infinity, alignment: .leading)
        rows(wide: false)
      }
    } else {
      rows(wide: false)
    }
  }

  private func rows(wide: Bool) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      if wide {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
            heading
            metLine(BacktestText.rulesMet)
          }
          .frame(width: Tokens.Backtest.headingWidth, alignment: .leading)
          ChipFlow(spacing: Tokens.Space.xs) { used(steps: true) }
        }
        if !rest.isEmpty {
          HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
            restTitle.frame(width: Tokens.Backtest.headingWidth, alignment: .leading)
            ChipFlow(spacing: Tokens.Space.xs) { others(steps: true) }
          }
        }
      } else {
        narrowHeading
        ChipFlow(spacing: Tokens.Space.s) { used(steps: false) }
        if !rest.isEmpty {
          restTitle
          // Scrolls from edge to edge of the card, whose sides are this far from the words.
          ScrollView(.horizontal) { HStack(spacing: Tokens.Space.s) { others(steps: false) } }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, Tokens.Space.m, for: .scrollContent)
            .padding(.horizontal, -Tokens.Space.m)
        }
      }
    }
  }

  // MARK: Words

  private var heading: some View {
    Text(headingText)
      .font(Tokens.Typography.callout.weight(.semibold))
      .foregroundStyle(Palette.textPrimary)
      .accessibilityAddTraits(.isHeader)
  }

  private var headingText: LocalizedStringResource {
    switch chart.heading {
    case .bought(let time, _, of: 1): BacktestText.boughtAt(ClockText.minutes(time))
    case .bought(let time, let number, let count): BacktestText.buyOf("\(number)", "\(count)", ClockText.minutes(time))
    case .refused(let time, _): BacktestText.refusedAt(ClockText.minutes(time))
    case .closest(let time): BacktestText.closestAt(ClockText.minutes(time))
    case .playing(let time): BacktestText.nowAt(ClockText.minutes(time))
    case .nothing: BacktestText.notBought
    }
  }

  @ViewBuilder private func metLine(_ words: (String, String) -> LocalizedStringResource) -> some View {
    if let met = chart.met {
      Text(words("\(met.held)", "\(met.all)"))
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
    }
  }

  private var narrowHeading: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.s) {
        heading
        metLine(BacktestText.met)
        Spacer(minLength: .zero)
        BacktestStepper(chart: $chart)
      }
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        heading
        HStack {
          metLine(BacktestText.met)
          Spacer(minLength: .zero)
          BacktestStepper(chart: $chart)
        }
      }
    }
  }

  private var restTitle: some View {
    Text(BacktestText.notInRules)
      .font(Tokens.Typography.caption)
      .foregroundStyle(Palette.textTertiary)
  }

  // MARK: Buttons

  private var rest: [BacktestSignalV1] { chart.stock.otherSignals }

  @ViewBuilder private func used(steps: Bool) -> some View {
    BacktestSignalButton(name: BacktestText.allRules, held: chart.met.map { $0.held == $0.all }, signal: .all,
      chart: $chart, steps: steps, outlined: false)
    ForEach(chart.stock.usedSignals, id: \.rule) { signal in
      if let name = BacktestText.short(signal.rule) {
        BacktestSignalButton(name: name, held: chart.held(signal.rule), signal: .rule(signal.rule), chart: $chart,
          steps: steps, outlined: false)
      }
    }
  }

  private func others(steps: Bool) -> some View {
    ForEach(rest, id: \.rule) { signal in
      if let name = BacktestText.short(signal.rule) {
        BacktestSignalButton(name: name, held: nil, signal: .rule(signal.rule), chart: $chart, steps: steps,
          outlined: true)
      }
    }
  }
}

/// One indicator. On a wide screen the chosen one holds the steps through its stretches.
struct BacktestSignalButton: View {
  let name: LocalizedStringResource
  /// Whether it held at the minute the heading names; nil where that is not asked.
  let held: Bool?
  let signal: BacktestSignal
  @Binding var chart: BacktestChart
  let steps: Bool
  /// An indicator outside the rules: an outline, no fill.
  let outlined: Bool

  private var chosen: Bool { chart.signal == signal }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Backtest.signalRadius, style: .continuous)
    HStack(spacing: .zero) {
      Button { chart.choose(signal) } label: {
        HStack(spacing: Tokens.Space.xs) {
          if let held {
            Image(systemName: held ? BacktestSymbols.held : BacktestSymbols.missed)
              .font(Tokens.Typography.chevron)
              .foregroundStyle(held ? Palette.profitText : Palette.droppedText)
          }
          Text(name)
        }
        .font(Tokens.Typography.caption.weight(.semibold))
        .foregroundStyle(chosen || held != nil ? Palette.textPrimary : Palette.textTertiary)
        .padding(.horizontal, Tokens.Space.s)
        .frame(minHeight: Tokens.Backtest.signalHeight)
        .contentShape(.rect)
      }
      .buttonStyle(.glyph)
      .accessibilityLabel(Text(name))
      .accessibilityValue(held.map { Text($0 ? BacktestText.isMet : BacktestText.isNotMet) } ?? Text(verbatim: ""))
      .accessibilityAddTraits(chosen ? .isSelected : [])
      .accessibilityIdentifier(BacktestID.signal)
      if steps, chosen { BacktestStepper(chart: $chart) }
    }
    .background(fill, in: shape)
    .overlay(shape.strokeBorder(chosen ? Palette.info : outlined ? Palette.separatorStrong : .clear,
      lineWidth: chosen ? Tokens.Stroke.regular : Tokens.Stroke.thin))
    .fixedSize()
  }

  private var fill: Color {
    if let held { return (held ? Palette.profit : Palette.dropped).opacity(Tokens.Backtest.verdict) }
    return chosen ? Palette.selection : outlined ? .clear : Palette.chipFill
  }
}

/// "‹ 2 of 14 ›": the stretches of the chosen indicator.
struct BacktestStepper: View {
  @Binding var chart: BacktestChart

  var body: some View {
    let count = chart.spans.count
    if let place = chart.spanPlace {
      HStack(spacing: .zero) {
        step(Symbols.previous, BacktestText.previousSignal, -1, enabled: place > 0)
        Text(BacktestText.spanOf("\(place + 1)", "\(count)"))
          .font(Tokens.Typography.captionMono)
          .foregroundStyle(Palette.textSecondary)
        step(Symbols.next, BacktestText.nextSignal, 1, enabled: place + 1 < count)
      }
      .fixedSize()
    } else {
      Text(BacktestText.noSpan)
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
        .padding(.trailing, Tokens.Space.s)
    }
  }

  private func step(
    _ symbol: String, _ name: LocalizedStringResource, _ step: Int, enabled: Bool
  ) -> some View {
    Button { chart.stepSpan(step) } label: {
      Image(systemName: symbol)
        .font(Tokens.Typography.chevron)
        .foregroundStyle(Palette.textPrimary)
        .frame(minWidth: Tokens.Size.iconButtonCompact, minHeight: Tokens.Backtest.signalHeight)
        .contentShape(.rect)
        .dimmedWhenDisabled()
    }
    .buttonStyle(.glyph)
    .disabled(!enabled)
    .accessibilityLabel(Text(name))
  }
}

/// SF Symbols of the Backtest.
public enum BacktestSymbols {
  /// A rule that held at the minute, and one that did not.
  static let held = "checkmark"
  static let missed = "xmark"
  static let zoomIn = "plus"
  static let zoomOut = "minus"
  /// The section in a sidebar or a list.
  public static let section = "clock.arrow.trianglehead.counterclockwise.rotate.90"
}
