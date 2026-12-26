import TickrKit

public extension StatusV1 {
  /// The bot may open a position now: no entry block, no operator pause, and the trading gate open.
  var entriesAllowed: Bool { entryBlock == nil && !entryStop && tradingGate.open }

  /// Entries are held only by an ordinary state the bot reports without attention (its own trade
  /// open, outside the regular session, after the last entry time, no session today): a calm
  /// "not now", grey, never a warning.
  var entriesCalm: Bool {
    guard let entryBlock, !entryBlock.attention else { return false }
    return !entryStop && tradingGate.open
  }

  /// The tone of the risk stage, the same on every screen: its own colour (nil) while entries are
  /// allowed, grey for a calm "not now", amber while a close or a pause holds them up, red for any
  /// other block, a stopped bot's included.
  var riskTone: Tone? {
    if entriesAllowed { return nil }
    if entriesCalm { return .neutral }
    return entryBlockRaisesNoAlarm ? .warning : .loss
  }
}

public extension Tone {
  /// The tone of the risk stage of the live day, from the bot's last answer: `StatusV1.riskTone`
  /// while what the status says still holds, a bot that said it stopped included. Grey while nothing
  /// is known of now (no status, a silent bot, a failed read) and for a bot off or starting by its
  /// schedule (`run`), whose last status is the last session's.
  static func risk(_ response: StatusResponseV1?, readFailed: Bool, run: BotRun?) -> Tone? {
    guard let response, let status = response.status, run?.calm != true, !response.unheard(readFailed: readFailed)
    else { return .neutral }
    return status.riskTone
  }
}
