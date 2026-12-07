import SwiftUI
import TickrDesign
import TickrKit

// What the Live Activity says and in which colour (mockup v361, board PLiveStates): a teal ringed
// dot while every stop is protected, a plain teal dot with no position open, amber while entries
// are paused, a red ringed dot only for the alarm (a stop not confirmed, or the bot silent), and a
// grey clock while waiting for a late update (mockup p-silentsplit); the day's result green when
// up and pink when down (`Palette.result`), grey while the bot is silent or the update is late.

extension LiveActivityState {
  /// The state mark's tone.
  var tone: Tone {
    switch self {
    case .open, .flat: .accent
    case .paused: .warning
    case .alarm: .loss
    }
  }

  /// Whether the dot wears a ring: open (protected) and the alarm.
  var ringed: Bool { self == .open || self == .alarm }
}

extension TickrActivityAttributes.ContentState {
  /// The state mark's tone: grey while waiting for a late update, else the state's.
  var tone: Tone { waiting ? .neutral : state.tone }

  /// Whether the state dot wears a ring: never while waiting.
  var ringed: Bool { !waiting && state.ringed }

  /// Whether the result and rows are greyed as last pushed: the silent bot, or a late update.
  var muted: Bool { isSilent || waiting }

  /// The state line's colour: white while open or with no position, else the state's.
  var lineColor: Color {
    if waiting { return Palette.textTertiary }
    return switch state {
    case .open, .flat: Palette.textPrimary
    case .paused, .alarm: tone.text
    }
  }

  /// The state line under the wordmark. The silent bot's and the late update's lines carry a
  /// time, so `line` draws them (`silentLine`, `waitingLine`).
  var stateLine: LocalizedStringResource {
    if waiting { return L10n.waiting }
    return switch state {
    case .open: isAnswering ? L10n.answering : L10n.protected(positions.count)
    case .paused: L10n.paused
    case .alarm: isSilent ? L10n.silent : L10n.alarm
    case .flat: L10n.flatWorking
    }
  }

  /// The state line as drawn: with its time where it has one, and while paused the reason itself
  /// (it says that entries are paused and why), so the card and the expanded island keep the
  /// height of the other states.
  var line: Text { silentLine ?? waitingLine ?? pauseLine.map { Text($0) } ?? Text(stateLine) }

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

  /// Why entries are paused, drawn as the state line; nil in any other state or without a reason.
  var pauseLine: String? { state == .paused && !waiting ? pauseReason : nil }

  /// The most position rows the card shows: one while the pause reason or the silent footnote
  /// takes a line, else two; none with no position open. The Positions button counts them all.
  var rowLimit: Int {
    guard state != .flat else { return 0 }
    return state == .paused || isSilent ? Tokens.LiveActivity.quietRows : Tokens.LiveActivity.maxRows
  }

  /// The status time that "Updated 0:12" counts from, on its own (no push per second); nil while
  /// the bot is silent or the update is late, whose line carries the time.
  var updatedTime: Date? { muted ? nil : statusTime }

  /// The silent bot's footnote under its row, the same on the island and the Lock Screen
  /// (`silentStops`): "Positions stay under broker stops", "No broker stops outside 9:30–16:00
  /// ET", or nil when neither is true. The time is in the state line only.
  func silentFootnote(at now: Date) -> LocalizedStringResource? {
    switch silentStops(at: now) {
    case .broker: L10n.silentFootnote
    case .outsideRegular: L10n.silentOutside
    case nil: nil
    }
  }

  /// Whether a row is marked red behind the "!": the alarm's position, one without a stop, or
  /// one whose stop is not confirmed while the bot is silent.
  func alarmed(_ position: ActivityPosition) -> Bool { unprotected(position) }
}

/// The state's mark, always in one box so the state text starts at the same x: a dot, ringed
/// while open or in alarm, or a clock while waiting for a late update.
struct LiveMark: View {
  /// The late update's mark.
  static let clockSymbol = "clock"

  let tone: Tone
  var ringed = false
  var waiting = false

  var body: some View {
    Group {
      if waiting {
        Image(systemName: Self.clockSymbol)
          .resizable()
          .scaledToFit()
          .foregroundStyle(Palette.textTertiary)
      } else {
        Circle()
          .fill(tone.fill)
          .frame(width: Tokens.Size.dot, height: Tokens.Size.dot)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .overlay {
            if ringed { Circle().strokeBorder(tone.fill, lineWidth: Tokens.Stroke.regular) }
          }
      }
    }
    .frame(width: Tokens.LiveActivity.markBox, height: Tokens.LiveActivity.markBox)
    .accessibilityHidden(true)
  }
}

/// The state line: its mark and its words.
struct LiveStateLine: View {
  let state: TickrActivityAttributes.ContentState

  var body: some View {
    HStack(spacing: Tokens.Space.s) {
      LiveMark(tone: state.tone, ringed: state.ringed, waiting: state.waiting)
      state.line
        .font(Tokens.LiveActivity.line)
        .foregroundStyle(state.lineColor)
        .fixedSize(horizontal: false, vertical: true)
    }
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

/// A word and the age counting from `time`, the timer held to `timerWidth` and ending at the
/// line's trailing edge: a free timer text takes every point offered, and squeezed it wraps.
struct LiveAge: View {
  let word: LocalizedStringResource
  let time: Date
  let timerWidth: CGFloat
  let gap: CGFloat

  var body: some View {
    HStack(spacing: gap) {
      Text(word)
        .fixedSize()
      // A timer text draws from its leading edge whatever its frame's alignment: the trailing
      // text alignment ends it at the frame's edge.
      Text(time, style: .timer)
        .multilineTextAlignment(.trailing)
        .frame(width: timerWidth, alignment: .trailing)
    }
    .monospacedDigit()
  }
}
