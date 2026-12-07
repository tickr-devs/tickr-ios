import SwiftUI
import TickrDesign
import TickrKit
import WidgetKit

#if DEBUG
/// Sample content-states of the four states for the previews (mockup v361): two positions, the
/// day up $15.40, the stops confirmed two seconds ago.
enum LiveSamples {
  /// ABCD: last $12.48, stop $11.90, no target yet, up $2.10.
  static let abcd = ActivityPosition(symbol: "ABCD", last: 12.48, stop: 11.9, target: nil, unrealizedCents: 210)
  /// KLMN: below a dollar, with a target (the bar), up $1.50.
  static let klmn = ActivityPosition(symbol: "KLMN", last: 0.4567, stop: 0.4012, target: 0.5, unrealizedCents: 150)
  /// KLMN without a last price: no knob, the result "—".
  static let klmnUnread = ActivityPosition(symbol: "KLMN", last: nil, stop: 0.4012, target: 0.5, unrealizedCents: nil)
  /// The day's result in cents, and the flat day's.
  static let dayCents = 1540
  static let flatCents = 1430
  /// When the broker last confirmed the stops: two seconds ago, as the previews open.
  static let confirmedAt = Int(Date.now.timeIntervalSince1970) - 2
  /// The paused state's cause (an entry block code).
  static let pauseCause = "entry_stop"

  static let open = TickrActivityAttributes.ContentState(state: .open, dayPnlCents: dayCents, positions: [abcd, klmn],
    stopsConfirmedAt: confirmedAt, reasonCode: nil, alarmSymbol: nil)
  static let paused = TickrActivityAttributes.ContentState(state: .paused, dayPnlCents: dayCents,
    positions: [abcd, klmnUnread], stopsConfirmedAt: confirmedAt, reasonCode: pauseCause, alarmSymbol: nil)
  static let alarm = TickrActivityAttributes.ContentState(state: .alarm, dayPnlCents: -dayCents, positions: [abcd, klmn],
    stopsConfirmedAt: confirmedAt, reasonCode: nil, alarmSymbol: abcd.symbol)
  static let flat = TickrActivityAttributes.ContentState(state: .flat, dayPnlCents: flatCents, positions: [],
    stopsConfirmedAt: nil, reasonCode: nil, alarmSymbol: nil)
  /// The bot's last fresh status, a few minutes before the previews open.
  static let statusAt = Int(Date.now.timeIntervalSince1970) - silentSeconds
  /// How long the silent preview's bot has written nothing, in seconds.
  static let silentSeconds = 240
  static let silent = TickrActivityAttributes.ContentState(state: .alarm, dayPnlCents: dayCents,
    positions: [abcd, klmn], stopsConfirmedAt: confirmedAt, reasonCode: TickrActivityAttributes.ContentState.botSilent,
    alarmSymbol: nil, statusAt: statusAt, silentStopsSent: .broker)
  static let answering = TickrActivityAttributes.ContentState(state: .open, dayPnlCents: dayCents,
    positions: [abcd, klmn], stopsConfirmedAt: confirmedAt,
    reasonCode: TickrActivityAttributes.ContentState.botAnswering, alarmSymbol: nil, statusAt: confirmedAt)
  /// The open day as shown once iOS marked it stale: calm, waiting for a late update. Drawn by
  /// the last preview below, since `waiting` is never encoded and the activity previews may
  /// pass their content states through `Codable`.
  static let waiting = TickrActivityAttributes.ContentState(state: .open, dayPnlCents: dayCents,
    positions: [abcd, klmn], stopsConfirmedAt: confirmedAt, reasonCode: nil, alarmSymbol: nil, statusAt: statusAt)
    .shown(stale: true)

  /// Text set flush to the expanded island's corners: the day's result at the top right, a row's
  /// symbol and result at the bottom (entries paused by a position without a verified stop, the
  /// stops not confirmed yet).
  static let smmt = ActivityPosition(symbol: "SMMT", last: 19.27, stop: 19.77, target: nil, unrealizedCents: -50)
  static let cornerCents = 4439
  static let unprotectedCause = "unprotected"
  static let corners = TickrActivityAttributes.ContentState(state: .paused, dayPnlCents: cornerCents,
    positions: [smmt], stopsConfirmedAt: nil, reasonCode: unprotectedCause, alarmSymbol: nil)
  /// The widest texts: a five-letter symbol on a second row, and a five-digit result in cents
  /// for that row and the day.
  static let wideCents = -123456
  static let wide = ActivityPosition(symbol: "ABCDE", last: 1234.5, stop: 1200.25, target: nil,
    unrealizedCents: wideCents)
  static let widest = TickrActivityAttributes.ContentState(state: .paused, dayPnlCents: wideCents,
    positions: [smmt, wide], stopsConfirmedAt: nil, reasonCode: unprotectedCause, alarmSymbol: nil)
  /// The longest pause reason (two lines in Spanish): the rows give way so it and the buttons stay
  /// whole.
  static let longestPauseCause = "stop_out_streak"
  static let longestPause = TickrActivityAttributes.ContentState(state: .paused, dayPnlCents: dayCents,
    positions: [abcd, klmn], stopsConfirmedAt: confirmedAt, reasonCode: longestPauseCause, alarmSymbol: nil,
    statusAt: confirmedAt)
  /// More positions than the rows show, the alarm's last: it stays in view (in the bot's order),
  /// and the Positions button counts them all.
  static let many = TickrActivityAttributes.ContentState(state: .alarm, dayPnlCents: dayCents,
    positions: [abcd, klmn, smmt, wide], stopsConfirmedAt: confirmedAt, reasonCode: nil, alarmSymbol: wide.symbol)
}

#Preview(as: .content, using: TickrActivityAttributes()) {
  TickrLiveActivity()
} contentStates: {
  LiveSamples.open
  LiveSamples.paused
  LiveSamples.longestPause
  LiveSamples.alarm
  LiveSamples.silent
  LiveSamples.answering
  LiveSamples.flat
  LiveSamples.many
}

#Preview(as: .dynamicIsland(.compact), using: TickrActivityAttributes()) {
  TickrLiveActivity()
} contentStates: {
  LiveSamples.open
  LiveSamples.paused
  LiveSamples.longestPause
  LiveSamples.alarm
  LiveSamples.silent
  LiveSamples.answering
  LiveSamples.flat
  LiveSamples.many
}

#Preview(as: .dynamicIsland(.minimal), using: TickrActivityAttributes()) {
  TickrLiveActivity()
} contentStates: {
  LiveSamples.open
  LiveSamples.paused
  LiveSamples.longestPause
  LiveSamples.alarm
  LiveSamples.silent
  LiveSamples.answering
  LiveSamples.flat
  LiveSamples.many
}

#Preview(as: .dynamicIsland(.expanded), using: TickrActivityAttributes()) {
  TickrLiveActivity()
} contentStates: {
  LiveSamples.corners
  LiveSamples.widest
  LiveSamples.open
  LiveSamples.paused
  LiveSamples.longestPause
  LiveSamples.alarm
  LiveSamples.silent
  LiveSamples.answering
  LiveSamples.flat
  LiveSamples.many
}

/// The waiting look on every surface, drawn from the shown content directly: the Lock Screen
/// card, the compact island's two sides and the minimal dot.
#Preview {
  let state = LiveSamples.waiting
  VStack(alignment: .leading, spacing: Tokens.Space.l) {
    LiveLockScreen(state: state)
    HStack(spacing: Tokens.Space.l) {
      LiveCompactLeading(state: state)
      LiveCompactTrailing(state: state)
      LiveMark(tone: state.minimalTone, ringed: state.ringed, waiting: state.waiting)
    }
    .padding(Tokens.Space.l)
  }
  .background(Palette.liveCard)
  .environment(\.colorScheme, .dark)
}
#endif
