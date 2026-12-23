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

  /// The running bot's status: ABCD open or gone, its close at `step`, and the command's `outcome`.
  /// `second` is when it was written: a close ends only with a later status than the one that took it.
  private func status(
    open: Bool, step: String? = nil, outcome: String? = nil, second: Int = 0
  ) throws -> StatusResponseV1 {
    let data = try Data(contentsOf: Self.fixtures.appendingPathComponent("status-response-v1.json"))
    var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    let first = try #require((status["positions"] as? [[String: Any]])?.first)
    status["bot_state"] = "running"
    status["written_at"] = "2026-11-16T15:00:1\(second).000Z"
    status["positions"] = open ? [first.merging(["symbol": "ABCD"]) { $1 }] : []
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
  private func said(_ desk: CommandDesk, _ response: StatusResponseV1, saleSaid: Bool = false) -> [String] {
    desk.read(response)
    return desk.outcomes(in: response.status, saleSaid: saleSaid).map(\.title)
  }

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
    #expect(try said(desk, status(open: false, outcome: "done", second: 1), saleSaid: true).isEmpty)
    #expect(try said(desk, status(open: false, outcome: "done", second: 2)).isEmpty)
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
