import FactoryTesting
import Foundation
import Synchronization
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

/// The Mac's owner check after a card's hold: only resuming entries and starting the bot, and
/// only while the bot trades live. In the app model suite, which runs one test at a time,
/// because the sends answer through `RouteProtocol`.
/// The reasons the owner was asked with, in order.
@MainActor final class OwnerAsks {
  var reasons: [String] = []
}

extension AppModelTests {
  /// The status fixture as the bot reports it in `environment`.
  static func status(environment: String) throws -> Data {
    let data = try Data(contentsOf: fixturesDir.appendingPathComponent("status-response-v1.json"))
    var response = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var status = try #require(response["status"] as? [String: Any])
    status["environment"] = environment
    response["status"] = status
    return try JSONSerialization.data(withJSONObject: response)
  }

  @Test("Only resuming entries and starting the bot ask the owner, and only while live")
  func ownerPolicy() {
    #expect(AppModel.needsOwner(.entryStop(on: false), live: true))
    #expect(AppModel.needsOwner(nil, live: true))
    #expect(!AppModel.needsOwner(.entryStop(on: false), live: false))
    #expect(!AppModel.needsOwner(nil, live: false))
    let lowering: [OperatorCommand] = [.entryStop(on: true), .cancelOwnOrders, .cancelEntry("ABCD"), .flatten,
      .flattenSymbol("ABCD"), .stopBot, .stopBotMode(.closeAndStop), .stopBotMode(.leaveOpen), .emergency,
      .soldByHand("ABCD"), .chooseAccount("handle")]
    for command in lowering {
      #expect(!AppModel.needsOwner(command, live: true), "\(command) lowers the risk; its hold confirms it")
      #expect(!AppModel.becameLive(command, before: false, now: true))
    }
    #expect(AppModel.becameLive(.entryStop(on: false), before: false, now: true))
    #expect(AppModel.becameLive(nil, before: false, now: true))
    #expect(!AppModel.becameLive(.entryStop(on: false), before: true, now: true))
    #expect(!AppModel.becameLive(nil, before: false, now: false))
  }

  @MainActor @Test("No status or an unknown environment counts as live; sandbox does not")
  func liveFailsSafe() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    #expect(model.tradesLive)
    for (name, live) in [("sandbox", false), ("production", true), ("moon", true)] {
      let body = try Self.status(environment: name)
      RouteProtocol.routes.withLock { $0.bodies["/status"] = body }
      await model.refreshStatus()
      #expect(model.tradesLive == live, "\(name)")
    }
  }

  @MainActor @Test("Live Resume asks after the hold and a declined check sends nothing; Pause asks nothing")
  func liveResumeAsksTheOwner() async throws {
    let body = try Self.status(environment: "production")
    let accepted = try Data(contentsOf: fixturesDir.appendingPathComponent("command-accepted-v1.json"))
    RouteProtocol.routes.withLock {
      $0.bodies["/status"] = body
      $0.bodies["/commands/entry-stop"] = accepted
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    let asked = OwnerAsks()
    MacOwner.protect(model, name: "Touch ID") { reason in
      asked.reasons.append(reason)
      return false
    }
    await model.refreshStatus()
    #expect(model.cardLine(String(localized: CommandCardText.resumeLine), for: .entryStop(on: false)).hasSuffix("Touch ID"))
    await model.send(.entryStop(on: false), title: "Resume entries")
    #expect(asked.reasons == ["Resume entries"])
    #expect(Self.sentCount() == 0)
    #expect(model.toast?.outcome == .refused)
    await model.send(.entryStop(on: true), title: "Pause entries")
    #expect(asked.reasons == ["Resume entries"])
    #expect(Self.sentCount() == 1)
  }

  @MainActor @Test("In paper, Resume and its card ask nothing")
  func paperResumeAsksNothing() async throws {
    let body = try Self.status(environment: "sandbox")
    let accepted = try Data(contentsOf: fixturesDir.appendingPathComponent("command-accepted-v1.json"))
    RouteProtocol.routes.withLock {
      $0.bodies["/status"] = body
      $0.bodies["/commands/entry-stop"] = accepted
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    let asked = OwnerAsks()
    MacOwner.protect(model, name: "Touch ID") { reason in
      asked.reasons.append(reason)
      return false
    }
    await model.refreshStatus()
    let line = String(localized: CommandCardText.resumeLine)
    #expect(model.cardLine(line, for: .entryStop(on: false)) == line)
    await model.send(.entryStop(on: false), title: "Resume entries")
    #expect(asked.reasons.isEmpty)
    #expect(Self.sentCount() == 1)
  }

  @MainActor @Test("A Resume pressed in paper is refused unasked when the re-read before the send says live")
  func resumeThatTurnedLiveIsRefused() async throws {
    let accepted = try Data(contentsOf: fixturesDir.appendingPathComponent("command-accepted-v1.json"))
    let paper = try Self.status(environment: "sandbox")
    let live = try Self.status(environment: "production")
    RouteProtocol.routes.withLock {
      $0.bodies["/status"] = paper
      $0.bodies["/commands/entry-stop"] = accepted
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    let asked = OwnerAsks()
    MacOwner.protect(model, name: "Touch ID") { reason in
      asked.reasons.append(reason)
      return true
    }
    await model.refreshStatus()
    #expect(!model.tradesLive)
    // The bot restarted into Production after the last poll: only the read before the send sees it.
    RouteProtocol.routes.withLock { $0.bodies["/status"] = live }
    await model.send(.entryStop(on: false), title: "Resume entries")
    #expect(asked.reasons.isEmpty)
    #expect(Self.sentCount() == 0)
    #expect(model.toast?.outcome == .refused)
    #expect(model.toast?.cause == String(localized: L10n.Bot.becameLive))
    // Pressed again, now in live, it asks the owner and goes out.
    await model.send(.entryStop(on: false), title: "Resume entries")
    #expect(asked.reasons == ["Resume entries"])
    #expect(Self.sentCount() == 1)
  }

  @MainActor @Test("A looser trading rule needs the device's own check: without one set nothing is confirmed")
  func looserRuleNeedsACheck() async {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    #expect(await model.rulesOwner.check("reason") != .confirmed)
    MacOwner.protect(model, name: "Touch ID") { _ in true }
    #expect(model.rulesOwner.look.name == "Touch ID")
  }

  @MainActor @Test("The iPad's check (`protect`) asks only for a live Resume or Start; what lowers the risk goes out unasked")
  func protectAsksOnlyForWhatLetsTheBotTrade() async throws {
    let live = try Self.status(environment: "production")
    RouteProtocol.routes.withLock { $0.bodies["/status"] = live }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    let asked = OwnerAsks()
    model.protect(name: "Face ID") { reason in
      asked.reasons.append(reason)
      return false
    }
    await model.refreshStatus()
    let check = try #require(model.ownerCheck)
    let unasked: [OperatorCommand] = [.entryStop(on: true), .stopBot, .stopBotMode(.closeAndStop), .flattenSymbol("ABCD"),
      .emergency, .chooseAccount("handle-a")]
    for command in unasked {
      #expect(await check(command, "unasked"), "\(command)")
    }
    #expect(asked.reasons.isEmpty)
    #expect(await !check(.entryStop(on: false), "Resume entries"))
    #expect(await !check(nil, "Start the bot"))
    #expect(asked.reasons == ["Resume entries", "Start the bot"])
    let paper = try Self.status(environment: "sandbox")
    RouteProtocol.routes.withLock { $0.bodies["/status"] = paper }
    await model.refreshStatus()
    #expect(await check(.entryStop(on: false), "paper"))
    #expect(asked.reasons.count == 2)
  }
}
