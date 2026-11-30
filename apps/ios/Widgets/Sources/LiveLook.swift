import SwiftUI
import TickrDesign
import TickrKit

// What the Live Activity says and in which colour (mockup v138): teal while every stop is
// protected, amber while entries are paused, red only for the alarm (a stop not confirmed, or the
// bot silent: mockup p-livesilent), grey once flat; the day's result green when up and pink when
// down (`Palette.result`), grey while the bot is silent.

extension LiveActivityState {
  /// The state dot's tone.
  var tone: Tone {
    switch self {
    case .open: .accent
    case .paused: .warning
    case .alarm: .loss
    case .flat: .neutral
    }
  }

  /// Whether the dot wears a ring: open (protected) and the alarm.
  var ringed: Bool { self == .open || self == .alarm }
}

extension TickrActivityAttributes.ContentState {
  /// The minimal island's dot: the day's sign while open, the state's tone otherwise.
  var minimalTone: Tone { state == .open ? Tone.result(dayResult) : state.tone }

  /// The coloured line of a state that is not plain open: the first answer after a silence, why
  /// entries are paused, that a stop is not confirmed (its row's "!" says which), or the day's
  /// last word once flat (the result stays on the right only). The silent bot's line carries a
  /// time, so `LiveStateLine` draws it (`silentLine`).
  var stateLine: LocalizedStringResource? {
    switch state {
    case .open: isAnswering ? L10n.answering : nil
    case .paused: pauseReason.map(L10n.pausedBecause) ?? L10n.paused
    case .alarm: isSilent ? L10n.silent : L10n.alarm
    case .flat: L10n.flatClosed
    }
  }

  /// The silent bot's line with the time of its last fresh status: "Bot silent since 10:42".
  var silentLine: Text? {
    guard isSilent, let time = statusTime else { return nil }
    return Text(TextSlot(String(localized: L10n.silentSince(TextSlot.marker))),
      around: Text(time, style: .time))
  }

  /// The rows the card has room for, and the ones past the cap (board PLiveText, case 7).
  var shownRows: [ActivityPosition] { shownPositions(limit: Tokens.LiveActivity.maxRows) }

  /// The line under the rows for the ones past the cap: "+17 more · −$3.20 open", or "+17 more"
  /// while one of them has no result; nil when every row is shown.
  var moreLine: LocalizedStringResource? {
    let hidden = hiddenPositions(limit: Tokens.LiveActivity.maxRows).count
    guard hidden > 0 else { return nil }
    return hiddenResult(limit: Tokens.LiveActivity.maxRows).map { L10n.more(hidden, Money.signedUSD($0)) }
      ?? L10n.moreCount(hidden)
  }

  /// The subject of the stops line: "Stops", or during the alarm each other position's ("KLMN
  /// stop"); nil without a confirmed stop to name. `prices` (the Lock Screen) names a stop's price
  /// only where its row draws the bar in place of it, so no price shows twice (board PLiveText,
  /// case 2).
  func stopsSubject(prices: Bool) -> String? {
    let confirmed = positions.filter { !unprotected($0) }
    guard stopsConfirmed != nil, !confirmed.isEmpty else { return nil }
    let shown = Set(shownRows.map(\.symbol))
    let priced = confirmed.filter { prices && $0.showsBar && shown.contains($0.symbol) }
    guard state == .alarm else {
      guard !priced.isEmpty else { return String(localized: L10n.stops) }
      let list = priced.compactMap(\.stop).map(Money.usdPrice).joined(separator: LiveText.separator)
      return String(localized: L10n.stopsAt(list))
    }
    return confirmed.map { position in
      guard let stop = position.stop, priced.contains(position) else {
        return String(localized: L10n.symbolStop(position.symbol))
      }
      return String(localized: L10n.symbolStopAt(position.symbol, Money.usdPrice(stop)))
    }.joined(separator: LiveText.separator)
  }
}

/// Pieces of the activity's texts that are not words.
enum LiveText {
  /// Between the prices or positions of the stops line: "Stops $11.90 · $8.78".
  static let separator = " · "
}

/// The state's dot: filled in its tone, ringed while open or in alarm.
struct LiveDot: View {
  let tone: Tone
  var ringed = false

  var body: some View {
    Circle()
      .fill(tone.fill)
      .frame(width: Tokens.Size.dot, height: Tokens.Size.dot)
      .frame(width: ringed ? Tokens.LiveActivity.dotRing : Tokens.Size.dot,
        height: ringed ? Tokens.LiveActivity.dotRing : Tokens.Size.dot)
      .overlay {
        if ringed { Circle().strokeBorder(tone.fill, lineWidth: Tokens.Stroke.regular) }
      }
      .accessibilityHidden(true)
  }
}

/// The day's result in dollars: green up, pink down, tabular so it never shifts; grey while the
/// bot is silent (`muted`), since it is the last one pushed.
struct LiveDayResult: View {
  let result: Decimal
  let font: Font
  var muted = false

  var body: some View {
    Text(Money.signedUSD(result))
      .font(font)
      .monospacedDigit()
      .foregroundStyle(muted ? Palette.textTertiary : Palette.result(result))
      .fixedSize()
  }
}

/// "Stops confirmed at broker 2 s ago": the time keeps counting on its own (no push per second);
/// hidden until the broker has confirmed the stops once. While the bot is silent: "Positions stay
/// under broker stops", without a time (the state line has it).
struct LiveStopsLine: View {
  let state: TickrActivityAttributes.ContentState
  /// The Lock Screen names each stop's price; the island does not.
  var prices = false

  var body: some View {
    if state.isSilent {
      Text(L10n.silentStops)
        .font(Tokens.LiveActivity.footnote)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
    } else if let subject = state.stopsSubject(prices: prices), let confirmed = state.stopsConfirmed {
      Text(TextSlot(String(localized: L10n.confirmed(subject, TextSlot.marker))),
        around: Text(confirmed, style: .relative))
        .font(Tokens.LiveActivity.footnote)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
