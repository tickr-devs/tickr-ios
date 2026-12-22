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

  /// A status written at `at`, with the followed command's record when `outcome` is given.
  private func answer(
    _ at: String = later, state: String = "running", outcome: String? = nil, held: Bool = false, closing: Bool = false,
    stale: Bool = false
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
    return try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: response))
  }

  private func follow(_ command: OperatorCommand) throws -> CommandFollow {
    var json = try #require(JSONSerialization.jsonObject(with: fixture("command-accepted-v1.json")) as? [String: Any])
    var record = try #require(json["command"] as? [String: Any])
    record["command_id"] = Self.id
    record["requested_at"] = Self.pressed
    json["command"] = record
    let accepted = try Wire.decoder().decode(CommandAcceptedV1.self, from: JSONSerialization.data(withJSONObject: json))
    var follow = CommandFollow()
    follow.queued(command, accepted.command)
    return follow
  }

  private func started() throws -> CommandFollow {
    var json = try #require(JSONSerialization.jsonObject(with: fixture("bot-start-v1.json")) as? [String: Any])
    json["requested_at"] = Self.pressed
    var follow = CommandFollow()
    follow.started(try Wire.decoder().decode(BotStartV1.self, from: JSONSerialization.data(withJSONObject: json)))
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

  @Test func aCommandNotTakenInTimeIsNotCarriedOut() throws {
    let press = CommandPress.command(.entryStop(on: true))
    var follow = try follow(.entryStop(on: true))
    #expect(follow.lapse(press, id: "another") == nil, "an older command's limit says nothing of this one")
    #expect(follow.lapse(press, id: Self.id)?.result == .refused(String(localized: CommandCardText.noAnswer)))
    #expect(!follow.busy)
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
    var follow = try started()
    #expect(follow.lapse(.start, id: nil)?.result == .refused(String(localized: CommandCardText.noAnswer)))
    #expect(follow.step(.start) == nil && follow.followsStart)
    #expect(try follow.read(answer()).map(\.result) == [.done])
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
