import FactoryTesting
import Foundation
import Testing
@testable import TickrDesign
import TickrKit

/// When a close no card tells is said to be done: the bot's record only says that it took it.
@MainActor
@Suite(.container) struct CloseOutcomeTests {
  static let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("../../../../tests/api/fixtures").standardizedFileURL
  nonisolated static let everyClose: [OperatorCommand] = [.flattenSymbol("ABCD"), .emergency]

  /// The accepted command of the fixture, queued as any close.
  private let record: CommandV1

  init() throws {
    let data = try Data(contentsOf: Self.fixtures.appendingPathComponent("command-accepted-v1.json"))
    record = try JSONDecoder().decode(CommandAcceptedV1.self, from: data).command
  }

  /// The running bot's status: ABCD open or gone, its close at `step`, the command's `outcome`, and
  /// another position open or not (`other`).
  /// `bare`: the open positions have no stop.
  /// `second` is when it was written: a close ends only with a later status than the one that took it.
  private func status(
    open: Bool, step: String? = nil, outcome: String? = nil, other: Bool = false, second: Int = 0, bare: Bool = false
  ) throws -> StatusResponseV1 {
    let data = try Data(contentsOf: Self.fixtures.appendingPathComponent("status-response-v1.json"))
    var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    let first = try #require((status["positions"] as? [[String: Any]])?.first)
    status["bot_state"] = "running"
    status["written_at"] = "2026-11-16T15:00:1\(second).000Z"
    status["positions"] = ((open ? ["ABCD"] : []) + (other ? ["EFGH"] : [])).map { symbol in
      let stop: [String: Any] = bare ? ["stop": ["state": "missing", "price": NSNull(), "client_order_id": NSNull()]] : [:]
      return first.merging(["symbol": symbol]) { $1 }.merging(stop) { $1 }
    }
    status["closes"] = step.map {
      [["symbol": "ABCD", "step": $0, "sold_quantity": "0", "since": NSNull()] as [String: Any]]
    } ?? []
    status["recent_commands"] = outcome.map {
      [["command_id": record.commandId, "kind": "flatten", "requested_at": "2026-11-16T15:00:01.000Z",
        "processed_at": "2026-11-16T15:00:02.000Z", "outcome": $0, "cause": NSNull(), "cause_codes": [Any]()] as [String: Any]]
    } ?? []
    json["status"] = status
    json["stale"] = false
    return try JSONDecoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: json))
  }

  /// A desk that sent `command`.
  private func desk(_ command: OperatorCommand) -> CommandDesk {
    let desk = CommandDesk()
    desk.queued(command, record, maxAge: nil)
    desk.awaits(record.commandId, command, title: "Close")
    return desk
  }

  /// What a notice says with `response`, read as a model does.
  private func said(_ desk: CommandDesk, _ response: StatusResponseV1, sold: Set<String> = []) -> [String] {
    desk.read(response)
    return desk.outcomes(in: response.status, sold: sold).map(\.title)
  }

<<<<<<< HEAD
=======
  @Test("A close sent from this app waits for the bot, then for its stop, and only then sells")
  func whatTheCloseDoes() throws {
    let close = OperatorCommand.flattenSymbol("ABCD")
    let desk = desk(close)
    func line(_ response: StatusResponseV1) -> String {
      desk.read(response)
      return desk.close(of: "ABCD", sending: nil, response).line.key
    }
    #expect(try line(status(open: true)) == ButtonText.waiting.key)
    // Taken, but the close has no step yet: its stop is still at the broker.
    #expect(try line(status(open: true, outcome: "done", second: 1)) == CommandCardText.stopFirst.key)
    #expect(try line(status(open: true, step: "cancelling_stop", outcome: "done", second: 2)) == CommandCardText.stopFirst.key)
    #expect(try line(status(open: true, step: "selling", outcome: "done", second: 3)) == CommandCardText.selling.key)
  }

  @Test("A close of a position without a stop has no stop to take off")
  func aCloseWithoutAStopSells() throws {
    let desk = desk(.flattenSymbol("ABCD"))
    let response = try status(open: true, step: "cancelling_stop", outcome: "done", second: 1, bare: true)
    desk.read(response)
    #expect(desk.close(of: "ABCD", sending: nil, response).line.key == CommandCardText.selling.key)
  }

>>>>>>> origin/main
  @Test("A close is said to be done once its position is gone, never while it sells", arguments: everyClose)
  func doneWhenSold(command: OperatorCommand) throws {
    let desk = desk(command)
    #expect(try said(desk, status(open: true, step: "selling", outcome: "done")).isEmpty)
    #expect(try said(desk, status(open: true, step: "selling", outcome: "done", second: 1)).isEmpty)
    #expect(try said(desk, status(open: false, outcome: "done", second: 2)) == ["Close"])
    #expect(try said(desk, status(open: false, outcome: "done", second: 3)).isEmpty, "said once")
  }

  @Test("A sale that filled between two reads, or before the first read of a joining model, is said", arguments: everyClose)
  func fastSale(command: OperatorCommand) throws {
    #expect(try said(desk(command), status(open: false, outcome: "done")) == ["Close"])
  }

  @Test("The sale's own notice says it: no second one", arguments: everyClose)
  func saleSaysIt(command: OperatorCommand) throws {
    let desk = desk(command)
    #expect(try said(desk, status(open: true, step: "selling", outcome: "done")).isEmpty)
    #expect(try said(desk, status(open: false, outcome: "done", second: 1), sold: ["ABCD"]).isEmpty)
    #expect(try said(desk, status(open: false, outcome: "done", second: 2)).isEmpty)
  }

  @Test("Another position's sale in the same status hides no close that nothing else says; Close all is told by any")
  func anotherSale() throws {
    let done = try status(open: false, outcome: "done")
    #expect(said(desk(.flattenSymbol("ABCD")), done, sold: ["EFGH"]) == ["Close"])
    #expect(said(desk(.emergency), done, sold: ["EFGH"]).isEmpty)
  }

  @Test("One position's close is done once that one is gone; Close all only once every position is")
  func anotherStaysOpen() throws {
    let left = try status(open: false, outcome: "done", other: true)
    #expect(said(desk(.flattenSymbol("ABCD")), left) == ["Close"])
    let all = desk(.emergency)
    #expect(try said(all, status(open: true, step: "selling", outcome: "done", other: true)).isEmpty)
    #expect(try said(all, status(open: false, step: "selling", outcome: "done", other: true, second: 1)).isEmpty)
    #expect(try said(all, status(open: false, outcome: "done", second: 2)) == ["Close"])
  }

  @Test("A close that ended with its position still open is never said to be done", arguments: everyClose)
  func endedUnsold(command: OperatorCommand) throws {
    let desk = desk(command)
    #expect(try said(desk, status(open: true, step: "selling", outcome: "done")).isEmpty)
    #expect(try said(desk, status(open: true, outcome: "done", second: 1)).isEmpty)
    #expect(try said(desk, status(open: false, outcome: "done", second: 2)).isEmpty, "sold later by something else")
  }

  @Test("A refused close is said at once", arguments: everyClose)
  func refused(command: OperatorCommand) throws {
    #expect(try said(desk(command), status(open: true, outcome: "refused")) == ["Close"])
  }
}
