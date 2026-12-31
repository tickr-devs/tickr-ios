import FactoryTesting
import Foundation
import Testing
@testable import TickrDesign
import TickrKit

/// What the bot's cards show for the bot's state and the commands on their way.
@MainActor
@Suite(.container) struct CommandDeskTests {
  private func response(
    _ state: String, stale: Bool = false, _ edit: (inout [String: Any]) -> Void = { _ in }
  ) throws -> StatusResponseV1 {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../tests/api/fixtures/status-response-v1.json").standardizedFileURL
    var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    status["bot_state"] = state
    edit(&status)
    json["status"] = status
    json["stale"] = stale
    return try JSONDecoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: json))
  }

  @Test("A stopped bot shows Start, never a dead Pause; a stopping or starting one its progress")
  func cards() throws {
    let desk = CommandDesk()
    func cards(_ state: String, canStart: Bool = false) throws -> CommandDesk.Cards {
      try desk.cards(response(state), sending: nil, starting: false, canStart: canStart)
    }
    #expect(try cards("running") == .entriesAndStop)
    #expect(try cards("stopping") == .stop)
    #expect(try cards("starting") == .start)
    #expect(try cards("stopped", canStart: true) == .start)
    #expect(try cards("stopped") == .none)
    #expect(try desk.stop(sending: nil, response("stopping")).phase == .loading)
    #expect(try desk.stop(sending: nil, response("stopping", stale: true)).phase == .ready, "a stale status proves nothing")
  }

  @Test("A close card keeps its place until the position is sold, then says so before the next one's")
  func closeKeepsItsPlace() throws {
    let desk = CommandDesk()
    let open = try response("running")
    let symbol = try #require(open.status?.positions.first?.symbol)
    func closing(_ step: String) throws -> StatusResponseV1 {
      try response("running") { $0["closes"] = [["symbol": symbol, "step": step, "sold_quantity": "0", "since": NSNull()]] }
    }
    #expect(desk.close(of: symbol, sending: nil, open).phase == .ready)
    let selling = try desk.close(of: symbol, sending: nil, closing("selling"))
    #expect(selling.phase == .loading && selling.line.key == CommandCardText.selling.key)
    let stuck = try desk.close(of: symbol, sending: nil, closing("refused"))
    #expect(stuck.phase == .ready && stuck.rests)

    desk.finish(.command(.flattenSymbol(symbol)))
    let sold = try response("running") { $0["positions"] = [Any]() }
    let next = desk.close(of: "NEXT", sending: nil, sold)
    #expect(next.symbol == symbol && next.phase == .done)
    #expect(try desk.closeAllRests(sending: nil, response("running")), "Close all may have just moved under the finger")
    #expect(desk.closeAllRest(sending: nil, sold) == .waits(symbol))
    #expect(desk.close(of: "NEXT", sending: nil, open).symbol == "NEXT", "still open: not sold")
  }

  @Test("A position is never closed by two cards at once")
  func closesRestEachOther() throws {
    let desk = CommandDesk()
    let open = try response("running")
    let positions = try #require(open.status?.positions)
    let symbol = try #require(positions.first?.symbol)
    #expect(desk.close(of: symbol, sending: .emergency, open).rests)
    #expect(!desk.close(of: symbol, sending: nil, open).rests)
    #expect(!desk.closeAllRests(sending: nil, open))
    #expect(desk.closeAllRests(sending: .flattenSymbol(symbol), open))
  }

  @Test("Close all rests while another position's close runs, unless it is stuck, and for a moment after it was refused")
  func closeAllWaitsForAnotherClose() throws {
    let desk = CommandDesk()
    let open = try response("running")
    let position = try #require(open.status?.positions.first)
    let two = try response("running") { status in
      let first = (status["positions"] as? [[String: Any]])?.first ?? [:]
      status["positions"] = [first, first.merging(["symbol": "NEXT"]) { $1 }]
    }
    let close = OperatorCommand.flattenSymbol(position.symbol)
    #expect(two.status?.positions.count == 2 && !desk.closeAllRests(sending: nil, two))
    #expect(desk.closeAllRests(sending: close, two))
    #expect(desk.closeAllRest(sending: close, two) == .waits(position.symbol))
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../tests/api/fixtures/command-accepted-v1.json").standardizedFileURL
    let accepted = try JSONDecoder().decode(CommandAcceptedV1.self, from: Data(contentsOf: url))
    desk.queued(close, accepted.command, maxAge: nil)
    #expect(desk.closeAllRests(sending: nil, two))
    func closing(_ step: String) throws -> StatusResponseV1 {
      try response("running") { status in
        let first = (status["positions"] as? [[String: Any]])?.first ?? [:]
        status["positions"] = [first, first.merging(["symbol": "NEXT"]) { $1 }]
        status["closes"] = [["symbol": position.symbol, "step": step, "sold_quantity": "0", "since": NSNull()]]
      }
    }
    #expect(try desk.closeAllRests(sending: nil, closing("selling")))
    #expect(try !desk.closeAllRests(sending: nil, closing("refused")))
    desk.read(try response("running") { status in
      status["recent_commands"] = [["command_id": accepted.command.commandId, "kind": "flatten",
        "requested_at": "2026-11-16T15:00:01.000Z", "processed_at": "2026-11-16T15:00:02.000Z", "outcome": "refused",
        "cause": NSNull(), "cause_codes": [Any]()] as [String: Any]]
    })
    #expect(desk.note(.command(close)) != nil)
    #expect(desk.closeAllRests(sending: nil, two), "the screen settles first")
  }

  @Test("With one position Close all stands only where the position's own close card cannot sell it")
  func closeAllStandsWithTwo() throws {
    let desk = CommandDesk()
    func open(_ count: Int, step: String? = nil) throws -> StatusResponseV1 {
      try response("running") { status in
        let first = (status["positions"] as? [[String: Any]])?.first ?? [:]
        status["positions"] = [first, first.merging(["symbol": "NEXT"]) { $1 }].prefix(count).map { $0 }
        if let step {
          status["closes"] = [["symbol": first["symbol"] ?? "", "step": step, "sold_quantity": "0", "since": NSNull()]]
        }
      }
    }
    #expect(try desk.closeAllStands(sending: nil, open(2), soldElsewhere: false))
    #expect(try !desk.closeAllStands(sending: nil, open(1), soldElsewhere: false))
    #expect(try !desk.closeAllStands(sending: nil, open(1, step: "selling"), soldElsewhere: false))
    #expect(try desk.closeAllStands(sending: nil, open(1, step: "refused"), soldElsewhere: false), "a stuck close")
    #expect(try desk.closeAllStands(sending: nil, open(1), soldElsewhere: true), "the hand-sale answer stands there")
    #expect(try desk.closeAllStands(sending: .emergency, open(1), soldElsewhere: false), "its own press keeps it")
    desk.finish(.command(.flattenSymbol("SOLD")))
    #expect(try desk.closeAllStands(sending: nil, open(1), soldElsewhere: false), "nothing moves while SOLD shows done")
  }

  @Test("What went wrong stays under its card until the next press")
  func notes() {
    let desk = CommandDesk()
    let press = CommandPress.command(.entryStop(on: true))
    desk.failed(press, "cause")
    #expect(desk.note(press) == "cause" && desk.note(.start) == nil)
    desk.pressed(press)
    #expect(desk.note(press) == nil)
    #expect(desk.keptNote(press) == "cause" && desk.keptNote(.start) == nil, "its room stays until the press ended")
    desk.failed(press, "another cause")
    #expect(desk.note(press) == "another cause" && desk.keptNote(press) == nil)
  }

  @Test("What went wrong is said by the place itself when the press's card is not among those it shows")
  func leftNotes() throws {
    let desk = CommandDesk()
    let pause = OperatorCommand.entryStop(on: true)
    desk.failed(.start, "start")
    let none = try desk.cards(response("stopped"), sending: nil, starting: false, canStart: false)
    #expect(none == .none)
    #expect(desk.notes(besides: none.presses(entries: pause, stop: .command(.stopBot))) == ["start"])
    #expect(desk.notes(besides: CommandDesk.Cards.start.presses(entries: pause, stop: .command(.stopBot))).isEmpty)
    desk.pressed(.command(pause))
    desk.failed(.command(pause), "pause")
    let both = CommandDesk.Cards.entriesAndStop
    #expect(desk.notes(besides: both.presses(entries: pause, stop: .command(.stopBot))).isEmpty)
    #expect(desk.notes(besides: both.presses(entries: .entryStop(on: false), stop: .command(.stopBot))) == ["pause"])
  }

  @Test("A note goes once the bot is as its press asked, by a current status only")
  func outdatedNotes() throws {
    let desk = CommandDesk()
    let pause = CommandPress.command(.entryStop(on: true))
    let stop = CommandPress.command(.stopBot)
    func status(paused: Bool, stale: Bool = false) throws -> StatusResponseV1 {
      try response("running", stale: stale) { $0["entry_stop"] = paused }
    }
    desk.failed(pause, "pause")
    desk.failed(stop, "stop")
    desk.read(try status(paused: false))
    desk.read(try status(paused: true, stale: true))
    #expect(desk.note(pause) == "pause")
    desk.read(try status(paused: true))
    #expect(desk.note(pause) == nil && desk.note(stop) == "stop")
    desk.read(try response("stopped"))
    #expect(desk.note(stop) == nil)
  }

  @Test("A Resume that failed keeps its note while the bot's own stop after refused stops is on")
  func resumeNoteWhileStopsAreRefused() throws {
    let desk = CommandDesk()
    let resume = CommandPress.command(.entryStop(on: false))
    desk.failed(resume, "resume")
    desk.read(try response("running") { status in
      status["entry_stop"] = false
      status["fences"] = [["kind": "stops-refused", "since": "2026-11-16T15:00:00.123Z", "text": "held"]]
    })
    #expect(desk.note(resume) == "resume")
    desk.read(try response("running") { $0["fences"] = [Any]() })
    #expect(desk.note(resume) == nil)
  }

  @Test("While the owner is asked the card says so, not that it waits for the bot")
  func asking() {
    let desk = CommandDesk()
    let press = CommandPress.command(.entryStop(on: false))
    desk.asking = press
    #expect(desk.phase(press, sending: true) == .loading)
    #expect(desk.line(press).key == ButtonText.confirming.key)
    #expect(desk.line(.start).key == ButtonText.waiting.key)
    desk.asking = nil
    #expect(desk.line(press).key == ButtonText.waiting.key)
    #expect(desk.phase(press, sending: false) == .ready)
  }

  @Test("A card tells its outcome only while it is on screen")
  func onScreen() {
    let desk = CommandDesk()
    desk.appeared(.start)
    desk.appeared(.start)
    desk.disappeared(.start)
    #expect(desk.shows(.start))
    desk.disappeared(.start)
    #expect(!desk.shows(.start))
  }

  @Test("A lost close found again after its position was sold is done at once, told by the next close card")
  func lostCloseFoundAgain() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../tests/api/fixtures/command-accepted-v1.json").standardizedFileURL
    let record = try JSONDecoder().decode(CommandAcceptedV1.self, from: Data(contentsOf: url)).command
    let open = try response("running")
    let symbol = try #require(open.status?.positions.first?.symbol)
    let close = OperatorCommand.flattenSymbol(symbol)
    let sold = try response("running") { status in
      let first = (status["positions"] as? [[String: Any]])?.first ?? [:]
      status["positions"] = [first.merging(["symbol": "NEXT"]) { $1 }]
      status["recent_commands"] = [["command_id": record.commandId, "kind": "flatten",
        "requested_at": "2026-11-16T15:00:01.000Z", "processed_at": "2026-11-16T15:00:02.000Z", "outcome": "done",
        "cause": NSNull(), "cause_codes": [Any]()] as [String: Any]]
    }
    let desk = CommandDesk()
    desk.appeared(.command(.flattenSymbol("NEXT")))
    #expect(!desk.queued(close, record, maxAge: nil, shown: open), "the bot has not answered yet")
    #expect(desk.close(of: symbol, sending: nil, open).phase == .loading)
    #expect(desk.queued(close, record, maxAge: nil, shown: sold))
    let card = desk.close(of: "NEXT", sending: nil, sold)
    #expect(card.symbol == symbol && card.phase == .done)
    #expect(desk.tells(record.commandId))
    let away = CommandDesk()
    #expect(away.queued(close, record, maxAge: nil, shown: sold))
    #expect(!away.tells(record.commandId), "no close card on screen: a notice says it")
  }

  @Test("An outcome no card tells is said once, by whichever model reads it; another bot's is never said")
  func outcomesAreSaidOnce() throws {
    let (id, bot) = ("c-1", URL(filePath: "/bot"))
    func status(_ kind: String, _ outcome: String) throws -> StatusV1? {
      try response("running") {
        $0["recent_commands"] = [["command_id": id, "kind": kind, "requested_at": "2026-11-16T15:00:01.000Z",
          "processed_at": "2026-11-16T15:00:02.000Z", "outcome": outcome, "cause": NSNull(),
          "cause_codes": [Any]()] as [String: Any]]
      }.status
    }
    let desk = CommandDesk()
    desk.use(bot)
    let paused = try status("entry-stop-on", "done")
    #expect(desk.outcomes(in: paused).isEmpty, "sent elsewhere")
    desk.awaits(id, .entryStop(on: true), title: "Pause")
    #expect(desk.outcomes(in: nil).isEmpty)
    desk.use(bot)
    #expect(desk.outcomes(in: paused).map(\.title) == ["Pause"], "the other layout joined the same bot")
    #expect(desk.outcomes(in: paused).isEmpty)
    desk.awaits(id, .stopBot, title: "Stop")
    #expect(try desk.outcomes(in: status("stop-bot", "done")).isEmpty, "the bot only took it")
    desk.awaits(id, .stopBot, title: "Stop")
    #expect(try desk.outcomes(in: status("stop-bot", "refused")).map(\.title) == ["Stop"])
    desk.awaits(id, .entryStop(on: true), title: "Pause")
    desk.use(URL(filePath: "/other"))
    #expect(desk.outcomes(in: paused).isEmpty)
  }
}
<<<<<<< HEAD
=======

extension CommandDeskTests {
  @Test("A close card says that it sells only once no stop is left at the broker", arguments: [
    ("running", "cancelling_stop", "verified", true), ("running", "cancelling_stop", "unknown", true),
    ("running", "cancelling_stop", "missing", false), ("running", "cancelling_stop", "pending", true),
    ("running", "cancelling_stop", "watched", false), ("running", "selling", "missing", false),
    ("stopping", "cancelling_stop", "watched", false), ("stopping", "cancelling_stop", "missing", false),
    ("stale", "cancelling_stop", "watched", false), ("stale", "cancelling_stop", "missing", false),
  ])
  func stopComesOffFirst(bot: String, step: String, stop: String, first: Bool) throws {
    let stale = bot == "stale"
    // As the apps keep it: a watched stop reads as missing unless the bot runs and writes.
    let answer = try response(stale ? "running" : bot, stale: stale) { status in
      guard var position = (status["positions"] as? [[String: Any]])?.first else { return }
      position["stop"] = (position["stop"] as? [String: Any])?.merging(["state": stop]) { _, new in new }
      status["positions"] = [position]
      status["closes"] = [["symbol": position["symbol"] ?? "", "step": step, "sold_quantity": "0", "since": NSNull()]]
    }.shown
    let symbol = try #require(answer.status?.positions.first?.symbol)
    let line = first ? CommandCardText.stopFirst : CommandCardText.selling
    #expect(CommandDesk().close(of: symbol, sending: nil, answer).line.key == line.key)
  }
}
>>>>>>> origin/main
