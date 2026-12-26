import Foundation

/// Every text of TickrKit that a person reads, in English, with its Spanish translation in
/// Resources/Localizable.xcstrings (docs/design-system.md, rule 2). Read with `String(localized:)`.
enum L10n {
  /// The package's resource bundle, which holds the String Catalog, in the language given at
  /// launch if any (`StringsBundle`); read once, at the first text.
  static let bundle = StringsBundle.description(of: .module)

  // MARK: Event texts (Board.events)

  /// An entry or an open position: "ABCD 54 @ 28.30", in the cards' own wording.
  static func eventQuantityAt(_ symbol: String, _ quantity: String, _ price: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.event.quantityAt", defaultValue: "\(symbol) \(quantity) @ \(price)", bundle: bundle)
  }
  /// An exit with its result: "ABCD @ 29.10 +43.20".
  static func eventExitAt(_ symbol: String, _ price: String, _ result: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.event.exitAt", defaultValue: "\(symbol) @ \(price) \(result)", bundle: bundle)
  }

  // MARK: Event tags (Board.events)

  /// Event tag: a trade was entered.
  static var tagEnter: LocalizedStringResource {
    LocalizedStringResource("kit.event.enter", defaultValue: "ENTER", bundle: bundle)
  }
  /// Event tag: a position is open.
  static var tagOpen: LocalizedStringResource {
    LocalizedStringResource("kit.event.open", defaultValue: "OPEN", bundle: bundle)
  }
  /// Event tag: the bot raised a fence (a block on new entries).
  static var tagFence: LocalizedStringResource {
    LocalizedStringResource("kit.event.fence", defaultValue: "ENTRIES BLOCKED", bundle: bundle)
  }
  /// Event tag: the operator paused new entries, which is no block of the bot's.
  static var tagPaused: LocalizedStringResource {
    LocalizedStringResource("kit.event.paused", defaultValue: "PAUSED", bundle: bundle)
  }
  /// Event tag: the operator's pause ended.
  static var tagResumed: LocalizedStringResource {
    LocalizedStringResource("kit.event.resumed", defaultValue: "RESUMED", bundle: bundle)
  }
  /// Event tag: an operator command was carried out.
  static var tagDone: LocalizedStringResource {
    LocalizedStringResource("kit.event.done", defaultValue: "DONE", bundle: bundle)
  }
  /// Event tag: the bot refused an operator command.
  static var tagRefused: LocalizedStringResource {
    LocalizedStringResource("kit.event.refused", defaultValue: "REFUSED", bundle: bundle)
  }
  /// Stop event text when the stop has no price yet.
  static var noPrice: LocalizedStringResource {
    LocalizedStringResource("kit.event.noPrice", defaultValue: "no price", bundle: bundle)
  }

  // MARK: Stop tags (Board.stopTag)

  /// Tag: the broker-side stop is verified.
  static var stopVerified: LocalizedStringResource {
    LocalizedStringResource("kit.stop.verified", defaultValue: "STOP \u{2713}", bundle: bundle)
  }
  /// Tag: the stop order is sent, not yet confirmed.
  static var stopPending: LocalizedStringResource {
    LocalizedStringResource("kit.stop.pending", defaultValue: "STOP PENDING", bundle: bundle)
  }
  /// Tag: the position has no broker-side stop.
  static var stopMissing: LocalizedStringResource {
    LocalizedStringResource("kit.stop.missing", defaultValue: "NO STOP", bundle: bundle)
  }
  /// Tag: the stop state could not be read.
  static var stopUnknown: LocalizedStringResource {
    LocalizedStringResource("kit.stop.unknown", defaultValue: "STOP UNKNOWN", bundle: bundle)
  }
  /// Tag: the bot watches the stop itself (the broker takes no stop that acts then).
  static var stopWatched: LocalizedStringResource {
    LocalizedStringResource("kit.stop.watched", defaultValue: "BOT STOP", bundle: bundle)
  }

  // MARK: Stop states in a sentence (Board.stopStateTitle)

  static var stateVerified: LocalizedStringResource {
    LocalizedStringResource("kit.state.verified", defaultValue: "verified", bundle: bundle)
  }
  static var statePending: LocalizedStringResource {
    LocalizedStringResource("kit.state.pending", defaultValue: "pending", bundle: bundle)
  }
  static var stateMissing: LocalizedStringResource {
    LocalizedStringResource("kit.state.missing", defaultValue: "missing", bundle: bundle)
  }
  static var stateUnknown: LocalizedStringResource {
    LocalizedStringResource("kit.state.unknown", defaultValue: "unknown", bundle: bundle)
  }
  static var stateWatched: LocalizedStringResource {
    LocalizedStringResource("kit.state.watched", defaultValue: "watched by the bot", bundle: bundle)
  }
  /// In place of the stop's state while the bot sells the position (`StatusV1.coverTitle`).
  static var stateClosing: LocalizedStringResource {
    LocalizedStringResource("kit.state.closing", defaultValue: "closing", bundle: bundle)
  }

  // MARK: Operator commands

  /// Operator command: stop opening new positions.
  static var commandPauseEntries: LocalizedStringResource {
    LocalizedStringResource("kit.command.pauseEntries", defaultValue: "Pause entries", bundle: bundle)
  }
  /// Operator command: allow new positions again.
  static var commandResumeEntries: LocalizedStringResource {
    LocalizedStringResource("kit.command.resumeEntries", defaultValue: "Resume entries", bundle: bundle)
  }
  /// Operator command: cancel every open order the bot placed.
  static var commandCancelOwnOrders: LocalizedStringResource {
    LocalizedStringResource("kit.command.cancelOwnOrders", defaultValue: "Cancel own orders", bundle: bundle)
  }
  /// Operator command: close every position the bot holds.
  static var commandFlatten: LocalizedStringResource {
    LocalizedStringResource("kit.command.flatten", defaultValue: "Close all", bundle: bundle)
  }
  /// Operator command: stop the bot gracefully; it stays stopped until started again.
  static var commandStopBot: LocalizedStringResource {
    LocalizedStringResource("kit.command.stopBot", defaultValue: "Stop bot", bundle: bundle)
  }
  /// Operator command: cancel own orders and flatten everything at once; entries go on.
  static var commandEmergency: LocalizedStringResource {
    LocalizedStringResource("kit.command.emergency", defaultValue: "Emergency stop", bundle: bundle)
  }
  /// Operator command: turn live (real-money) trading on, confirmed by Face ID or Touch ID.
  static var commandLiveOn: LocalizedStringResource {
    LocalizedStringResource("kit.command.liveOn", defaultValue: "Turn on live trading", bundle: bundle)
  }
  /// Operator command: turn live (real-money) trading off.
  static var commandLiveOff: LocalizedStringResource {
    LocalizedStringResource("kit.command.liveOff", defaultValue: "Turn off live trading", bundle: bundle)
  }
  /// Operator command: a position was sold by hand in the broker's app; the bot closes its trade.
  static var commandSoldByHand: LocalizedStringResource {
    LocalizedStringResource("kit.command.soldByHand", defaultValue: "Sold by hand", bundle: bundle)
  }
  /// Operator command: trade on another broker account (the bot restarts on it).
  static var commandChooseAccount: LocalizedStringResource {
    LocalizedStringResource("kit.command.chooseAccount", defaultValue: "Change broker account", bundle: bundle)
  }
  /// A command of a kind this app does not know (from a newer bot).
  static var commandOther: LocalizedStringResource {
    LocalizedStringResource("kit.command.other", defaultValue: "Other command", bundle: bundle)
  }

  // MARK: Headline

  /// Headline before the first answer of the bot's API.
  static var headlineConnecting: LocalizedStringResource {
    LocalizedStringResource("kit.headline.connecting", defaultValue: "Connecting…", bundle: bundle)
  }
  /// Headline: the bot holds one open position with a verified broker stop, and nothing needs the
  /// operator (mockup v111: "Holding 2 positions · stops verified"). Its own key: the catalog's
  /// plural forms are not applied everywhere (swift test).
  static var headlineHoldingOne: LocalizedStringResource {
    LocalizedStringResource("kit.headline.holdingOne", defaultValue: "Holding 1 position", bundle: bundle)
  }
  /// Headline: the bot holds several open positions, every one with a verified broker stop;
  /// argument: how many (Spanish writes "Posiciones: N", which needs no plural forms).
  static func headlineHolding(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.holding", defaultValue: "Holding \(count) positions", bundle: bundle)
  }
  /// Headline: entries are allowed.
  static var headlineAllowed: LocalizedStringResource {
    LocalizedStringResource("kit.headline.allowed", defaultValue: "Entries allowed.", bundle: bundle)
  }
  /// Headline: the status is old; argument: its age (`Elapsed`, "2 d").
  static func headlineStale(_ age: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.stale",
      defaultValue: "Bot status is \(age) old: the bot may be down. Do not trust the rest of this page.",
      bundle: bundle)
  }
  /// A silent bot under the banner that already explains it; argument: the last status's age.
  static func headlineLastStatus(_ age: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.lastStatus", defaultValue: "Last status \(age) ago", bundle: bundle)
  }
  /// Headline: the bot has no status; argument: the API's cause.
  static func headlineUnavailable(_ cause: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.unavailable",
      defaultValue: "Bot status unavailable: \(cause). Entries are not possible.", bundle: bundle)
  }
  /// Headline start; arguments: symbol, stop state. The bot's summary follows the space.
  /// The headline while the bot sells a position on a close (its stop is off on purpose).
  static func headlineClosing(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.closing", defaultValue: "Closing \(symbol)", bundle: bundle)
  }
  /// The headline while a close waits for the broker to confirm that its stop is off.
  static func headlineCloseWaits(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.closeWaits", defaultValue: "\(symbol): the close is waiting", bundle: bundle)
  }
  /// Under it; `partSold`: the close sold a part before it had to wait.
  static func headlineCloseWaitsLine(partSold: Bool) -> LocalizedStringResource {
    partSold ? headlineRestWaits : headlineNothingSold
  }
  private static var headlineNothingSold: LocalizedStringResource {
    LocalizedStringResource("kit.headline.closeWaitsLine",
      defaultValue: "Nothing is sold yet. Look in the Webull app.", bundle: bundle)
  }
  private static var headlineRestWaits: LocalizedStringResource {
    LocalizedStringResource("kit.headline.closeWaitsPartLine",
      defaultValue: "Nothing more is sold. Look in the Webull app.", bundle: bundle)
  }
  static func headlineNoVerifiedStop(_ symbol: String, _ state: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.noVerifiedStop",
      defaultValue: "Position \(symbol) has no verified stop (\(state)). ", bundle: bundle)
  }

  // MARK: API errors

  /// Arguments: HTTP status, error code, cause from the bot.
  static func apiRefused(_ status: Int, _ error: String, _ cause: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.api.refused", defaultValue: "API refused (\(status) \(error)): \(cause)",
      bundle: bundle)
  }
  /// A read the bot has no route for: a bot older than the app.
  static var apiNotServed: LocalizedStringResource {
    LocalizedStringResource("kit.api.notServed",
      defaultValue: "this bot version does not provide it yet; update the bot", bundle: bundle)
  }
  /// A read the demo day's recording does not hold.
  static var apiNotRecordedDemo: LocalizedStringResource {
    LocalizedStringResource("kit.api.notRecordedDemo",
      defaultValue: "the demo day's recording does not hold it yet", bundle: bundle)
  }
  /// Argument: what does not match.
  static func apiContract(_ detail: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.api.contract", defaultValue: "API answer does not match contract v1: \(detail)",
      bundle: bundle)
  }
  /// The bot's API gave no answer, wherever it runs; argument: the system's network error.
  static func apiUnreachable(_ detail: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.api.unreachable", defaultValue: "The bot's API did not answer: \(detail)",
      bundle: bundle)
  }
  /// A request that never left this device: it has no network; argument: the system's words.
  static func apiOffline(_ detail: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.api.offline", defaultValue: "No network on this device: \(detail)", bundle: bundle)
  }
  /// An error that brings no description of its own.
  static var unexpectedError: LocalizedStringResource {
    LocalizedStringResource("kit.error.unexpected", defaultValue: "unexpected error in the app", bundle: bundle)
  }
  /// Contract error detail.
  static var apiNotHTTP: LocalizedStringResource {
    LocalizedStringResource("kit.api.notHTTP", defaultValue: "not an HTTP response", bundle: bundle)
  }
  /// Contract error detail; argument: HTTP status.
  static func apiNoErrorBody(_ status: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.api.noErrorBody", defaultValue: "HTTP \(status) without an error-v1 body",
      bundle: bundle)
  }

  // MARK: Wire format errors

  /// Contract error detail.
  static var expectedDecimal: LocalizedStringResource {
    LocalizedStringResource("kit.wire.expectedDecimal", defaultValue: "expected a decimal string",
      bundle: bundle)
  }
  /// Contract error detail; argument: the value received.
  static func badDecimal(_ text: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.wire.badDecimal", defaultValue: "expected a decimal string, got \"\(text)\"",
      bundle: bundle)
  }
  /// Contract error detail.
  static var expectedTime: LocalizedStringResource {
    LocalizedStringResource("kit.wire.expectedTime", defaultValue: "expected a time string",
      bundle: bundle)
  }
  /// Contract error detail; argument: the value received.
  static func badTime(_ text: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.wire.badTime",
      defaultValue: "expected a UTC time like 2026-01-02T15:04:05.000Z, got \"\(text)\"",
      bundle: bundle)
  }
  /// Contract error detail.
  static var expectedDate: LocalizedStringResource {
    LocalizedStringResource("kit.wire.expectedDate", defaultValue: "expected a date string",
      bundle: bundle)
  }
  /// Contract error detail; argument: the value received.
  static func badDate(_ text: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.wire.badDate", defaultValue: "expected a date like 2026-01-02, got \"\(text)\"",
      bundle: bundle)
  }
  /// Contract error detail.
  static var nullableKeyMissing: LocalizedStringResource {
    LocalizedStringResource("kit.wire.nullableKeyMissing", defaultValue: "nullable key must be present",
      bundle: bundle)
  }
  /// Contract error detail; argument: the field's path ("positions.0.stop").
  static func fieldMissing(_ field: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.wire.fieldMissing", defaultValue: "field \(field) is missing", bundle: bundle)
  }
  /// Contract error detail; argument: the field's path.
  static func fieldNull(_ field: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.wire.fieldNull", defaultValue: "field \(field) is null", bundle: bundle)
  }
  /// Contract error detail; argument: the field's path.
  static func fieldWrongType(_ field: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.wire.fieldWrongType", defaultValue: "field \(field) has the wrong type",
      bundle: bundle)
  }
  /// Contract error detail; argument: the field's path. A value this app cannot read (an unknown case, a number out of range).
  static func fieldUnknownValue(_ field: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.wire.fieldUnknownValue",
      defaultValue: "field \(field) has a value this app cannot read", bundle: bundle)
  }
  /// Contract error detail; arguments: the field's path, what is wrong with its value.
  static func fieldInvalid(_ field: String, _ cause: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.wire.fieldInvalid", defaultValue: "field \(field): \(cause)", bundle: bundle)
  }
  /// Contract error detail: the answer could not be read as JSON at all.
  static var notJSON: LocalizedStringResource {
    LocalizedStringResource("kit.wire.notJSON", defaultValue: "the answer is not valid JSON", bundle: bundle)
  }
  /// Contract error detail: the answer is JSON, but not an object of the kind asked for
  /// (for example a list where one record was expected).
  static var wrongShape: LocalizedStringResource {
    LocalizedStringResource("kit.wire.wrongShape", defaultValue: "the answer has the wrong shape", bundle: bundle)
  }
  /// Contract error detail; arguments: version key, version received, version this app reads.
  static func unsupportedVersion(_ key: String, _ value: Int, _ expected: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.wire.unsupportedVersion",
      defaultValue: "unsupported \(key) \(value), this app reads \(expected)", bundle: bundle)
  }

  // MARK: Environments (ApiText.environment)

  /// Where the bot trades: the broker's test environment (Webull "Sandbox"), shown as paper trading.
  static var environmentSandbox: LocalizedStringResource {
    LocalizedStringResource("kit.environment.sandbox", defaultValue: "Paper trading", bundle: bundle)
  }
  /// Where the bot runs: `tickr demo`, a made-up day with no broker.
  static var environmentDemo: LocalizedStringResource {
    LocalizedStringResource("kit.environment.demo", defaultValue: "Demo", bundle: bundle)
  }
  /// Where the bot trades: the real account (Webull "Production"), shown as live trading.
  static var environmentProduction: LocalizedStringResource {
    LocalizedStringResource("kit.environment.production", defaultValue: "Live trading", bundle: bundle)
  }
  /// The environment badge as VoiceOver reads it, on every screen of both apps: "Environment: Paper trading".
  static func environmentLabel(_ name: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.environment.label", defaultValue: "Environment: \(name)", bundle: bundle)
  }
  /// Where the bot trades, when the bot sends no environment name.
  static var environmentUnknown: LocalizedStringResource {
    LocalizedStringResource("kit.environment.unknown", defaultValue: "Unknown environment", bundle: bundle)
  }

  // MARK: Fences (ApiText.fenceTitle)

  /// A fence of a kind this app does not know; the bot's detail follows it.
  static var fenceOther: LocalizedStringResource {
    LocalizedStringResource("kit.fenceKind.other", defaultValue: "Other block", bundle: bundle)
  }

  // MARK: Codes this app does not know (ApiText)

  /// A broker order's side this app does not know.
  static var orderSideOther: LocalizedStringResource {
    LocalizedStringResource("kit.orderOther.side", defaultValue: "Unknown side", bundle: bundle)
  }
  /// A broker order's type this app does not know.
  static var orderTypeOther: LocalizedStringResource {
    LocalizedStringResource("kit.orderOther.type", defaultValue: "Unknown type", bundle: bundle)
  }
  /// A broker order's status this app does not know.
  static var orderStatusOther: LocalizedStringResource {
    LocalizedStringResource("kit.orderOther.status", defaultValue: "Unknown status", bundle: bundle)
  }
  /// A strategy check whose rule this app does not know (a newer strategy).
  static var ruleOther: LocalizedStringResource {
    LocalizedStringResource("kit.ruleOther", defaultValue: "Other check", bundle: bundle)
  }
}
