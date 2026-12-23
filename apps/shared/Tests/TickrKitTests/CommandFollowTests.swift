import Foundation
import Testing
@testable import TickrKit

/// A pressed command followed to the bot's own answer (`CommandFollow`), on the contract fixtures.
@Suite struct CommandFollowTests {
  /// The fixtures' command id, and moments around the fixtures' single time.
  static let id = "0b6f7c1e-2f0a-4c55-9d1e-6a1d2f3e4b5c"
  static let pressed = "2026-11-16T15:00:01.000Z"
  static let later = "2026-11-16T15:00:05.000Z"
  static let muchLater = "2026-11-16T15:00:09.000Z"
  /// Seconds of a command age limit that ends between `later` and `muchLater`.
  static let maxAge: Decimal = 6

  /// A status written at `at` and served then, or at `served`, with the followed command's record when `outcome` is given.
  private func answer(
    _ at: String = later, state: String = "running", outcome: String? = nil, held: Bool = false, closing: Bool = false,
    served: String? = nil, stale: Bool = false
  ) throws -> StatusResponseV1 {
    let name = held ? "status-response-v1.closing.json" : "status-response-v1.json"
    var response = try #require(JSONSerialization.jsonObject(with: fixture(name)) as? [String: Any])
    var status = try #require(response["status"] as? [String: Any])
    status["written_at"] = at
    status["bot_state"] = state
    status["stop_progress"] = NSNull()
    if !held { status["positions"] = [Any](); status["position"] = NSNull() }
    status["closes"] = closing
      ? [["symbol": "ABCD", "step": "selling", "sold_quantity": "0", "since": NSNull()] as [String: Any]] : []
    status["recent_commands"] = outcome.map {
      [["command_id": Self.id, "kind": "flatten", "requested_at": Self.pressed, "processed_at": at, "outcome": $0,
        "cause": NSNull(), "cause_codes": [Any]()] as [String: Any]]
    } ?? []
    response["status"] = status
    response["stale"] = stale
    response["served_at"] = served ?? at
    return try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: response))
  }

  private func follow(_ command: OperatorCommand, maxAge: Decimal? = nil) throws -> CommandFollow {
    var json = try #require(JSONSerialization.jsonObject(with: fixture("command-accepted-v1.json")) as? [String: Any])
    var record = try #require(json["command"] as? [String: Any])
    record["command_id"] = Self.id
    record["requested_at"] = Self.pressed
    json["command"] = record
    let accepted = try Wire.decoder().decode(CommandAcceptedV1.self, from: JSONSerialization.data(withJSONObject: json))
    var follow = CommandFollow()
    follow.queued(command, accepted.command, maxAge: maxAge)
    return follow
  }

  private func started(maxAge: Decimal? = nil) throws -> CommandFollow {
    var json = try #require(JSONSerialization.jsonObject(with: fixture("bot-start-v1.json")) as? [String: Any])
    json["requested_at"] = Self.pressed
    var follow = CommandFollow()
    follow.started(try Wire.decoder().decode(BotStartV1.self, from: JSONSerialization.data(withJSONObject: json)),
      maxAge: maxAge)
    return follow
  }

  @Test func queuedIsNotDoneUntilTheBotRecordsIt() throws {
    let command = OperatorCommand.entryStop(on: true)
    var follow = try follow(command)
    #expect(try follow.read(answer()).isEmpty)
    #expect(follow.step(.command(command)) == .waiting)
    #expect(try follow.read(answer(outcome: "done")).map(\.result) == [.done])
    #expect(follow.step(.command(command)) == nil && !follow.busy)
  }

  @Test func aRefusalEndsWithItsCause() throws {
    var follow = try follow(.stopBot)
    let ended = try follow.read(answer(outcome: "refused"))
    #expect(ended.map(\.id) == [Self.id])
    #expect(ended.map(\.result) == [.refused(String(localized: CommandCardText.noCause))])
  }

  @Test func aStopIsDoneOnlyOnceTheBotIsStopped() throws {
    var follow = try follow(.stopBot)
    #expect(try follow.read(answer(state: "stopping", outcome: "done")).isEmpty, "taken, still finishing")
    #expect(follow.step(.command(.stopBot)) == .finishing)
    #expect(try follow.read(answer(state: "stopped", outcome: "done")).map(\.result) == [.done])
  }

  @Test func aBotSilentWhileStoppingIsNotCalledStopped() throws {
    var follow = try follow(.stopBot)
    #expect(try follow.read(answer(state: "stopping", outcome: "done", stale: true)).map(\.result) == [.gone])
  }

  @Test func aCloseIsDoneOnceThePositionIsGone() throws {
    let close = OperatorCommand.flattenSymbol("ABCD")
    var follow = try follow(close)
    #expect(try follow.read(answer(outcome: "done", held: true)).isEmpty, "taken: the sale has not begun")
    #expect(try follow.read(answer(Self.muchLater, outcome: "done", held: true, closing: true)).isEmpty)
    #expect(follow.step(.command(close)) == .selling)
    #expect(try follow.read(answer(Self.muchLater, outcome: "done")).map(\.result) == [.done])
  }

  @Test func aCloseThatStoppedWithSharesLeftIsNotCalledClosed() throws {
    var follow = try follow(.flattenSymbol("ABCD"))
    _ = try follow.read(answer(outcome: "done", held: true, closing: true))
    #expect(try follow.read(answer(Self.muchLater, outcome: "done", held: true)).map(\.result) == [.gone])
  }

  @Test func aCommandWithNoRecordAfterTheLimitIsNotCarriedOut() throws {
    let command = OperatorCommand.entryStop(on: true)
    var follow = try follow(command, maxAge: Self.maxAge)
    #expect(try follow.read(answer()).isEmpty, "before the limit it may still be taken")
    #expect(try follow.read(answer(served: Self.muchLater)).isEmpty, "the status is older than the limit: it proves nothing")
    #expect(follow.step(.command(command)) == .waiting)
    #expect(try follow.read(answer(Self.muchLater)).map(\.result) == [.refused(String(localized: CommandCardText.noAnswer))])
    #expect(!follow.busy)
  }

  @Test func aRecordFirstReadAfterTheLimitStillCounts() throws {
    var follow = try follow(.entryStop(on: true), maxAge: Self.maxAge)
    #expect(try follow.read(answer(Self.muchLater, outcome: "done")).map(\.result) == [.done])
    var close = try self.follow(.flattenSymbol("ABCD"), maxAge: Self.maxAge)
    #expect(try close.read(answer(Self.muchLater, outcome: "done", held: true, closing: true)).isEmpty)
    #expect(close.step(.command(.flattenSymbol("ABCD"))) == .selling)
  }

  @Test func aBotSilentPastTheLimitIsNotSaidToHaveRefused() throws {
    var follow = try follow(.stopBot, maxAge: Self.maxAge)
    #expect(try follow.read(answer(served: Self.later, stale: true)).isEmpty)
    #expect(try follow.read(answer(served: Self.muchLater, stale: true)).map(\.result) == [.gone])
  }

  @Test func aStartGoesThroughItsChecksAndRecoveryToRunning() throws {
    var follow = try started()
    #expect(follow.step(.start) == .checking)
    #expect(try follow.read(answer("2026-11-16T14:59:00.000Z", state: "stopped", stale: true)).isEmpty, "the old last status")
    #expect(follow.step(.start) == .checking)
    #expect(try follow.read(answer(state: "starting")).isEmpty)
    #expect(follow.step(.start) == .recovering)
    #expect(try follow.read(answer(Self.muchLater)).map(\.result) == [.done])
  }

  @Test func anOverdueStartCanBePressedAgainAndIsStillFollowed() throws {
    var follow = try started(maxAge: Self.maxAge)
    let old = "2026-11-16T14:59:00.000Z"
    #expect(try follow.read(answer(old, state: "stopped", served: Self.later, stale: true)).isEmpty)
    let ended = try follow.read(answer(old, state: "stopped", served: Self.muchLater, stale: true))
    #expect(ended.map(\.result) == [.refused(String(localized: CommandCardText.noAnswer))])
    #expect(follow.step(.start) == nil && follow.followsStart)
    #expect(try follow.read(answer(old, state: "stopped", served: Self.muchLater, stale: true)).isEmpty, "said once")
    #expect(try follow.read(answer()).map(\.result) == [.done])
  }

  @Test func aRunningBotFirstReadAfterTheLimitIsAStartDone() throws {
    var follow = try started(maxAge: Self.maxAge)
    #expect(try follow.read(answer(Self.muchLater)).map(\.result) == [.done])
    follow = try started(maxAge: Self.maxAge)
    #expect(try follow.read(answer(Self.muchLater, state: "starting")).isEmpty, "up, and still reading its positions")
    #expect(follow.step(.start) == .recovering)
  }

  @Test func onlyAStartsOwnFailedChecksAfterThePressStopIt() throws {
    func system(_ startedAt: String, job: String) throws -> SystemV1 {
      var json = try #require(JSONSerialization.jsonObject(with: fixture("system-v1.attention.json")) as? [String: Any])
      var check = try #require(json["morning_check"] as? [String: Any])
      check["started_at"] = startedAt
      check["job"] = job
      json["morning_check"] = check
      return try Wire.decoder().decode(SystemV1.self, from: JSONSerialization.data(withJSONObject: json))
    }
    var follow = try started()
    #expect(try follow.read(system("2026-11-16T14:00:00.000Z", job: "bot-start")).isEmpty, "an earlier start's")
    #expect(try follow.read(system(Self.later, job: "preflight")).isEmpty, "the morning job's")
    let ended = try follow.read(system(Self.later, job: "bot-start"))
    #expect(ended.count == 1 && !follow.followsStart)
  }

  @Test func noticesNameTheCommandAsItsButtonDoes() {
    #expect(Board.commandTitle(for: .cancelEntry("ABCD")).contains("ABCD"))
    #expect(Board.commandTitle(for: .emergency) == Board.commandTitle(.flatten))
    #expect(Board.commandTitle(for: OperatorCommand.flattenSymbol("ABCD")).contains("ABCD"))
    #expect(Board.commandTitle(for: OperatorCommand.flatten) == Board.commandTitle(.flatten))
  }
}
