import Foundation
import Testing
@testable import TickrKit

@Suite("A position the bot is selling is no missing-stop alarm")
struct CloseCoverTests {
  @Test func aSellingCloseCoversItsMissingStop() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.close-selling.json"))
    let status = try #require(response.status)
    let position = try #require(status.positions.first)
    #expect(position.stop.state == .missing)
    #expect(status.isClosing("ABCD"))
    #expect(status.isCovered(position))
    #expect(status.coverState(position) == .pending)
    #expect(status.coverTitle(position) == String(localized: L10n.stateClosing))
    let headline = Headline.make(response: response, readFailed: false)
    #expect(headline.severity == .attention)
    #expect(headline.text == String(localized: L10n.headlineClosing("ABCD")))
    // The ticker's stop event says the close, amber, not a red missing stop.
    let open = String(localized: L10n.tagOpen)
    let stop = try #require(Board.events(status).first { $0.text.hasPrefix("ABCD ") && $0.tag != open })
    #expect(stop.tone == .amber)
    #expect(stop.tag == String(localized: CloseStepText.closing))
  }

  /// The Risk screen's row counts what is under a stop; a sale under way is neither that nor a fault.
  @Test("The count of stops never takes a position being sold for one under a stop", arguments: [
    (["closing:t1"], StatusV1.StopsCheck.Mark.underWay), (["closing:t1", "stop-rejected:t1"], .failed),
  ])
  func aSaleIsNoStop(fences: [String], mark: StatusV1.StopsCheck.Mark) throws {
    let check = try #require(try served(fences: fences).status?.stopsCheck)
    #expect(check == StatusV1.StopsCheck(covered: 0, total: 1, mark: mark))
  }

  @Test func theCountPassesOnlyWithEveryPositionUnderAStop() throws {
    let status = try Wire.decoder().decode(StatusV1.self, from: fixture("status-v1.example.json"))
    let check = try #require(status.stopsCheck)
    #expect(status.positions.allSatisfy { $0.stop.state.isProtected })
    #expect(check == StatusV1.StopsCheck(covered: status.positions.count, total: status.positions.count, mark: .passed))
  }

  @Test("A close goes on under the fences it sets itself and those that only end buying", arguments: [
    ["closing:t1"], ["unprotected:t1"], ["entry-stop", "closing:t1"], ["stops-refused", "closing:t1"],
    ["foreign-position:EFGH", "closing:t1"], ["disk-low", "closing:t1"],
    ["market-feed-down", "closing:t1"],
  ])
  func aWorkingCloseIsNoAlarm(fences: [String]) throws {
    // The entry block every one of them sets asks for attention, as the bot serves it.
    let response = try served(fences: fences)
    let status = try #require(response.status)
    #expect(status.entryBlock?.attention == true)
    #expect(status.isClosing("ABCD"))
    #expect(Headline.make(response: response, readFailed: false).severity == .attention)
  }

  @Test("A pause and the fences a sale sets itself are no alarm; any other fence is", arguments: [
    (["closing:t1"], true), (["closing:t1", "unprotected:t1"], true), (["entry-stop"], true),
    (["closing:t1", "stops-refused"], true), ([], false), (["closing:t1", "foreign-position:EFGH"], false),
    (["entry-stop", "exit-refused:t2"], false), (["unprotected:t1", "a-newer-fence"], false),
  ])
  func calmFences(fences: [String], calm: Bool) throws {
    let status = try #require(try served(fences: fences).status)
    #expect(status.fencesRaiseNoAlarm == calm)
    // Another position without a stop is an alarm of its own.
    let bare = try served(fences: fences) { status in
      guard let sold = (status["positions"] as? [[String: Any]])?.first else { return }
      status["positions"] = [sold, sold.merging(["symbol": "EFGH"]) { _, new in new }]
    }
    #expect(bare.status?.fencesRaiseNoAlarm == false)
  }

  @Test("A new purchase waits for its stop without an alarm, until the wait fails", arguments: [
    ("pending", ["unprotected:t1"], "running", true), ("pending", ["unprotected:t1", "entry-stop"], "running", true),
    ("pending", ["unprotected:t1"], "stopped", false), ("pending", ["unprotected:t1"], "starting", false),
    ("pending", ["unprotected:t1"], "stopping", false), ("pending", ["unprotected:t1"], "a-newer-state", false),
    ("pending", ["unprotected:t1", "stops-refused"], "running", false),
    ("pending", ["unprotected:t1", "unprotected-timeout:t1"], "running", false),
    ("pending", ["unprotected:t1", "stop-rejected:t1"], "running", false),
    ("missing", ["unprotected:t1"], "running", false), ("unknown", ["unprotected:t1"], "running", false),
  ])
  func aNewStopOnItsWay(stop: String, fences: [String], bot: String, calm: Bool) throws {
    let response = try served(fences: fences) { status in
      guard let held = (status["positions"] as? [[String: Any]])?.first, let old = held["stop"] as? [String: Any]
      else { return }
      status["positions"] = [held.merging(["stop": old.merging(["state": stop]) { _, new in new }]) { _, new in new }]
      status["closes"] = [[String: Any]]()
      status["bot_state"] = bot
    }
    let status = try #require(response.status)
    #expect(status.positions.first?.stop.state.rawValue == stop)
    #expect(status.fencesRaiseNoAlarm == calm)
  }

  @Test("The check takes live fences first, then the latest agreement; without one it knows nothing")
  func brokerCheck() {
    let agreements: [Agreement?] = [.match, .mismatch, nil]
    let checks = { (fencesOn: Bool, calm: Bool) in
      agreements.map { BrokerCheck(fencesOn: fencesOn, calm: calm, agreement: $0, current: true) }
    }
    #expect(checks(true, true) == [.calmFences, .calmFences, .calmFences])
    #expect(checks(true, false) == [.fails, .fails, .fails])
    // Calm says nothing without fences: a mismatch stays one.
    #expect(checks(false, true) == [.agrees, .fails, .unknown])
    #expect(checks(false, false) == [.agrees, .fails, .unknown])
    #expect([BrokerCheck.agrees, .agreed, .calmFences, .fails, .unknown].map(\.agrees) == [true, true, false, false, nil])
    // A status that no longer stands: a match is an old one, a mismatch stays one.
    #expect(agreements.map { BrokerCheck(fencesOn: false, calm: false, agreement: $0, current: false) }
      == [.agreed, .fails, .unknown])
  }

  @Test("A fence that may hold the close keeps the alarm", arguments: [
    "cancel-unknown:ABCD-s1", "detail-unreadable:ABCD-s1", "unprotected-timeout:t1", "stop-rejected:t1",
    "quantity-mismatch:t1", "market-closed:t2", "broker-read-failed", "a-newer-fence:t1",
  ])
  func aHeldCloseKeepsTheAlarm(fence: String) throws {
    let response = try served(fences: ["closing:t1", fence])
    #expect(response.status?.isClosing("ABCD") == false)
    #expect(Headline.make(response: response, readFailed: false).severity == .alarm)
  }

  @Test("A bot that shuts down ends a sale that works and starts none", arguments: [
    ("running", "selling", true), ("stopping", "selling", true), ("stopping", "cancelling_stop", false),
    ("stopped", "selling", false), ("starting", "selling", false),
  ])
  func onlyARunningBotCloses(state: String, step: String, closing: Bool) throws {
    let response = try served(fences: state == "stopping" ? ["shutting-down", "closing:t1"] : ["closing:t1"]) { status in
      status["bot_state"] = state
      let close: [String: Any] = ["symbol": "ABCD", "step": step, "sold_quantity": "0", "since": NSNull()]
      status["closes"] = [close]
    }
    #expect(response.status?.isClosing("ABCD") == closing)
  }

  @Test("A close with nothing left to sell gives way to the hand sale's question", arguments: [
    ("cancelling_stop", "0", false), ("refused", "0", false), ("selling", "0", true), ("cancelling_stop", "4", true),
  ])
  func soldByHandWhileClosing(step: String, held: String, shown: Bool) throws {
    let response = try served(fences: ["stop-rejected:t1", "quantity-mismatch:t1"]) { status in
      let close: [String: Any] = ["symbol": "ABCD", "step": step, "sold_quantity": "0", "since": NSNull()]
      status["closes"] = [close]
      status["mismatches"] = [["symbol": "ABCD", "quantity": "10", "broker_quantity": held]]
    }
    let status = try #require(response.status)
    #expect((status.close(of: "ABCD") != nil) == shown)
    #expect(!status.isClosing("ABCD"))
  }

  @Test("Every screen says a missing or unreadable stop, not one on its way, nor while the bot is down", arguments: [
    ("missing", "running", true), ("unknown", "running", true), ("pending", "running", false),
    ("pending", "stopping", true), ("verified", "running", false), ("watched", "running", false), ("missing", "stopped", false),
  ])
  func aMissingStopIsSaidOnEveryScreen(stop: String, state: String, said: Bool) throws {
    let response = try served(fences: ["unprotected:t1"]) { status in
      status["bot_state"] = state
      status["closes"] = [[String: Any]]()
      var positions = status["positions"] as? [[String: Any]] ?? []
      var held = positions.first?["stop"] as? [String: Any] ?? [:]
      held["state"] = stop
      positions[0]["stop"] = held
      status["positions"] = positions
    }
    #expect(response.stopAlarmEverywhere == said)
    guard said else { return }
    #expect(Headline.make(response: response, readFailed: false).severity == .alarm)
  }

  @Test("A stop the broker refused, or one waited for past the bot's limit, is said on every screen",
    arguments: ["stops-refused", "stop-rejected:t1", "unprotected-timeout:t1"])
  func aFailedWaitIsSaidOnEveryScreen(fence: String) throws {
    let response = try served(fences: ["unprotected:t1", fence]) { status in
      status["closes"] = [[String: Any]]()
      var positions = status["positions"] as? [[String: Any]] ?? []
      positions[0]["stop"] = (positions[0]["stop"] as? [String: Any] ?? [:]).merging(["state": "pending"]) { $1 }
      status["positions"] = positions
    }
    #expect(response.stopAlarmEverywhere)
  }

  @Test func aPositionTheBotSellsIsNotSaidOnEveryScreen() throws {
    #expect(try !served(fences: ["closing:t1"]).stopAlarmEverywhere)
  }

  @Test("A missing stop is named in place of the close's steps, unless the bot is selling the position", arguments: [
    ("selling", "missing", "closing:t1", true), ("cancelling_stop", "missing", "stop-rejected:t1", false),
    ("cancelling_stop", "unknown", "stop-rejected:t1", false), ("cancelling_stop", "verified", "cancel-unknown:s1", true),
    ("refused", "missing", "exit-refused:t1", false), ("refused", "pending", "exit-refused:t1", true),
    ("not_filled", "verified", "exit-not-filled:t1", true), ("held", "watched", "closing:t1", true),
    ("stop_unconfirmed", "unknown", "cancel-unknown:s1", true), ("stop_unconfirmed", "missing", "cancel-unknown:s1", false),
  ])
  func stepsNeverHideAMissingStop(step: String, stop: String, fence: String, shown: Bool) throws {
    let response = try served(fences: [fence]) { status in
      let close: [String: Any] = ["symbol": "ABCD", "step": step, "sold_quantity": "0", "since": NSNull()]
      status["closes"] = [close]
      guard var position = (status["positions"] as? [[String: Any]])?.first else { return }
      position["stop"] = (position["stop"] as? [String: Any])?.merging(["state": stop]) { _, new in new }
      status["positions"] = [position]
    }
    let status = try #require(response.status)
    let position = try #require(status.positions.first)
    #expect((status.closeSteps(position) != nil) == shown)
  }

  @Test("A sale works on while the broker holds none of the position: its steps stay", arguments: [("0", true), ("4", false)])
  func stepsStayOnceNothingIsHeld(held: String, shown: Bool) throws {
    let response = try served(fences: ["quantity-mismatch:t1"]) { status in
      status["closes"] = [["symbol": "ABCD", "step": "selling", "sold_quantity": "0", "since": NSNull()] as [String: Any]]
      status["mismatches"] = [["symbol": "ABCD", "quantity": "10", "broker_quantity": held]]
      guard var position = (status["positions"] as? [[String: Any]])?.first else { return }
      position["stop"] = (position["stop"] as? [String: Any])?.merging(["state": "missing"]) { _, new in new }
      status["positions"] = [position]
    }
    let status = try #require(response.status)
    let position = try #require(status.positions.first)
    #expect(!status.isClosing("ABCD"))
    #expect((status.closeSteps(position) != nil) == shown)
    #expect(status.close(of: "ABCD") != nil)
  }

  /// The sample of a working close with these fences and the entry block the bot serves for them.
  func served(
    fences: [String], change: (inout [String: Any]) -> Void = { _ in }
  ) throws -> StatusResponseV1 {
    let data = try fixture("status-response-v1.close-selling.json")
    var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    let sample = try #require((status["fences"] as? [[String: Any]])?.first)
    status["fences"] = fences.map { sample.merging(["kind": $0]) { _, new in new } }
    let block: [String: Any] = [
      "cause": "closing", "text": "a close sells 6 of 10", "attention": true, "params": [String: String](),
    ]
    status["entry_block"] = block
    change(&status)
    json["status"] = status
    return try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: json))
  }

  @Test func aStuckCloseIsNotClosing() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.close-refused.json"))
    let status = try #require(response.status)
    #expect(!status.isClosing("ABCD"))
    let position = try #require(status.positions.first)
    #expect(status.coverState(position) == position.stop.state)
    #expect(status.coverTitle(position) == Board.stopStateTitle(position.stop.state))
  }

  @Test("The notice of a finished sale says Today only while a past day is on screen")
  func soldNotice() {
    let live = String(localized: CloseStepText.soldNotice("NVRA", "4.12", "+$8.00", pastDay: false))
    let past = String(localized: CloseStepText.soldNotice("NVRA", "4.12", "+$8.00", pastDay: true))
    #expect(live == "NVRA sold at 4.12 · +$8.00")
    #expect(past == "Today: " + live)
  }

  /// The bot's own stop after the broker refused the stops of several trades: buying waits for
  /// Resume, a close goes on. The entry block names one cause, here the close's or the stop's own.
  @Test(arguments: ["closing", "stops_refused"])
  func refusedStopsHoldEntriesNotCloses(cause: String) throws {
    let values = ["broker": "Some Broker", "trades": "3"]
    let params = values.merging(["fence": "stops_refused"]) { _, new in new }
    let response = try served(fences: ["closing:t1", "stops-refused"]) { status in
      status["fences"] = (status["fences"] as? [[String: Any]])?.map { fence in
        fence["kind"] as? String == "stops-refused"
          ? fence.merging(["code": "stops_refused", "params": values]) { _, new in new } : fence
      }
      status["entry_block"] = ["cause": cause, "text": "bot words", "attention": true, "params": params] as [String: Any]
    }
    let read = try #require(response.status)
    #expect(read.isClosing("ABCD"))
    #expect(read.entriesHold == .stopsRefused)
    let line = try #require(FenceReason.stopsRefused.text(values))
    #expect(line.contains("Some Broker") && line.contains("3"))
    #expect(read.resumeLine == line)
  }

  /// A block with its values says the fence's sentence; without them the fence's name.
  @Test func refusedStopsBlockInWords() {
    let params = ["fence": "stops_refused", "broker": "Some Broker", "trades": "3"]
    #expect(ApiText.entryBlock(EntryBlock(cause: "stops_refused", text: "bot words", attention: true, params: params))
      == FenceReason.stopsRefused.text(params))
    #expect(ApiText.entryBlock(EntryBlock(cause: "stops_refused", text: "bot words", attention: true))
      == String(localized: L10n.fenceStopsRefused))
  }
}

extension CloseCoverTests {
  @Test("What holds up buying is an alarm unless its cause and every fence are a close's or a pause's", arguments: [
    ("closing", ["closing:t1"], true), ("entry_stop", ["entry-stop"], true),
    ("stops_refused", ["closing:t1", "stops-refused"], true), ("unprotected", ["unprotected:t1"], true),
    // The cause is no alarm, but another fence is.
    ("closing", ["closing:t1", "exit-refused:t2"], false),
    // The fences are no alarm, but the cause is another one, known as a fence or not.
    ("daily_ceiling", ["closing:t1"], false), ("bot_stopped", ["entry-stop"], false),
    ("disk_low", ["closing:t1"], false),
  ])
  func entryBlockInAClose(cause: String, fences: [String], calm: Bool) throws {
    let status = try blocked(cause: cause, fences: fences)
    #expect(status.entryBlockRaisesNoAlarm == calm)
    #expect(entriesTone(status) == (calm ? .amber : .red))
  }

  @Test("A closed gate stays an alarm even when a close or a pause is the cause shown", arguments: [
    ("closing", "closing:t1"), ("entry_stop", "entry-stop"),
  ])
  func closedGateInAClose(cause: String, fence: String) throws {
    let status = try blocked(cause: cause, fences: [fence], gateOpen: false)
    #expect(!status.entryBlockRaisesNoAlarm)
    #expect(entriesTone(status) == .red)
  }

  private func blocked(cause: String, fences: [String], gateOpen: Bool = true) throws -> StatusV1 {
    try #require(try served(fences: fences) { status in
      status["entry_block"] = (status["entry_block"] as? [String: Any])?.merging(["cause": cause]) { _, new in new }
      status["trading_gate"] = (status["trading_gate"] as? [String: Any])?.merging(["open": gateOpen]) { _, new in new }
    }.status)
  }

  /// The colour of the risk stage's "Entries" line.
  private func entriesTone(_ status: StatusV1) -> StageDetail.Tone? {
    let sources = StageSources(flow: nil, skipped: nil, watching: nil, status: status, settings: nil, checkHolds: true)
    return StageDetail.make(.risk, from: sources).facts.first { $0.label == String(localized: L10n.stageEntries) }?.tone
  }
}

extension CloseCoverTests {
  @Test("The headline names a close that waits for the broker about its stop, unless a stop is missing", arguments: [
    ("unknown", "0", nil, "Nothing is sold yet. Look in the broker app."),
    ("verified", "4", nil, "Nothing more is sold. Look in the broker app."),
    ("unknown", "0", "pending", "Nothing is sold yet. Look in the broker app."),
    ("missing", "0", nil, nil), ("unknown", "0", "missing", nil),
  ])
  func aWaitingCloseIsSaid(stop: String, sold: String, other: String?, line: String?) throws {
    let response = try served(fences: ["cancel-unknown:s1"]) { status in
      let close: [String: Any] = ["symbol": "ABCD", "step": "stop_unconfirmed", "sold_quantity": sold, "since": NSNull()]
      status["closes"] = [close]
      guard let held = (status["positions"] as? [[String: Any]])?.first, let old = held["stop"] as? [String: Any]
      else { return }
      func position(_ symbol: String, _ state: String) -> [String: Any] {
        held.merging(["symbol": symbol, "stop": old.merging(["state": state]) { $1 }]) { $1 }
      }
      status["positions"] = [position("ABCD", stop)] + (other.map { [position("EFGH", $0)] } ?? [])
    }
    #expect(response.status?.close(of: "ABCD")?.step.stuck == true)
    #expect(response.status?.isClosing("ABCD") == false)
    let headline = Headline.make(response: response, readFailed: false)
    #expect((headline.text == "ABCD: the close is waiting") == (line != nil))
    #expect(headline.severity == (line == nil ? .alarm : .attention))
    if let line { #expect(headline.detail == line) }
    let status = try #require(response.status)
    let position = try #require(status.positions.first)
    // The live flow, the marks and the checks agree with the headline: nothing red beside its amber.
    #expect(status.coverState(position) == (position.stop.state == .unknown ? .pending : position.stop.state))
    #expect(status.coverTitle(position) == Board.stopStateTitle(status.coverState(position)))
    #expect(status.awaitsTheBroker(position) == (position.stop.state == .unknown))
    #expect((FunnelStops(status: status, flow: nil, bought: 1)?.problem?.kind == .waiting) == (line != nil && stop == "unknown"))
    #expect((status.stopsCheck?.mark == .failed) == (line == nil || other != nil))
  }
  @Test("The bot's own sample of a close whose stop is not confirmed off reads and speaks as that")
  func theBotsSampleWaits() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.close-stop-unconfirmed.json"))
    let status = try #require(response.status)
    let position = try #require(status.positions.first)
    #expect(status.closeSteps(position)?.step == .stopUnconfirmed)
    #expect(status.coverState(position) == .pending)
    #expect(status.coverTitle(position) == Board.stopStateTitle(.pending))
    // Every screen says it, in the amber of this headline.
    #expect(response.stopAlarmEverywhere)
    // Its row on Home and its stop's event are amber as well.
    #expect(status.awaitsTheBroker(position) && !status.awaitsItsStop(position))
    #expect(Board.events(status).first { $0.tag == Board.stopTag(position.stop.state) }?.tone == .amber)
    let flow = try Wire.decoder().decode(FlowV1.self, from: fixture("flow-v1.json"))
    #expect(FlowBoard.marks(flow: flow, skipped: nil, status: status).first { $0.id == "ABCD" }?.tone == .pending)
    let headline = Headline.make(response: response, readFailed: false)
    #expect(headline.text == "ABCD: the close is waiting" && headline.severity == .attention)
  }
}
