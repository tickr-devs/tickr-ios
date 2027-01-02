import SwiftUI
import TickrKit

/// The sets of rules side by side, each with the colour of its line; the chosen one's results are
/// on screen.
public struct BacktestSetChips: View {
  let model: BacktestModel

  public init(model: BacktestModel) {
    self.model = model
  }

  public var body: some View {
    ScrollViewReader { scroll in
      ScrollView(.horizontal) {
        HStack(spacing: Tokens.Space.s) {
          ForEach(Array(model.sets.enumerated()), id: \.element.id) { place, set in
            Button { model.choose(set: set.id) } label: {
              HStack(spacing: Tokens.Space.xs) {
                BacktestSetDot(place: place)
                Text(verbatim: set.title).font(Tokens.Typography.callout.weight(.semibold))
              }
            }
            .buttonStyle(.chip(selected: set.id == model.setID))
            .disabled(set.rules == nil)
            .accessibilityIdentifier(BacktestID.set)
            .id(set.id)
          }
        }
        // The chosen chip's outline is drawn to its edge.
        .padding(Tokens.Stroke.thin)
      }
      .scrollIndicators(.hidden)
      .scrollClipDisabled()
      .onChange(of: model.setID, initial: true) { _, chosen in
        if let chosen { scroll.scrollTo(chosen) }
      }
    }
  }
}

/// The colour of a set of rules, by its place in the list.
struct BacktestSetDot: View {
  let place: Int

  var body: some View {
    RoundedRectangle(cornerRadius: Tokens.Backtest.setRadius, style: .continuous)
      .fill(Self.color(place))
      .frame(width: Tokens.Size.dot, height: Tokens.Size.dot)
      .accessibilityHidden(true)
  }

  /// Pink stays with losses.
  static let colors = [Palette.info, Palette.warning, Palette.highlight, Palette.orange, Palette.accent, Palette.lime,
    Palette.cyan]

  static func color(_ place: Int) -> Color { colors[place % colors.count] }
}

/// The money of the chosen rules in one line; a press opens them.
public struct BacktestMoneyLink: View {
  let model: BacktestModel

  public init(model: BacktestModel) {
    self.model = model
  }

  public var body: some View {
    if let words = Self.words(model.rules) {
      Button { model.part = .rules } label: {
        HStack(spacing: Tokens.Space.xs) {
          Text(words).font(Tokens.Typography.captionMono)
          Image(systemName: Symbols.next).font(Tokens.Typography.chevron)
        }
        .foregroundStyle(Palette.infoText)
        .touchTarget()
      }
      .buttonStyle(.glyph)
    }
  }

  /// "$20,000 · $1,000 each · 20 at once".
  static func words(_ rules: BacktestRules?) -> LocalizedStringResource? {
    func value(_ rule: BacktestRule, _ unit: BacktestUnit) -> String? {
      rules?.value(.money, rule.rawValue).map { BacktestFigures.value($0, unit: unit) }
    }
    guard let cash = value(.cashUsd, .usd), let each = value(.positionUsd, .usd), let most = value(.positions, .count)
    else { return nil }
    return BacktestText.moneyLine(cash, each, most)
  }
}

/// The chosen days with each one's result; a press shows that day.
public struct BacktestDayStrip: View {
  let model: BacktestModel

  public init(model: BacktestModel) {
    self.model = model
  }

  public var body: some View {
    ScrollViewReader { scroll in
      ScrollView(.horizontal) {
        LazyHStack(spacing: Tokens.Space.s) {
          ForEach(model.days, id: \.self) { day in cell(day).id(day) }
        }
        .padding(Tokens.Stroke.thin)
      }
      .scrollIndicators(.hidden)
      .scrollClipDisabled()
      .fixedSize(horizontal: false, vertical: true)
      .onChange(of: model.day, initial: true) { _, day in
        if let day { scroll.scrollTo(day) }
      }
    }
  }

  private func cell(_ day: WireDate) -> some View {
    let chosen = day == model.day, net = model.result(of: day)?.netUsd.value
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
    return Button { model.choose(day: day) } label: {
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        Text(verbatim: DayText.day(day))
          .font(Tokens.Typography.caption.weight(.semibold))
          .foregroundStyle(chosen ? Palette.textPrimary : Palette.textSecondary)
        Text(verbatim: net.map(Money.signedWholeUSD) ?? Money.missing)
          .font(Tokens.Typography.captionMono.weight(.semibold))
          .foregroundStyle(net.map { Tone.result($0, fractionDigits: 0).text } ?? Palette.textQuaternary)
      }
      .padding(.horizontal, Tokens.Space.m)
      .padding(.vertical, Tokens.Space.s)
      .frame(minWidth: Tokens.Backtest.dayWidth, minHeight: Tokens.Size.touchTarget, alignment: .leading)
      .background(chosen ? Palette.selection : Palette.surface, in: shape)
      .overlay(shape.strokeBorder(chosen ? Palette.info : Palette.separator, lineWidth: Tokens.Stroke.thin))
      .contentShape(shape)
    }
    .buttonStyle(.glyph)
    .accessibilityAddTraits(chosen ? .isSelected : [])
    .accessibilityIdentifier(BacktestID.day)
  }
}

/// How far the server is, why there is no result and why a change was not saved: shown over the
/// results while there is something to say.
public struct BacktestProgress: View {
  let model: BacktestModel

  public init(model: BacktestModel) {
    self.model = model
  }

  public var body: some View {
    if let failure = model.saveFailure {
      HStack(spacing: Tokens.Space.s) {
        ReadFailureNote(BacktestText.notSaved, detail: failure, defersToConnection: false)
        Spacer(minLength: Tokens.Space.s)
        // A change the bot refused is gone: there is nothing to save again.
        if model.unsaved { retry { model.saveAgain() } }
      }
    }
    if let failure = model.runFailure {
      HStack(spacing: Tokens.Space.s) {
        ReadFailureNote(BacktestText.failed, detail: failure, defersToConnection: false)
        Spacer(minLength: Tokens.Space.s)
        retry { model.calculate() }
      }
    } else if let until = model.waitsUntil(now: .now), model.run?.state != .done {
      InfoCaption(BacktestText.waits(ClockText.minutes(until)), tone: .warning)
    } else if let run = model.run, run.state == .failed || run.state == .idle {
      HStack(spacing: Tokens.Space.s) {
        ReadFailureNote(BacktestText.failed, detail: ApiText.prose(run.causeCodes, text: run.cause))
        Spacer(minLength: Tokens.Space.s)
        retry { model.calculate() }
      }
    } else if let run = model.run, run.state == .running {
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        words(BacktestText.counting(run.daysDone, run.daysTotal))
        ProgressView(value: Double(run.daysDone), total: Double(max(run.daysTotal, 1)))
          .progressViewStyle(.linear)
          .tint(Palette.accent)
      }
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.updatesFrequently)
    } else if model.starting {
      words(BacktestText.startingRun)
    }
  }

  private func words(_ text: LocalizedStringResource) -> some View {
    Text(text).font(Tokens.Typography.caption).foregroundStyle(Palette.textTertiary)
  }

  private func retry(_ action: @escaping @MainActor () -> Void) -> some View {
    Button(action: action) { Text(BacktestText.retry) }.buttonStyle(.action(.ghost, size: .compact))
  }
}
