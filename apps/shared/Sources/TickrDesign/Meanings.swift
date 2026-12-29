import SwiftUI
import TickrKit

// The one look of each operator-facing meaning that both apps show: a stop's protection, a
// headline's severity, a strategy verdict, and the tones TickrKit gives events and exits
// (docs/design-system.md, "One meaning, one look"). Screens read these maps; they never pick a
// colour or a symbol for these meanings themselves (check_swift_rules.py, rules `result`,
// `stopsymbol`).

// MARK: - quote stream

extension StreamHealth {
  /// Fresh profit (green), off neutral (the bot's normal state with no position open), quiet or lost
  /// warning (amber).
  public var tone: Tone {
    switch self {
    case .fresh: return .profit
    case .off: return .neutral
    case .quiet, .lost: return .warning
    }
  }
}

// MARK: - stop protection

extension BrokerCheck {
  /// The check stage's colour; nil is the stage's own, only while the broker agrees; an old
  /// match is amber, as a stop of that age. An unknown
  /// state is quiet, never a healthy colour.
  public var tone: Tone? {
    switch self {
    case .agrees: nil
    case .agreed, .calmFences: .warning
    case .fails: .loss
    case .unknown: .neutral
    }
  }
}

extension StopState {
  /// A stop the broker confirmed working: a shield with a check (the Main board's badge).
  public static let verifiedSymbol = "checkmark.shield"
  /// A stop sent and not confirmed yet: an hourglass.
  public static let pendingSymbol = "hourglass"
  /// No stop at the broker: a crossed shield.
  public static let missingSymbol = "xmark.shield"
  /// The stop's state could not be read: an exclaimed shield.
  public static let unknownSymbol = "exclamationmark.shield"
  /// The bot watches the stop itself: a half-filled shield (protected, not by the broker).
  public static let watchedSymbol = "shield.lefthalf.filled"
  /// A stop's price level next to its figure (the Main board's "Stop" metric): a bare shield.
  public static let levelSymbol = "shield"

  /// The symbol of this state.
  public var symbol: String {
    switch self {
    case .verified: return Self.verifiedSymbol
    case .pending: return Self.pendingSymbol
    case .missing: return Self.missingSymbol
    case .unknown: return Self.unknownSymbol
    case .watched: return Self.watchedSymbol
    }
  }

  /// Verified or watched by the bot profit (green), pending warning (amber: sent, not confirmed
  /// yet), missing or unknown loss (red: no protection, a danger state). Mockup v100.
  public var tone: Tone {
    switch self {
    case .verified, .watched: return .profit
    case .pending: return .warning
    case .missing, .unknown: return .loss
    }
  }

  /// The states from best to worst, for picking the worst of several.
  static let bestToWorst: [StopState] = [.verified, .watched, .pending, .unknown, .missing]

  /// How bad a state is: its place in `bestToWorst`.
  var rank: Int { Self.bestToWorst.firstIndex(of: self) ?? Self.bestToWorst.count }

  /// The worst of several stops' states; nil for none.
  public static func worst(_ states: [StopState]) -> StopState? {
    states.max { $0.rank < $1.rank }
  }

  /// The tone of a set of positions' stops: the worst one's, neutral with no position.
  public static func combinedTone(_ states: [StopState]) -> Tone {
    worst(states)?.tone ?? .neutral
  }

  /// The symbol of a set of positions' stops (a safety tile): the worst one's, so an unverified
  /// stop never shows a check; the bare stop shield with no position.
  public static func combinedSymbol(_ states: [StopState]) -> String {
    worst(states)?.symbol ?? levelSymbol
  }

  /// A day trade's stop as the flow reports it, read as a position's stop state (a stop never
  /// confirmed before the trade ended counts as missing).
  public init(_ flow: FlowStopState) {
    switch flow {
    case .verified: self = .verified
    case .pending: self = .pending
    case .neverVerified: self = .missing
    case .unknown: self = .unknown
    case .watched: self = .watched
    case .refused: self = .missing
    }
  }

  /// The tone of the live flow's broker-stop stage (Mac Overview, the Mac menu bar, iOS Home):
  /// green (the stage's own colour, mockup v152) with no open position unless a trade of the day
  /// had its stop refused (or one the bot cannot account for); else the worst of the open
  /// positions' and the day's stops. A trade closed before its stop was confirmed is no risk now:
  /// amber at most, as the funnel's stop line says it (board PFunnelStops).
  public static func stageTone(open: [StopState], day: [FlowStopState] = []) -> Tone {
    let dayStates = day.map { $0 == .neverVerified ? StopState.pending : StopState($0) }
    let dayFailed = dayStates.contains { $0 == .missing || $0 == .unknown }
    guard !open.isEmpty || dayFailed else { return .profit }
    return combinedTone(open + dayStates)
  }
}

extension StatusV1 {
  /// `StopState.stageTone` of this status's positions, said as in every other place (`stopSaid`): the
  /// working stops of a status that no longer stands (`current` false) are amber, never green.
  public func stopStageTone(day: [FlowStopState], current: Bool) -> Tone {
    StopState.stageTone(open: positions.map { stopSaid($0, current: current).state }, day: day)
  }
}

/// A position's protection as a glyph tile: the state's symbol in its tone, pulsing once each time
/// the state or the stop's price changes while the position is unprotected. Its hint and
/// VoiceOver label name the symbol and the state ("ABCD · pending"). The same in both apps;
/// `style` only sets its size (`.tile` beside a large symbol, `.compact` in rows). With `said`
/// (`StatusV1.stopSaid`) the symbol stays the stop's own while its tone and words follow it: a silent
/// bot's working stop keeps its shield, amber, with the time of its last check.
public struct StopGlyph: View {
  let state: StopState
  let symbol: String
  let price: DecimalString?
  let style: StateGlyph.Style
  let said: StatusV1.StopSaid?

  /// Between the symbol and the state in the label.
  static let separator = " · "

  public init(
    state: StopState, symbol: String, price: DecimalString? = nil, style: StateGlyph.Style = .compact,
    said: StatusV1.StopSaid?
  ) {
    self.said = said
    self.state = state
    self.symbol = symbol
    self.price = price
    self.style = style
  }

  public var body: some View {
    StateGlyph(state.symbol, tone: (said?.state ?? state).tone,
      label: Text(verbatim: said.map { symbol + Self.separator + $0.title } ?? Self.label(state, symbol: symbol)),
      live: !state.isProtected, event: [AnyHashable(state), AnyHashable(price)], style: style)
  }

  /// "ABCD · verified": the glyph's label, in the person's language.
  public static func label(_ state: StopState, symbol: String) -> String {
    symbol + separator + Board.stopStateTitle(state)
  }
}

/// A position's protection as a small dot in its stop's tone, for a position's tab: present on
/// every tab, so a tab without one never reads as protected. It pulses once when an unprotected
/// stop changes. Decorative for VoiceOver: the tab says the state (`StopGlyph.label`).
public struct StopDot: View {
  let state: StopState

  public init(_ state: StopState) {
    self.state = state
  }

  public var body: some View {
    PulseDot(state.tone.fill, size: Tokens.Size.dotSmall, pulsing: !state.isProtected, event: state)
  }
}

// MARK: - headline severity

extension Severity {
  /// The tone of a headline with this severity (mockup v108): calm in the accent (teal), attention
  /// in warning (amber), alarm in loss (red).
  public var tone: Tone {
    switch self {
    case .ok: return .accent
    case .attention: return .warning
    case .alarm: return .loss
    }
  }
}

extension Headline {
  /// The headline's tone, as the boards draw it (mockup v108): its severity's; blue while the bot
  /// is off by its schedule (mockup v190, page p-off).
  public var tone: Tone { calm ? .info : severity.tone }
}

extension EntryGate {
  /// The gate badge's tone beside the headline: open in profit (green), paused and blocked in
  /// warning (amber), waiting and closed neutral grey (an ordinary state and a setting, not a fault).
  public var tone: Tone {
    switch self {
    case .open: return .profit
    case .paused, .blocked: return .warning
    case .waiting, .closed: return .neutral
    }
  }

  /// The symbol before the badge's words: the lock of a closed gate, none otherwise.
  public var symbol: String? {
    self == .closed ? Symbols.gateClosed : nil
  }
}

// MARK: - verdicts

extension Verdict {
  /// The text colour of a verdict wherever it is written (the Chart's decisions, Watching
  /// closely), as the boards draw it: ENTER and HOLD in the accent (MacChart's explain card),
  /// WATCH in info, IGNORE in the series pink (Main, MacChart), EXIT in warning (no board draws
  /// an EXIT verdict; the Mac's existing colour), one newer than the app grey. Always a text role.
  public var color: Color {
    switch self {
    case .enter, .hold: return Palette.accentText
    case .watch: return Palette.infoText
    case .ignore: return Palette.seriesATRText
    case .exit: return Palette.warningText
    case .other: return Palette.textTertiary
    }
  }

  /// The light and dark values of `color` (`PaletteContrastTests`).
  public var textSwatch: Swatch {
    switch self {
    case .enter, .hold: return .accentText
    case .watch: return .infoText
    case .ignore: return .seriesATRText
    case .exit: return .warningText
    case .other: return .textTertiary
    }
  }
}

// MARK: - event and exit tones

extension Tone {
  /// The design tone of a TickrKit event tone (`Board.Event.Tone`, `Board.exitTone`): the one map
  /// from the bot's meanings to colours, so an exit forced at the session's end is amber on both
  /// apps and a protection failure red whatever the result.
  public init(_ tone: Board.Event.Tone) {
    switch tone {
    case .teal: self = .accent
    case .green: self = .profit
    case .blue: self = .info
    case .amber: self = .warning
    case .violet: self = .highlight
    case .red: self = .loss
    case .muted: self = .neutral
    }
  }

  /// The tone of a trade's reason tag, both apps (mockup v99, MacTrades and IOSActivity), by the
  /// reason alone, never by the result: the strategy's exit in the accent, a stop-out in the
  /// series pink, a protection failure (stop rejected, unprotected too long) in loss, every
  /// other close (end of day, a plain close, the operator, a lost stream, a reason this app does
  /// not know) neutral.
  public static func exit(_ reason: String) -> Tone {
    switch Board.exitLook(reason) {
    case .strategy: .accent
    case .stoppedOut: .series
    case .protectionFailure: .loss
    case .other: .neutral
    }
  }

  /// The tag of an open position (OPEN), in the accent like the strategy's exit.
  public static let openPosition = Tone.accent
}
