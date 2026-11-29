import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// Answers GET with `read` and PUT with `write` (or drops the connection), keeping what was asked.
private final class AlertsAnswers: APITransport {
  private let asked = Mutex<[URLRequest]>([])
  private let read: (Int, Data)
  private let write: (Int, Data)?

  init(read: (Int, Data), write: (Int, Data)?) {
    self.read = read
    self.write = write
  }

  var requests: [URLRequest] { asked.withLock { $0 } }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    asked.withLock { $0.append(request) }
    let answer: (Int, Data)
    if request.httpMethod == APIClient.put {
      guard let write else { throw URLError(.networkConnectionLost) }
      answer = write
    } else {
      answer = read
    }
    let url = try #require(request.url)
    let response = try #require(HTTPURLResponse(url: url, statusCode: answer.0, httpVersion: nil, headerFields: nil))
    return (answer.1, response)
  }
}

/// The notification settings (backlog T14): which kinds the owner can switch, which columns are a
/// choice, and a change sent once whose answer, or the bot's state after a refusal, is shown.
@MainActor
@Suite struct AlertRoutingTests {
  private func alerts() throws -> AlertsV1 {
    try Wire.decoder().decode(AlertsV1.self, from: fixture("alerts-v1.json"))
  }

  private func client(_ transport: AlertsAnswers) throws -> APIClient {
    APIClient(baseURL: try #require(URL(string: "http://127.0.0.1:8766")), transport: transport)
  }

  /// The fixture with one cell changed, as the bot would answer it.
  private func answer(kind: String, channel: AlertChannel, on: Bool) throws -> Data {
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("alerts-v1.json")) as? [String: Any])
    var kinds = try #require(object["kinds"] as? [[String: Any]])
    let index = try #require(kinds.firstIndex { $0["kind"] as? String == kind })
    var routes = try #require(kinds[index]["channels"] as? [String: Bool])
    routes[channel.rawValue] = on
    kinds[index]["channels"] = routes
    object["kinds"] = kinds
    return try JSONSerialization.data(withJSONObject: object)
  }

  private func refusal() throws -> Data {
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("error-v1.json")) as? [String: Any])
    object["error"] = "conflict"
    object["cause"] = "locked-kind: unprotected-position"
    object["cause_codes"] = [Any]()
    return try JSONSerialization.data(withJSONObject: object)
  }

  @Test func lockedKindsAreApartAndTheRestGroupedInOrder() throws {
    let alerts = try alerts()
    let allLocked = alerts.lockedKinds.allSatisfy { $0.locked }
    #expect(allLocked)
    let switchable = alerts.switchableGroups.reduce(0) { $0 + $1.kinds.count }
    #expect(alerts.lockedKinds.count + switchable == alerts.kinds.count)
    let groups = alerts.switchableGroups.map { $0.group }
    let ordered = AlertsV1.groupOrder.filter { groups.contains($0) }
    #expect(groups == ordered)
    for section in alerts.switchableGroups {
      let fits = section.kinds.allSatisfy { !$0.locked && $0.group == section.group }
      #expect(fits)
    }
  }

  @Test func aChannelNotBuiltIsNoChoice() throws {
    // The bot now builds push; a channel it has not built yet (an older bot's push) is no choice.
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("alerts-v1.json")) as? [String: Any])
    let channels = try #require(object["channels"] as? [[String: Any]])
    object["channels"] = channels.map { channel in
      var channel = channel
      if channel["channel"] as? String == "push" { channel["cause"] = "not-built" }
      return channel
    }
    let older = try Wire.decoder().decode(AlertsV1.self, from: try JSONSerialization.data(withJSONObject: object))
    #expect(older.channel(.push)?.cause == .notBuilt)
    #expect(!older.canChange(.push))
    #expect(older.channel(.telegram)?.configured == true)
    #expect(older.canChange(.telegram))
  }

  @Test func aChannelBuiltButNotConfiguredIsStillAChoice() throws {
    let alerts = try alerts()
    #expect(alerts.channel(.push)?.configured == false)
    #expect(alerts.channel(.push)?.cause == .notConfigured)
    #expect(alerts.canChange(.push))
  }

  @Test func theColumnsAreTheChannelsTheBotAnswers() throws {
    let alerts = try alerts()
    #expect(alerts.columns == alerts.channels.map(\.channel))
    // A bot that retires a channel loses its column, never shows a stale one.
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("alerts-v1.json")) as? [String: Any])
    let channels = try #require(object["channels"] as? [[String: Any]])
    object["channels"] = channels.filter { $0["channel"] as? String != "telegram" }
    let fewer = try Wire.decoder().decode(AlertsV1.self, from: try JSONSerialization.data(withJSONObject: object))
    #expect(!fewer.columns.contains(.telegram))
    #expect(fewer.columns.count == alerts.columns.count - 1)
  }

  @Test func everyKindHasWordsAndAnUnknownOneNoCode() throws {
    for kind in try alerts().kinds {
      #expect(AlertKindCode(rawValue: kind.kind) != nil, "\(kind.kind)")
    }
    #expect(String(localized: AlertText.kind("never-sent")) == String(localized: AlertText.otherAlert))
  }

  @Test func aChangeIsSentOnceAndItsAnswerShown() async throws {
    let kind = try #require(try alerts().kinds.first { !$0.locked })
    let transport = AlertsAnswers(
      read: (200, try fixture("alerts-v1.json")),
      write: (200, try answer(kind: kind.kind, channel: .telegram, on: !kind.channels.telegram)))
    let routing = AlertRouting()
    await routing.refresh(try client(transport))
    await routing.set(AlertCell(kind: kind.kind, channel: .telegram), on: !kind.channels.telegram, client: try client(transport))
    let puts = transport.requests.filter { $0.httpMethod == APIClient.put }
    #expect(puts.count == 1)
    #expect(puts.first?.url?.path == APIClient.alertRoutingPath)
    let body = try #require(puts.first?.httpBody)
    let sent = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
    #expect(sent["kind"] as? String == kind.kind)
    #expect(sent["channel"] as? String == "telegram")
    #expect(sent["on"] as? Bool == !kind.channels.telegram)
    let shown = try #require(routing.alerts?.kinds.first { $0.kind == kind.kind })
    #expect(routing.isOn(shown, .telegram) == !kind.channels.telegram)
    #expect(routing.pending.isEmpty && routing.changeError == nil)
  }

  @Test func aRefusalShowsWhyAndTheBotsStateAgain() async throws {
    let kind = try #require(try alerts().kinds.first { !$0.locked })
    let transport = AlertsAnswers(read: (200, try fixture("alerts-v1.json")), write: (409, try refusal()))
    let routing = AlertRouting()
    await routing.set(AlertCell(kind: kind.kind, channel: .telegram), on: !kind.channels.telegram, client: try client(transport))
    let error = try #require(routing.changeError)
    #expect(!error.contains("409") && !error.contains("conflict"))
    let shown = try #require(routing.alerts?.kinds.first { $0.kind == kind.kind })
    #expect(routing.isOn(shown, .telegram) == kind.channels.telegram)
    #expect(transport.requests.filter { $0.httpMethod == APIClient.put }.count == 1)
  }

  @Test func aLostAnswerIsNeverSentAgainOnlyReadAgain() async throws {
    let transport = AlertsAnswers(read: (200, try fixture("alerts-v1.json")), write: nil)
    let routing = AlertRouting()
    await routing.set(AlertCell(kind: "daily-ceiling-reached", channel: .telegram), on: false, client: try client(transport))
    #expect(routing.changeError != nil)
    #expect(transport.requests.filter { $0.httpMethod == APIClient.put }.count == 1)
    #expect(routing.alerts != nil)
  }

  @Test func oneChangeAtATime() async throws {
    let kinds = try alerts().kinds.filter { !$0.locked }
    let first = try #require(kinds.first)
    let second = try #require(kinds.dropFirst().first)
    let transport = AlertsAnswers(
      read: (200, try fixture("alerts-v1.json")),
      write: (200, try answer(kind: first.kind, channel: .telegram, on: !first.channels.telegram)))
    let routing = AlertRouting()
    let client = try client(transport)
    async let one: Void = routing.set(
      AlertCell(kind: first.kind, channel: .telegram), on: !first.channels.telegram, client: client)
    async let two: Void = routing.set(
      AlertCell(kind: second.kind, channel: .telegram), on: !second.channels.telegram, client: client)
    _ = await (one, two)
    #expect(transport.requests.filter { $0.httpMethod == APIClient.put }.count == 1)
    #expect(routing.pending.isEmpty)
  }

  @Test func aGroupIsSentAsOneArrayAndCountsShowIt() async throws {
    let alerts = try alerts()
    let section = try #require(alerts.switchableGroups.first { $0.kinds.count > 1 })
    let cells = section.kinds.map { AlertCell(kind: $0.kind, channel: .telegram) }
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("alerts-v1.json")) as? [String: Any])
    var kinds = try #require(object["kinds"] as? [[String: Any]])
    for index in kinds.indices where cells.contains(where: { $0.kind == kinds[index]["kind"] as? String }) {
      var routes = try #require(kinds[index]["channels"] as? [String: Bool])
      routes["telegram"] = true
      kinds[index]["channels"] = routes
    }
    object["kinds"] = kinds
    let transport = AlertsAnswers(
      read: (200, try fixture("alerts-v1.json")), write: (200, try JSONSerialization.data(withJSONObject: object)))
    let routing = AlertRouting()
    await routing.refresh(try client(transport))
    await routing.set(all: cells, on: true, client: try client(transport))
    let puts = transport.requests.filter { $0.httpMethod == APIClient.put }
    #expect(puts.count == 1)
    let body = try #require(puts.first?.httpBody)
    let sent = try #require(try JSONSerialization.jsonObject(with: body) as? [[String: Any]])
    #expect(sent.map { $0["kind"] as? String } == cells.map(\.kind))
    #expect(sent.allSatisfy { $0["channel"] as? String == "telegram" && $0["on"] as? Bool == true })
    let shown = try #require(routing.alerts?.kinds.filter { kind in cells.contains { $0.kind == kind.kind } })
    #expect(routing.onCount(shown, .telegram) == cells.count)
    #expect(routing.pending.isEmpty && routing.changeError == nil)
  }

  @Test func aRefusedGroupChangesNothingAndReadsAgain() async throws {
    let section = try #require(try alerts().switchableGroups.first)
    let cells = section.kinds.map { AlertCell(kind: $0.kind, channel: .push) }
    let before = section.kinds.filter(\.channels.push).count
    let transport = AlertsAnswers(read: (200, try fixture("alerts-v1.json")), write: (409, try refusal()))
    let routing = AlertRouting()
    await routing.set(all: cells, on: before != cells.count, client: try client(transport))
    #expect(routing.changeError != nil)
    #expect(transport.requests.filter { $0.httpMethod == APIClient.put }.count == 1)
    let shown = try #require(routing.alerts?.kinds.filter { kind in cells.contains { $0.kind == kind.kind } })
    #expect(routing.onCount(shown, .push) == before)
    #expect(routing.pending.isEmpty)
  }

  @Test func clearingDropsEverything() async throws {
    let transport = AlertsAnswers(read: (200, try fixture("alerts-v1.json")), write: nil)
    let routing = AlertRouting()
    await routing.refresh(try client(transport))
    #expect(routing.alerts != nil)
    routing.clear()
    #expect(routing.alerts == nil && routing.readError == nil && routing.pending.isEmpty)
  }
}
