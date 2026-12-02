import SwiftUI
import TickrDesign
import TickrKit

// What the Live Activity says and in which colour (mockup v138): teal while every stop is
// protected, amber while entries are paused, red only for the alarm (a stop not confirmed, or the
// bot silent: mockup p-livesilent), grey once flat or while waiting for a late update (mockup
// p-silentsplit); the day's result green when up and pink when down (`Palette.result`), grey
// while the bot is silent or the update is late.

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
  /// The state dot's tone: grey while waiting for a late update, else the state's.
  var tone: Tone { waiting ? .neutral : state.tone }

  /// Whether the state dot wears a ring: never while waiting.
  var ringed: Bool { !waiting && state.ringed }

  /// Whether the result and rows are greyed as last pushed: the silent bot, or a late update.
  var muted: Bool { isSilent || waiting }

  /// The minimal island's dot: the day's sign while open, the state's tone otherwise.
  var minimalTone: Tone { state == .open && !waiting ? Tone.result(dayResult) : tone }

  /// The coloured line of a state that is not plain open: the first answer after a silence, why
  /// entries are paused, that a stop is not confirmed (its row says which), or that every
  /// position is closed. Each value shows once: the day's result stays in the header. The silent
  /// bot's line carries a time, so `LiveStateLine` draws it (`silentLine`).
  var stateLine: LocalizedStringResource? {
    if waiting { return L10n.waiting }
    return switch state {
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

  /// The late update's line with the time of the last pushed status: "No update since 14:02".
  var waitingLine: Text? {
    guard waiting, let time = statusTime else { return nil }
    return Text(TextSlot(String(localized: L10n.waitingSince(TextSlot.marker))),
      around: Text(time, style: .time))
  }

  /// The late update's footnote in place of the stops line: "Figures as of 14:02 · waiting for
  /// the next update".
  var waitingFootnote: Text {
    guard let time = statusTime else { return Text(L10n.waitingNext) }
    return Text(TextSlot(String(localized: L10n.waitingFootnote(TextSlot.marker))),
      around: Text(time, style: .time))
  }

  /// The silent bot's footnote in place of the stops line, the same on the island and the Lock
  /// Screen (`silentStops`): "Positions stay under broker stops", "No broker stops outside
  /// 9:30–16:00 ET", or nil when neither is true. The time is in the state line only.
  func silentFootnote(at now: Date) -> LocalizedStringResource? {
    switch silentStops(at: now) {
    case .broker: L10n.silentFootnote
    case .outsideRegular: L10n.silentOutside
    case nil: nil
    }
  }

  /// Whether a row is tinted red behind the "!": the alarm's position, one without a stop, or
  /// one whose stop is not confirmed while the bot is silent.
  func alarmed(_ position: ActivityPosition) -> Bool { unprotected(position) }

  /// The subject of the stops line, built from the rows shown (at most `limit`) whose stop is
  /// confirmed: every stop, or during the alarm every other shown position's, never a hidden one;
  /// nil without a confirmed stop to name. A price is named (`prices`, the Lock Screen) only where
  /// the row's bar hides it, since a row without a target shows "stop $X" itself.
  func stopsSubject(prices: Bool, limit: Int) -> String? {
    let confirmed = shownPositions(limit: limit).filter { !alarmed($0) }
    guard stopsConfirmed != nil, !confirmed.isEmpty else { return nil }
    let hidden = { (position: ActivityPosition) -> Decimal? in prices && position.showsBar ? position.stop : nil }
    guard state == .alarm else {
      let list = confirmed.compactMap(hidden).map(Money.usdPrice).joined(separator: LiveText.separator)
      return String(localized: list.isEmpty ? L10n.stops : L10n.stopsAt(list))
    }
    return confirmed.compactMap { position -> String? in
      guard position.stop != nil else { return nil }
      let named = hidden(position).map { L10n.symbolStopAt(position.symbol, Money.usdPrice($0)) }
      return String(localized: named ?? L10n.symbolStop(position.symbol))
    }.joined(separator: LiveText.separator)
  }

  /// The line under the rows capped at `limit`: how many more are open and their result ("+17
  /// more · −$3.20 open"), only the count while one of them has no result yet; nil when every row
  /// shows.
  func moreLine(limit: Int) -> LocalizedStringResource? {
    let hidden = hiddenPositions(limit: limit)
    guard !hidden.isEmpty else { return nil }
    return hiddenResult(limit: limit).map { L10n.moreOpen(hidden.count, Money.signedUSD($0)) }
      ?? L10n.more(hidden.count)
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
/// bot is silent or the update is late (`muted`), since it is the last one pushed.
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
/// hidden until the broker has confirmed the stops once.
struct LiveStopsLine: View {
  let state: TickrActivityAttributes.ContentState
  /// The most rows the surface shows (`Tokens.LiveActivity.maxRows` or `islandMaxRows`): the
  /// line names only those.
  let limit: Int
  /// The Lock Screen names a stop's price that its row's bar hides; the island does not.
  var prices = false

  var body: some View {
    if state.waiting {
      state.waitingFootnote
        .font(Tokens.LiveActivity.footnote)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
    } else if state.isSilent {
      // Only what is true while the bot is silent (board PSilentFoot), else nothing.
      if let footnote = state.silentFootnote(at: .now) {
        Text(footnote)
          .font(Tokens.LiveActivity.footnote)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
      }
    } else if let subject = state.stopsSubject(prices: prices, limit: limit), let confirmed = state.stopsConfirmed {
      Text(TextSlot(String(localized: L10n.confirmed(subject, TextSlot.marker))),
        around: Text(confirmed, style: .relative))
        .font(Tokens.LiveActivity.footnote)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
