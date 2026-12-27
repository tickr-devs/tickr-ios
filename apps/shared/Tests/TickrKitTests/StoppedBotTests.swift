import Foundation
import Testing
@testable import TickrKit

/// A stopped bot writes "stopped" once and goes quiet, so its old status is no alarm; a bot that
/// went quiet without saying so, or did not start again when due, is.
@Suite("A stopped bot is not a silent one")
struct StoppedBotTests {
  static let operatorStopped = "status-response-v1.operator-stopped.json"
  static let leftOpen = "status-response-v1.stopped-left-open.json"
  /// A time after every fixture's status.
  static let later = Date(timeIntervalSince1970: 1_794_844_800)
  static let staleSeconds: TimeInterval = 15

  /// The fixture with its bot state, its run's start, its schedule's cause and its positions
  /// changed as a test needs.
  static func response(
    _ name: String, state: String = "stopped", runStartedAt: String? = nil, cause: String? = nil, flat: Bool = false
  ) throws -> StatusResponseV1 {
    var json = try #require(try JSONSerialization.jsonObject(with: fixture(name)) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    status["bot_state"] = state
    if flat {
      status["position"] = NSNull()
      status["positions"] = [Any]()
      status["working_entries"] = [Any]()
    }
    json["status"] = status
    if let runStartedAt {
      var schedule = try #require(json["schedule"] as? [String: Any])
      schedule["run_started_at"] = runStartedAt
      json["schedule"] = schedule
    }
    if let cause { json["schedule_cause_codes"] = [["code": cause, "params": [String: String]()] as [String: Any]] }
    return try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: json))
  }

  static func headline(_ response: StatusResponseV1) -> Headline {
    Headline.make(response: response, readFailed: false,
      run: BotRun.make(response: response, staleSeconds: staleSeconds, now: later), now: later)
  }

  @Test("The operator's stop, with positions left open or none: its own words, never the alarm",
    arguments: [operatorStopped, leftOpen], [false, true])
  func stopped(name: String, flat: Bool) throws {
    let response = try Self.response(name, flat: flat)
    #expect(response.stale)
    #expect(response.restsStopped)
    #expect(!response.silent)
    let headline = Self.headline(response)
    #expect(headline.severity == .attention)
    #expect(headline.text == response.status?.entryBlock.map(ApiText.entryBlock))
    #expect(headline.pulse != .stale)
  }

  @Test("A resting button names what holds the command: the link, the silence or the stop")
  func commandRest() throws {
    let stopped = try Self.response(Self.operatorStopped)
    let silent = try Self.response(Self.operatorStopped, state: "running")
    let fresh = try Wire.decoder().decode(StatusResponseV1.self, from: fixture("status-response-v1.json"))
    #expect(CommandRest.link(nil, failed: false, offBySchedule: false) == .noLink)
    #expect(CommandRest.link(silent, failed: true, offBySchedule: false) == .noLink)
    #expect(CommandRest.link(silent, failed: false, offBySchedule: false) == .silent)
    #expect(CommandRest.link(silent, failed: false, offBySchedule: true) == .stopped)
    #expect(CommandRest.link(stopped, failed: false, offBySchedule: false) == .stopped)
    #expect(!fresh.stale && CommandRest.link(fresh, failed: false, offBySchedule: false) == nil)
  }

  @Test("Only a bot nobody hears cuts its commands off; one that is busy or a past day does not")
  func cutOff() {
    let off: [CommandRest] = [.noLink, .silent, .stopped]
    let busy: [CommandRest] = [.pastDay, .stopping, .closing, .waits("ABCD")]
    #expect(off.allSatisfy(\.cutOff) && !busy.contains(where: \.cutOff))
  }

  @Test("A bot that went quiet while running keeps the alarm", arguments: [operatorStopped, leftOpen], [false, true])
  func wentSilent(name: String, flat: Bool) throws {
    let response = try Self.response(name, state: "running", flat: flat)
    #expect(response.silent)
    #expect(Self.headline(response).severity == .alarm)
  }

  @Test("A stop still under way when the status went old keeps the alarm")
  func hungWhileStopping() throws {
    let response = try Self.response(Self.leftOpen, state: "stopping")
    #expect(response.silent)
    #expect(Self.headline(response).severity == .alarm)
  }

  @Test("Stopped before a run that should have started since: the alarm", arguments: [false, true])
  func didNotStart(flat: Bool) throws {
    let response = try Self.response(Self.leftOpen, runStartedAt: "2026-11-16T15:30:00.000Z", flat: flat)
    #expect(!response.restsStopped)
    #expect(response.silent)
    #expect(Self.headline(response).severity == .alarm)
  }

  @Test("Whether the silence is one to look at follows the run, not the last word",
    arguments: [("stopped", true, true), ("running", true, true), ("running", false, false)])
  func silentWhenItShouldAnswer(state: String, runDue: Bool, unexpected: Bool) throws {
    let response = try Self.response(Self.leftOpen, state: state, runStartedAt: "2026-11-16T15:30:00.000Z", flat: true)
    let start = try #require(response.schedule?.runStartedAt?.date)
    let run: BotRun = runDue ? .silent(start: start) : .off(start: start, end: Self.later, weekend: false)
    #expect(response.silent)
    #expect(response.silentUnexpectedly(run: run) == unexpected)
    #expect(response.silentUnexpectedly(run: nil))
  }

  /// The status written at `written` with a position open, read between two runs, at `served`: the
  /// latest run was due Tuesday Nov 17 at 04:00 in New York, the next one Wednesday. `lastDay` is
  /// the day the bot names until Wednesday 04:00 (tickr-bot 1a63b22b, tests/api/test_schedule.py,
  /// `test_before_the_start_and_at_the_close_the_bot_is_off`: a minute before a start it is still
  /// the trading day before).
  static func betweenRuns(
    written: String, served: String = "2026-11-18T02:00:00.000Z", lastDay: String = "2026-11-17"
  ) throws -> StatusResponseV1 {
    var json = try #require(try JSONSerialization.jsonObject(with: fixture(leftOpen)) as? [String: Any])
    json["served_at"] = served
    var status = try #require(json["status"] as? [String: Any])
    status["written_at"] = written
    json["status"] = status
    var schedule = try #require(json["schedule"] as? [String: Any])
    schedule["expected_running"] = false
    schedule["run_ends_at"] = NSNull()
    schedule["run_started_at"] = NSNull()
    schedule["next_start_at"] = "2026-11-18T09:00:00.000Z"
    schedule["next_end_at"] = "2026-11-19T01:00:00.000Z"
    schedule["last_trading_day"] = lastDay
    json["schedule"] = schedule
    return try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: json))
  }

  @Test("Between runs, stopped during or after the latest one: no alarm",
    arguments: ["2026-11-17T15:00:00.000Z", "2026-11-18T01:00:00.000Z"])
  func stoppedSinceLatestRun(written: String) throws {
    let response = try Self.betweenRuns(written: written)
    #expect(response.restsStopped)
    #expect(Self.headline(response).pulse != .stale)
  }

  @Test("Stopped at the run's end, read at 02:00 in New York before the next day's run: no alarm")
  func nightBeforeTheNextRun() throws {
    let response = try Self.betweenRuns(written: "2026-11-18T01:00:00.000Z", served: "2026-11-18T07:00:00.000Z")
    #expect(response.restsStopped)
    #expect(!response.silent)
  }

  @Test("A schedule that names the coming run's day as the latest one contradicts itself: the alarm")
  func contradictingSchedule() throws {
    let response = try Self.betweenRuns(
      written: "2026-11-18T01:00:00.000Z", served: "2026-11-18T07:00:00.000Z", lastDay: "2026-11-18")
    #expect(!response.restsStopped)
    #expect(Self.headline(response).severity == .alarm)
  }

  @Test("Between runs, stopped before the latest one, which never started: the alarm",
    arguments: ["2026-11-17T01:00:00.000Z", "2026-11-17T08:59:59.000Z"])
  func missedLatestRun(written: String) throws {
    let response = try Self.betweenRuns(written: written)
    #expect(!response.restsStopped)
    #expect(response.silent)
    #expect(Self.headline(response).severity == .alarm)
    #expect(Self.headline(response).pulse == .stale)
  }

  @Test("The schedule unknown for another cause than the operator's stop: the alarm")
  func scheduleUnknown() throws {
    let response = try Self.response(Self.operatorStopped, cause: "calendar_unreadable")
    #expect(!response.restsStopped)
    #expect(Self.headline(response).severity == .alarm)
  }
}
