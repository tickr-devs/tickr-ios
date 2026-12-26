import Foundation
import Testing
@testable import TickrKit

@Suite("How far the last status can be trusted now")
struct StatusAgeTests {
  private func response(stale: Bool, operatorStopped: Bool = false) throws -> StatusResponseV1 {
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("status-response-v1.stale.json"))
      as? [String: Any])
    object["stale"] = stale
    if operatorStopped {
      var status = try #require(object["status"] as? [String: Any])
      status["bot_state"] = "stopped"
      object["status"] = status
      object["schedule"] = NSNull()
      object["schedule_cause"] = "stopped"
      object["schedule_cause_codes"] = [["code": ProseReason.operatorStopped.rawValue, "params": [String: String]()]]
    }
    return try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: object))
  }

  @Test("A fresh status stands; without one there is no age")
  func current() throws {
    let age = try StatusAge.of(response(stale: false), readFailed: false, offBySchedule: false)
    #expect(age == .current)
    #expect(age?.writtenAt == nil && age?.warns == false)
    #expect(try age?.words(today: WireDate("2026-12-24")) == nil)
    #expect(StatusAge.of(nil, readFailed: true, offBySchedule: false) == nil)
  }

  @Test("A silent bot and a failed read warn")
  func silent() throws {
    let stale = try response(stale: true)
    let written = try #require(stale.status).writtenAt.date
    #expect(StatusAge.of(stale, readFailed: false, offBySchedule: false) == .silent(written))
    #expect(try StatusAge.of(response(stale: false), readFailed: true, offBySchedule: false) == .silent(written))
    #expect(StatusAge.silent(written).warns)
  }

  @Test("Off by its schedule, or stopped with no run due since: old, and nothing to warn about")
  func resting() throws {
    let stale = try response(stale: true)
    let written = try #require(stale.status).writtenAt.date
    #expect(StatusAge.of(stale, readFailed: false, offBySchedule: true) == .resting(written))
    let stopped = try response(stale: true, operatorStopped: true)
    #expect(StatusAge.of(stopped, readFailed: false, offBySchedule: false) == .resting(written))
    #expect(!StatusAge.resting(written).warns && StatusAge.resting(written).writtenAt == written)
  }

  @Test("The time says its day too when it was not written today")
  func words() throws {
    let written = try #require(try response(stale: true).status).writtenAt.date
    let day = WireDate(newYorkDateOf: written)
    let time = ClockText.seconds(written)
    let sameDay = try #require(StatusAge.silent(written).words(today: day))
    #expect(String(localized: sameDay) == String(localized: L10n.statusWrittenAt(time)))
    let later = try #require(StatusAge.resting(written).words(today: WireDate("2027-01-04")))
    #expect(String(localized: later) == String(localized: L10n.statusWrittenOn(WireDate.dayText(written), time)))
  }
}
