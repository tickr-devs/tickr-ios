import Foundation
import Testing
@testable import TickrKit

/// The Live Activity's content-state as the bot pushes it (docs/api.md, "Live Activity").
@Suite struct LiveActivityTests {
  typealias State = TickrActivityAttributes.ContentState

  static let open = """
    {"state": "open", "day_pnl_cents": 1540, "positions": [
      {"symbol": "ABCD", "last": "12.48", "stop": "11.90", "target": null, "unrealized_cents": 210},
      {"symbol": "KLMN", "last": "0.4567", "stop": "0.4012", "target": "0.5000", "unrealized_cents": -150}],
     "stops_confirmed_at": 1763305200, "reason_code": null, "alarm_symbol": null}
    """
  static let alarm = """
    {"state": "alarm", "day_pnl_cents": -1430, "positions": [
      {"symbol": "ABCD", "last": null, "stop": null, "target": null, "unrealized_cents": null}],
     "stops_confirmed_at": null, "reason_code": "unprotected_timeout", "alarm_symbol": "ABCD"}
    """

  func decode(_ text: String) throws -> State {
    try JSONDecoder().decode(State.self, from: Data(text.utf8))
  }

  @Test func decodesPricesAsDecimalsAndCentsAsDollars() throws {
    let state = try decode(Self.open)
    #expect(state.state == .open)
    #expect(state.dayResult == Decimal(string: "15.4"))
    #expect(state.stopsConfirmed == Date(timeIntervalSince1970: 1_763_305_200))
    #expect(state.reasonCode == nil && state.alarmSymbol == nil)
    let abcd = state.positions[0]
    #expect(abcd.last == Decimal(string: "12.48") && abcd.stop == Decimal(string: "11.90"))
    #expect(abcd.target == nil && abcd.progress == nil)
    #expect(abcd.unrealized == Decimal(string: "2.1"))
    let klmn = state.positions[1]
    #expect(klmn.unrealized == Decimal(string: "-1.5"))
    let progress = try #require(klmn.progress)
    #expect(abs(progress - 0.0555 / 0.0988) < 0.0001)
  }

  @Test func decodesNulls() throws {
    let state = try decode(Self.alarm)
    #expect(state.state == .alarm && state.alarmSymbol == "ABCD" && state.reasonCode == "unprotected_timeout")
    #expect(state.stopsConfirmed == nil)
    let position = state.positions[0]
    #expect(position.last == nil && position.stop == nil && position.unrealized == nil && position.progress == nil)
  }

  @Test func encodesWhatItDecodes() throws {
    for text in [Self.open, Self.alarm] {
      let state = try decode(text)
      let again = try JSONDecoder().decode(State.self, from: JSONEncoder().encode(state))
      #expect(again == state)
    }
  }

  @Test(arguments: ["\"closing\"", "\"OPEN\"", "null"])
  func refusesAStateItDoesNotKnow(_ state: String) {
    let text = Self.open.replacingOccurrences(of: "\"open\"", with: state)
    #expect(throws: DecodingError.self) { try decode(text) }
  }

  @Test(arguments: ["stops_confirmed_at", "alarm_symbol", "unrealized_cents"])
  func refusesAMissingKey(_ key: String) {
    let text = Self.open.replacingOccurrences(of: "\"\(key)\"", with: "\"x_\(key)\"")
    #expect(throws: DecodingError.self) { try decode(text) }
  }

  @Test func refusesAPriceThatIsNotADecimal() {
    let text = Self.open.replacingOccurrences(of: "\"12.48\"", with: "\"12,48\"")
    #expect(throws: DecodingError.self) { try decode(text) }
  }

  @Test func pauseReasonReadsTheBlockCauseOrOtherReason() throws {
    let paused = { (code: String) in
      try self.decode(Self.open.replacingOccurrences(of: "\"reason_code\": null", with: "\"reason_code\": \"\(code)\""))
    }
    #expect(try paused("entry_stop").pauseReason == String(localized: BlockCode.entryStop.title))
    #expect(try paused("stop_held").pauseReason == String(localized: FenceKind.stopHeld.title))
    #expect(try paused("a_newer_cause").pauseReason == String(localized: L10n.reasonOther))
    #expect(try decode(Self.open).pauseReason == nil)
  }

  static let silent = """
    {"state": "alarm", "day_pnl_cents": 1540, "positions": [
      {"symbol": "ABCD", "last": "12.48", "stop": "11.90", "target": null, "unrealized_cents": 210}],
     "stops_confirmed_at": 1763305200, "reason_code": "bot_silent", "alarm_symbol": null,
     "status_at": 1763305260}
    """

  @Test func decodesTheSilentBotAndTheTimeOfItsLastStatus() throws {
    let state = try decode(Self.silent)
    #expect(state.isSilent && !state.isAnswering)
    #expect(state.statusTime == Date(timeIntervalSince1970: 1_763_305_260))
    let again = try JSONDecoder().decode(State.self, from: JSONEncoder().encode(state))
    #expect(again == state)
  }

  /// `silent` as the bot's GET /live-activity writes it: every key the schema requires.
  static let silentDocument = Self.silent.replacingOccurrences(
    of: "\"unrealized_cents\": 210}", with: "\"unrealized_cents\": 210, \"stop_verified\": true}")

  @Test func theBotsLiveCardStartsOnlyWhileOneIsLive() throws {
    let live = try JSONDecoder().decode(LiveActivityV1.self, from: Data("""
      {"active": true, "content": \(Self.silentDocument), "api_version": 1}
      """.utf8))
    #expect(live.shown == (try decode(Self.silentDocument)))
    let none = try JSONDecoder().decode(LiveActivityV1.self, from: Data("""
      {"active": false, "content": null, "api_version": 1}
      """.utf8))
    #expect(none.shown == nil)
    let again = try JSONDecoder().decode(LiveActivityV1.self, from: JSONEncoder().encode(live))
    #expect(again == live)
    // Another API version is refused, never used to start a card.
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(LiveActivityV1.self, from: Data("""
        {"active": true, "content": \(Self.silentDocument), "api_version": 2}
        """.utf8))
    }
  }

  @Test func theBotsLiveCardIsRefusedWithoutAKeyTheSchemaRequires() throws {
    // A pushed content state from an older bot may lack these; the document that starts a card may not.
    // An unknown key in its place: the key itself is missing.
    let noStatusAt = Self.silentDocument.replacingOccurrences(of: "\"status_at\"", with: "\"status_at_old\"")
    let noStopVerified = Self.silent
    #expect(Self.silentDocument != Self.silent && noStatusAt != Self.silentDocument)
    for content in [noStatusAt, noStopVerified] {
      #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(LiveActivityV1.self, from: Data("""
          {"active": true, "content": \(content), "api_version": 1}
          """.utf8))
      }
    }
  }

  @Test func readsAnOlderBotWithoutStatusAt() throws {
    let state = try decode(Self.open)
    #expect(state.statusAt == nil && state.statusTime == nil && !state.isSilent)
  }

  @Test func theAnsweringLineIsOnlyOpenWithItsCode() throws {
    let answering = try decode(Self.open.replacingOccurrences(
      of: "\"reason_code\": null", with: "\"reason_code\": \"\(State.botAnswering)\""))
    #expect(answering.isAnswering && !answering.isSilent)
    // The fence alarm with a reason of its own is not the silent bot.
    #expect(try !decode(Self.alarm).isSilent)
  }

  @Test func aStaleActivityWaitsCalmlyWithItsRowsAndIsNeverTheSilentBot() throws {
    let open = try decode(Self.open.replacingOccurrences(of: "\"alarm_symbol\": null}",
      with: "\"alarm_symbol\": null, \"status_at\": 1763305260}"))
    #expect(open.statusAt != nil)
    #expect(!open.waiting && open.shown(stale: false) == open)
    let stale = open.shown(stale: true)
    #expect(stale.waiting && !stale.isSilent && stale.state == .open)
    #expect(stale.positions == open.positions && stale.dayPnlCents == open.dayPnlCents)
    #expect(stale.statusTime == Date(timeIntervalSince1970: 1_763_305_260))
    #expect(stale.stopsConfirmedAt == open.stopsConfirmedAt)
    #expect(stale.reasonCode == nil && stale.alarmSymbol == nil)
    #expect(stale.shown(stale: true) == stale)
    // A paused day keeps its cause and its status time while it waits.
    let paused = try decode(Self.open.replacingOccurrences(of: "\"open\"", with: "\"paused\"")
      .replacingOccurrences(of: "\"reason_code\": null, \"alarm_symbol\": null}",
        with: "\"reason_code\": \"entry_stop\", \"alarm_symbol\": null, \"status_at\": 1763305260}"))
    #expect(paused.reasonCode == "entry_stop" && paused.statusAt != nil)
    let waitingPause = paused.shown(stale: true)
    #expect(waitingPause.waiting && waitingPause.state == .paused)
    #expect(waitingPause.reasonCode == "entry_stop" && waitingPause.statusTime == paused.statusTime)
    #expect(waitingPause.alarmSymbol == paused.alarmSymbol && waitingPause.positions == paused.positions)
    // The bot's own alarms keep their look; only its bot_silent push is the silent bot.
    let silent = try decode(Self.silent)
    #expect(silent.shown(stale: true) == silent)
    let alarm = try decode(Self.alarm)
    #expect(alarm.shown(stale: true) == alarm)
    let flat = try decode(Self.open.replacingOccurrences(of: "\"open\"", with: "\"flat\""))
    // A flat day says "bot working" on a fresh push only: stale, it waits as well.
    let waitingFlat = flat.shown(stale: true)
    #expect(waitingFlat.waiting && waitingFlat.state == .flat && waitingFlat.positions == flat.positions)
    // Waiting is shown only: it is never encoded, and a decoded push never waits.
    let again = try JSONDecoder().decode(State.self, from: JSONEncoder().encode(stale))
    #expect(again == open)
  }

  @Test func progressStaysOnTheBar() {
    let below = ActivityPosition(symbol: "A", last: 9, stop: 10, target: 12, unrealizedCents: nil)
    let above = ActivityPosition(symbol: "A", last: 13, stop: 10, target: 12, unrealizedCents: nil)
    let inverted = ActivityPosition(symbol: "A", last: 11, stop: 12, target: 10, unrealizedCents: nil)
    #expect(below.progress == 0 && above.progress == 1 && inverted.progress == nil)
  }

  /// A position that is protected (with or without a target), unprotected, or without a result.
  static func row(_ symbol: String, stop: Decimal? = 10, target: Decimal? = nil, cents: Int? = 100) -> ActivityPosition {
    ActivityPosition(symbol: symbol, last: 11, stop: stop, target: target, unrealizedCents: cents)
  }

  static func state(_ positions: [ActivityPosition], alarm: String? = nil) -> State {
    State(state: alarm == nil ? .open : .alarm, dayPnlCents: 0, positions: positions, stopsConfirmedAt: nil,
      reasonCode: nil, alarmSymbol: alarm)
  }

  @Test func rowsUpToTheCapShowInTheBotsOrder() {
    let rows = ["A", "B", "C"].map { Self.row($0) }
    let state = Self.state(rows)
    #expect(state.shownPositions(limit: 3) == rows)
  }

  @Test func rowsPastTheCapKeepTheUnprotectedOnes() {
    let rows = [Self.row("A", cents: -50), Self.row("B", cents: 120), Self.row("C"), Self.row("D", stop: nil),
      Self.row("E", cents: -470)]
    let state = Self.state(rows, alarm: "E")
    // E (the alarm) and D (no stop) come first; A fills the last row; shown in the bot's order.
    #expect(state.shownPositions(limit: 3).map(\.symbol) == ["A", "D", "E"])
  }

  @Test func unprotectedIsTheAlarmsRowOrOneWithoutAStop() {
    let state = Self.state([Self.row("A"), Self.row("B", stop: nil)], alarm: "A")
    #expect(state.unprotected(state.positions[0]) && state.unprotected(state.positions[1]))
    let open = Self.state([Self.row("A"), Self.row("B", stop: nil)])
    #expect(!open.unprotected(open.positions[0]) && open.unprotected(open.positions[1]))
  }

  @Test func aSilentBotsRowWithoutAConfirmedStopIsUnprotected() {
    let pending = ActivityPosition(symbol: "B", last: 11, stop: 10, target: nil, unrealizedCents: 100,
      stopVerified: false)
    let silent = Self.silent([Self.verified("A"), pending, Self.row("C")], since: Self.newYork(10, 40))
    // A confirmed stop is fine; an unconfirmed one, or one from a bot that does not say, is not.
    #expect(silent.positions.map(silent.unprotected) == [false, true, true])
    // While the bot answers, a stop still waiting for the broker is the bot's own to watch.
    let open = Self.state([Self.verified("A"), pending])
    #expect(open.positions.map(open.unprotected) == [false, false])
  }

  @Test func onlyAStopBelowATargetDrawsTheBar() {
    #expect(Self.row("A", target: 12).showsBar)
    #expect(!Self.row("A").showsBar && !Self.row("A", stop: nil, target: 12).showsBar)
    #expect(!Self.row("A", stop: 12, target: 10).showsBar)
  }

  @Test func theAlarmsRowIsShownBeforeAnotherWithoutAStop() {
    let state = Self.state([Self.row("A", stop: nil), Self.row("B"), Self.row("C")], alarm: "C")
    #expect(state.shownPositions(limit: 1).map(\.symbol) == ["C"])
  }

  /// 2026-11-30 (a Monday) at `hour`:`minute` New York time (UTC−5).
  static func newYork(_ hour: Int, _ minute: Int, day: Int = 30) -> Date {
    var parts = DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute)
    parts.timeZone = TimeZone(identifier: "America/New_York")
    return Calendar(identifier: .gregorian).date(from: parts) ?? .distantPast
  }

  static func silent(_ positions: [ActivityPosition], since: Date) -> State {
    State(state: .alarm, dayPnlCents: 0, positions: positions, stopsConfirmedAt: nil,
      reasonCode: State.botSilent, alarmSymbol: nil, statusAt: Int(since.timeIntervalSince1970))
  }

  static func verified(_ symbol: String) -> ActivityPosition {
    ActivityPosition(symbol: symbol, last: 11, stop: 10, target: nil, unrealizedCents: 100, stopVerified: true)
  }

  @Test func theSilentFootnotePromisesBrokerStopsOnlyWhenTheyWereWorkingInTheSession() {
    let rows = [Self.verified("A"), Self.verified("B")]
    #expect(Self.silent(rows, since: Self.newYork(10, 40)).silentStops(at: Self.newYork(10, 45)) == .broker)
    // A stop the broker had not shown working, or a bot without the field: no promise.
    let pending = [Self.verified("A"), Self.row("B")]
    #expect(Self.silent(pending, since: Self.newYork(10, 40)).silentStops(at: Self.newYork(10, 45)) == nil)
    // Silent since the pre-market: its stops were the bot's own, so no promise in the session.
    #expect(Self.silent(rows, since: Self.newYork(9, 0)).silentStops(at: Self.newYork(9, 45)) == nil)
    // Silent since the day before.
    #expect(Self.silent(rows, since: Self.newYork(15, 0, day: 27)).silentStops(at: Self.newYork(10, 0)) == nil)
  }

  @Test func outsideTheSessionTheFootnoteSaysTheBrokerHoldsNoStops() {
    let rows = [Self.verified("A"), Self.verified("B")]
    #expect(Self.silent(rows, since: Self.newYork(15, 50)).silentStops(at: Self.newYork(16, 0)) == .outsideRegular)
    #expect(Self.silent(rows, since: Self.newYork(8, 0)).silentStops(at: Self.newYork(9, 29)) == .outsideRegular)
    // Saturday 2026-11-28.
    #expect(Self.silent(rows, since: Self.newYork(11, 0, day: 28)).silentStops(at: Self.newYork(11, 5, day: 28))
      == .outsideRegular)
  }

  @Test func aRowWithoutAConfirmedStopOrABotThatIsNotSilentGetsNoFootnote() {
    let noStop = [Self.verified("A"), Self.row("B", stop: nil)]
    #expect(Self.silent(noStop, since: Self.newYork(10, 40)).silentStops(at: Self.newYork(10, 45)) == nil)
    #expect(Self.silent(noStop, since: Self.newYork(17, 0)).silentStops(at: Self.newYork(17, 5)) == nil)
    // An unconfirmed stop wins over the hours too.
    let pending = [Self.verified("A"), Self.row("B")]
    #expect(Self.silent(pending, since: Self.newYork(17, 0)).silentStops(at: Self.newYork(17, 5)) == nil)
    #expect(Self.state([Self.verified("A")]).silentStops(at: Self.newYork(10, 45)) == nil)
  }

  @Test func stopVerifiedIsReadWhenSentAndAbsentFromAnOlderBot() throws {
    let sent = #"{"symbol":"A","last":"1","stop":"0.9","target":null,"unrealized_cents":5,"stop_verified":true}"#
    let older = #"{"symbol":"A","last":"1","stop":"0.9","target":null,"unrealized_cents":5}"#
    #expect(try JSONDecoder().decode(ActivityPosition.self, from: Data(sent.utf8)).stopVerified == true)
    #expect(try JSONDecoder().decode(ActivityPosition.self, from: Data(older.utf8)).stopVerified == nil)
  }

  @Test func theWatchedStopAndTheSilentFootnoteAreReadAsTheBotSentThem() throws {
    let document = try Wire.decoder().decode(LiveActivityV1.self, from: fixture("live-activity-v1.silent-watched.json"))
    let content = try #require(document.content)
    #expect(content.silentStopsSent == .noBroker)
    #expect(content.positions.map(\.stopWatched) == [true])
    let calm = try Wire.decoder().decode(LiveActivityV1.self, from: fixture("live-activity-v1.json"))
    #expect(calm.content?.silentStopsSent == nil)
    #expect(calm.content?.positions.map(\.stopWatched) == [false])
    let older = #"{"symbol":"A","last":"1","stop":"0.9","target":null,"unrealized_cents":5,"stop_verified":true}"#
    #expect(try JSONDecoder().decode(ActivityPosition.self, from: Data(older.utf8)).stopWatched == nil)
  }

  @Test func textSlotSplitsAtTheMarker() {
    let slot = TextSlot("Stops confirmed at broker \(TextSlot.marker) ago")
    #expect(slot.before == "Stops confirmed at broker " && slot.after == " ago")
    let spanish = TextSlot("Stops confirmados en el bróker hace \(TextSlot.marker)")
    #expect(spanish.before == "Stops confirmados en el bróker hace " && spanish.after == "")
    #expect(TextSlot("no marker") == TextSlot("no marker"))
    #expect(TextSlot("no marker").after == "")
  }
}
