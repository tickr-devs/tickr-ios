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
      run: BotRun.make(response: response, staleSeconds: staleSeconds, runStartedAt: nil, now: later), now: later)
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

  @Test("The schedule unknown for another cause than the operator's stop: the alarm")
  func scheduleUnknown() throws {
    let response = try Self.response(Self.operatorStopped, cause: "calendar_unreadable")
    #expect(!response.restsStopped)
    #expect(Self.headline(response).severity == .alarm)
  }
}
