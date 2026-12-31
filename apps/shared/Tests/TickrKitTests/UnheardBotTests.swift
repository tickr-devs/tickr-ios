import Foundation
import Testing
@testable import TickrKit

@Suite("When the bot's last told state is not known to hold")
struct UnheardBotTests {
  private func response(
    stale: Bool, state: String, _ change: (inout [String: Any]) -> Void = { _ in }
  ) throws -> StatusResponseV1 {
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("status-response-v1.stale.json"))
      as? [String: Any])
    var status = try #require(object["status"] as? [String: Any])
    status["bot_state"] = state
    object["status"] = status
    object["stale"] = stale
    change(&object)
    return try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: object))
  }

  @Test("A running bot is heard only by a fresh status that the newest read brought")
  func running() throws {
    #expect(try !response(stale: false, state: "running").unheard(readFailed: false))
    #expect(try response(stale: true, state: "running").unheard(readFailed: false))
    #expect(try response(stale: false, state: "running").unheard(readFailed: true))
  }

  @Test("A bot that said it stopped stays stopped without a connection")
  func stopped() throws {
    #expect(try !response(stale: false, state: "stopped").unheard(readFailed: true))
  }

  @Test("A bot stopped by the operator rests however old its status is", arguments: [false, true])
  func stoppedWithNoRunDue(readFailed: Bool) throws {
    let codes = [["code": ProseReason.operatorStopped.rawValue, "params": [String: String]()]]
    let resting = try response(stale: true, state: "stopped") {
      $0["schedule"] = NSNull()
      $0["schedule_cause"] = "stopped"
      $0["schedule_cause_codes"] = codes
    }
    #expect(!resting.unheard(readFailed: readFailed))
  }

  @Test("A bot that stopped before a run it should have started is unheard")
  func stoppedBeforeADueRun() throws {
    let due = try response(stale: true, state: "stopped") {
      $0["schedule"] = NSNull()
      $0["schedule_cause"] = "unknown"
      $0["schedule_cause_codes"] = [[String: Any]]()
    }
    #expect(due.unheard(readFailed: false))
  }

  /// Whether a run was due since the bot said it stopped is told by its schedule: unknown after the
  /// operator's stop, unknown for another reason else.
  private func stopped(stale: Bool, byOperator: Bool) throws -> StatusResponseV1 {
    let codes = [["code": ProseReason.operatorStopped.rawValue, "params": [String: String]()]]
    return try response(stale: stale, state: "stopped") {
      $0["schedule"] = NSNull()
      $0["schedule_cause"] = "stopped"
      $0["schedule_cause_codes"] = byOperator ? codes : []
    }
  }

  @Test("A running bot: current, silent, or lost with the connection; at rest off its schedule")
  func hearingRunning() throws {
    let fresh = try response(stale: false, state: "running")
    let stale = try response(stale: true, state: "running")
    #expect(fresh.hearing(readFailed: false, offBySchedule: false) == .current)
    #expect(fresh.hearing(readFailed: true, offBySchedule: false) == .linkLost)
    #expect(stale.hearing(readFailed: false, offBySchedule: false) == .silent)
    #expect(stale.hearing(readFailed: true, offBySchedule: false) == .silent)
    #expect(stale.hearing(readFailed: false, offBySchedule: true) == .resting)
  }

  @Test("A stopped bot rests when the connection drops; with its schedule unknown the link is lost")
  func hearingStopped() throws {
    #expect(try stopped(stale: false, byOperator: true).hearing(readFailed: false, offBySchedule: false) == .current)
    #expect(try stopped(stale: false, byOperator: true).hearing(readFailed: true, offBySchedule: false) == .resting)
    #expect(try stopped(stale: true, byOperator: true).hearing(readFailed: false, offBySchedule: false) == .resting)
    #expect(try stopped(stale: false, byOperator: false).hearing(readFailed: true, offBySchedule: false) == .linkLost)
  }

  @Test("The last comparison holds for a heard bot and one at rest, with a failed read too; never for a silent one")
  func lastCheckHolds() throws {
    let holds = { (stale: Bool, failed: Bool, off: Bool) in
      try response(stale: stale, state: "running").hearing(readFailed: failed, offBySchedule: off).holdsLastCheck
    }
    #expect(try holds(false, false, false))
    #expect(try holds(true, false, true) && holds(true, true, true))
    #expect(try !holds(false, true, false) && !holds(true, false, false) && !holds(true, true, false))
    #expect(try stopped(stale: true, byOperator: true).hearing(readFailed: true, offBySchedule: false).holdsLastCheck)
  }

  @Test("The age of the last broker read is judged only while the bot should be reading and is heard of")
  func readsJudged() {
    #expect(BotHearing.current.judgesReads && BotHearing.silent.judgesReads)
    #expect(!BotHearing.resting.judgesReads && !BotHearing.linkLost.judgesReads)
  }

  @Test("An answer without a status leaves nothing to hold on to")
  func noStatus() throws {
    let empty = try response(stale: true, state: "running") { $0["status"] = NSNull() }
    #expect(empty.unheard(readFailed: false))
  }

  @Test("The jobs' own state is judged, whatever the status document last said")
  func jobs() throws {
    let running = try Wire.decoder().decode(JobsV1.self, from: fixture("jobs-v1.json"))
    #expect(running.botState == .running && !running.statusStale)
    let fresh = try response(stale: false, state: "running")
    let stopped = try response(stale: false, state: "stopped")
    #expect(!running.botUnheard(fresh, readFailed: false))
    #expect(running.botUnheard(stopped, readFailed: true))
    #expect(running.botUnheard(nil, readFailed: true))
    #expect(try running.botUnheard(response(stale: true, state: "running"), readFailed: false))
  }
}
