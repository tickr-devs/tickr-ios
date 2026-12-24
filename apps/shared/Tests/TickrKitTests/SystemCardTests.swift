import Foundation
import Testing
@testable import TickrKit

/// The System card's judgement of each row (system-v1 fixtures), the same on both apps.
@Suite struct SystemCardTests {
  func system(_ name: String) throws -> SystemV1 {
    try Wire.decoder().decode(SystemV1.self, from: fixture(name))
  }

  @Test func everythingHealthyIsAllGood() throws {
    let system = try system("system-v1.json")
    #expect(SystemCard.all(system, silent: false) == [.good, .good, .good])
    #expect(SystemCard.needingALook(system, silent: false) == 0)
    #expect(system.training?.fraction == Double(130) / Double(209))
  }

  @Test func problemsAreCountedAndOnlyAStartRefusalIsDanger() throws {
    let system = try system("system-v1.attention.json")
    // Link stale while running, today's check failed and blocks the start, no training job.
    #expect(SystemCard.all(system, silent: false) == [.attention, .danger, .idle])
    #expect(SystemCard.needingALook(system, silent: false) == 2)
    #expect(system.morningCheck?.failedCheck?.name == PreflightCheckName.token.rawValue)
  }

  @Test func anUnknownLinkNeedsALook() throws {
    let system = try system("system-v1.server.json")
    #expect(system.hostCauseCodes.map(\.code) == ["no_host_services"])
    #expect(SystemCard.all(system, silent: false) == [.unknown, .idle, .idle])
    // No morning check recorded: it has not run yet, unlike one that cannot be read.
    #expect(SystemCard.notRunYet(system))
    #expect(SystemCard.notRunYet(try self.system("system-v1.json")) == false)
    #expect(SystemCard.needingALook(system, silent: false) == 1)
  }

  @Test("The link of a bot that is silent when it should answer is unknown, so not all is good",
    arguments: ["running", "stopping", "stopped"])
  func silentBot(state: String) throws {
    let system = try old(state)
    #expect(SystemCard.link(system, silent: true) == .unknown)
    #expect(SystemCard.needingALook(system, silent: true) == 1)
  }

  @Test("An old read is expected of a bot that rests, whatever its last status said", arguments: ["running", "stopped"])
  func restingBot(state: String) throws {
    let system = try old(state)
    #expect(SystemCard.link(system, silent: false) == .idle)
    #expect(SystemCard.needingALook(system, silent: false) == 0)
  }

  /// The healthy fixture with an old status of a bot in `state`.
  private func old(_ state: String) throws -> SystemV1 {
    let text = try #require(String(data: fixture("system-v1.json"), encoding: .utf8))
    var document = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    document["status_stale"] = true
    document["bot_state"] = state
    return try Wire.decoder().decode(SystemV1.self, from: JSONSerialization.data(withJSONObject: document))
  }

  @Test(arguments: [(59, SystemCard.Age.seconds(59)), (60, .minutes(1)), (3599, .minutes(59)), (7200, .hours(2))])
  func agesInWholeUnits(seconds: Int, age: SystemCard.Age) {
    let now = Date(timeIntervalSince1970: 0)
    #expect(SystemCard.Age(since: now.addingTimeInterval(-Double(seconds)), now: now) == age)
  }
}
