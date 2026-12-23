import SwiftUI
import TickrKit

/// The chart's header while a day is replayed, in the place of "Live": the day, which opens the
/// choice of another one.
public struct ReplayDayButton: View {
  let day: WireDate
  /// The days that can be replayed, newest first (`ReplaySession.days`).
  let days: [DaySummary]
  let choose: @MainActor (WireDate) -> Void
  @State private var choosing = false

  public init(day: WireDate, days: [DaySummary], choose: @escaping @MainActor (WireDate) -> Void) {
    self.day = day
    self.days = days
    self.choose = choose
  }

  public var body: some View {
    Button { choosing = true } label: {
      HStack(spacing: Tokens.Space.xs) {
        Image(systemName: ReplaySymbols.open)
        Text(ReplayWords.titled(DayText.day(day.noonInNewYork)))
        Image(systemName: FullChartSymbols.choose)
          .imageScale(.small)
      }
      .font(Tokens.Typography.annotationBold)
      .foregroundStyle(Palette.warningText)
      .fixedSize()
    }
    .buttonStyle(.glyph)
    .accessibilityHint(Text(ReplayWords.chooseDay))
    .accessibilityIdentifier(ReplayID.day)
    .choiceSheet(isPresented: $choosing, title: ReplayWords.chooseDay, groups: [ChoiceGroup(nil, options: options)],
      selected: day, choose: choose)
  }

  private var options: [ChoiceOption<WireDate>] {
    days.map { summary in
      ChoiceOption(id: summary.day, name: DayText.day(summary.day.noonInNewYork),
        detail: String(localized: DayPickWords.trades(summary.trades)))
    }
  }
}

/// The controls' row while the day is being read or could not be: only the way out.
public struct ReplayWaitingBar: View {
  let done: @MainActor () -> Void

  public init(done: @escaping @MainActor () -> Void) { self.done = done }

  public var body: some View {
    HStack {
      Spacer(minLength: .zero)
      ReplayDoneButton(action: done)
    }
  }
}

/// Ends the replay.
struct ReplayDoneButton: View {
  let action: @MainActor () -> Void

  var body: some View {
    Button(action: action) { Text(ReplayWords.done) }
      .buttonStyle(.action(.primary, size: .compact))
      .accessibilityIdentifier(ReplayID.done)
  }
}
