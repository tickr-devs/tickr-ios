import Foundation
import Testing
@testable import TickrKit

@Suite("Connection state: what the apps say about the link to the bot")
struct ConnectionStateTests {
  let now = Date(timeIntervalSince1970: 1_800_000_000)
  let host = "api.tickr.bot"
  let unreachable = ReadFailure(detail: "The bot's API did not answer: Could not connect to the server.")

  func response(_ name: String) throws -> StatusResponseV1 {
    try Wire.decoder().decode(StatusResponseV1.self, from: fixture(name))
  }

  /// The words for `state` at `now`, the reads having failed `tries` times since `since`.
  func message(
    _ state: ConnectionState, nextRead: Date? = nil, tries: Int = 0, since: Date? = nil, answered: Double? = nil,
    response: StatusResponseV1? = nil
  ) -> ConnectionMessage? {
    var reads = ReadFailures()
    reads.answered(seconds: answered)
    for _ in 0..<tries { reads.failed(unreachable, hadAnswer: true, at: since ?? now) }
    let facts = LinkFacts(reads: reads, nextRead: nextRead, host: host, device: .iPhone)
    return state.message(facts, response: response, now: now)
  }

  @Test("Commands rest once a command and the read after it both got no answer, until a read answers")
  func lostCommandRests() {
    var reads = ReadFailures()
    reads.failed(unreachable, hadAnswer: true, at: now)
    #expect(reads.shown == nil && !reads.restsCommands, "one failed read alone is a hiccup")
    reads.lostSend()
    #expect(reads.shown == nil && reads.restsCommands)
    reads.answered()
    #expect(!reads.restsCommands, "the link is back")
    reads.lostSend()
    #expect(!reads.restsCommands, "no read has failed since")
    reads.answered()
    reads.failed(unreachable, hadAnswer: true, at: now)
    #expect(!reads.restsCommands, "a read answered after the lost send: this one is a hiccup")
  }

  @Test("A link with no address is not configured, whatever was read")
  func notConfigured() throws {
    let state = ConnectionState.make(configured: false, response: try response("status-response-v1.json"),
      failure: unreachable, lastSuccess: now)
    #expect(state == .notConfigured)
    #expect(state.hasNoData)
    #expect(message(state)?.action == nil)
  }

  @Test("Before the first answer, and once connected, nothing is shown")
  func nothingShown() throws {
    #expect(message(ConnectionState.make(configured: true, response: nil, failure: nil, lastSuccess: nil)) == nil)
    let connected = ConnectionState.make(configured: true, response: try response("status-response-v1.json"),
      failure: nil, lastSuccess: now)
    #expect(connected == .connected)
    #expect(message(connected, answered: 0.2) == nil)
    #expect(!connected.isLastKnown)
  }

  @Test("An answer slower than 5 s is its own state, live, with its time and no countdown")
  func slowAnswer() throws {
    let card = try #require(message(.connected, nextRead: now.addingTimeInterval(3), answered: 9.8))
    #expect(card.kind == .slow && card.health == .warning)
    #expect(String(localized: card.title) == "Your bot’s server is slow")
    #expect(String(localized: card.line(now: now)) == "It answered in 9.8\u{00A0}s. Data may lag a little.")
    #expect(card.footer(now: now) == nil)
    #expect(card.chain(now: now).map(\.health) == [.ok, .warning, .ok, .unknown])
    // Tenths of a second, with one separator in every region.
    #expect(ConnectionMessage.seconds(9.84) == String(localized: L10n.connectionAnswerSeconds("9.8")))
  }

  @Test("Settings names the link: connecting at first, reconnecting while the app is at it, then lost")
  func linkAnswer() throws {
    #expect(LinkAnswer.of(answered: false, failed: false, message: nil) == .connecting)
    #expect(LinkAnswer.of(answered: true, failed: false, message: nil) == .connected)
    let failing = ConnectionState.make(configured: true, response: try response("status-response-v1.json"),
      failure: unreachable, lastSuccess: now)
    let first = message(failing, tries: 1)
    #expect(LinkAnswer.of(answered: true, failed: true, message: first) == .reconnecting)
    let quiet = message(failing, tries: 9, since: now.addingTimeInterval(-ReadFailures.quietAfterSeconds))
    #expect(LinkAnswer.of(answered: true, failed: true, message: quiet) == .unreachable)
    let slow = message(.connected, answered: ReadFailures.slowSeconds + 1)
    #expect(LinkAnswer.of(answered: true, failed: false, message: slow) == .connected)
  }

  @Test("A link failing for less than a minute reconnects, counting down to the app's next read")
  func reconnectingCountsDown() throws {
    let last = now.addingTimeInterval(-20)
    let state = ConnectionState.make(configured: true, response: try response("status-response-v1.json"),
      failure: unreachable, lastSuccess: last)
    #expect(state.isLastKnown)
    let card = try #require(message(state, nextRead: now.addingTimeInterval(4), tries: 2,
      since: now.addingTimeInterval(-10)))
    #expect(card.kind == .reconnecting && card.reconnectsItself)
    #expect(String(localized: card.word) == "Reconnecting")
    #expect(String(localized: card.title) == "Reconnecting to your bot")
    #expect(String(localized: card.line(now: now)) == "Your iPhone lost the connection. Next try in 4\u{00A0}s.")
    #expect(String(localized: try #require(card.footer(now: now)))
      == "Tries since \(ClockText.minutes(last)): 2 · next in 4\u{00A0}s")
    #expect(card.action == .tryNow)
    #expect(card.lastAnswer == last)
    #expect(String(localized: card.headerTitle) == "Connecting…")
    #expect(String(localized: try #require(card.headerLine)) == "showing \(ClockText.minutes(last))")
    #expect(String(localized: card.statusLine) == "Reconnecting…")
  }

  @Test("After a minute without an answer the server is not answering, and reads slow to one per 30 s")
  func notAnsweringSlowsDown() throws {
    let last = now.addingTimeInterval(-2_400)
    var reads = ReadFailures()
    reads.failed(unreachable, hadAnswer: true, at: now.addingTimeInterval(-90))
    reads.failed(unreachable, hadAnswer: true, at: now.addingTimeInterval(-87))
    #expect(reads.quiet(now: now))
    #expect(reads.pause(poll: 3, now: now) == ReadFailures.quietPollSeconds)
    #expect(reads.pause(poll: 3, now: now.addingTimeInterval(-60)) == 3, "within the first minute: the poll's pace")
    let facts = LinkFacts(reads: reads, nextRead: now.addingTimeInterval(30), host: host, device: .iPhone)
    let card = try #require(ConnectionState.stale(lastSuccess: last, failure: unreachable)
      .message(facts, response: try response("status-response-v1.json"), now: now))
    #expect(card.kind == .notAnswering && card.health == .failing)
    #expect(String(localized: card.title) == "Your bot’s server isn’t answering")
    #expect(String(localized: card.line(now: now))
      == "Since \(ClockText.minutes(last)) · 40\u{00A0}min. Trying every 30\u{00A0}s.")
    let chain = card.chain(now: now)
    #expect(chain.map(\.name) == ["This iPhone", host, "Bot", "Broker"])
    #expect(chain.map(\.health) == [.ok, .failing, .unknown, .unknown])
    #expect(chain[2].value == "Last seen \(ClockText.minutes(last))")
    #expect(String(localized: card.headerTitle) == "No connection")
    #expect(String(localized: try #require(card.headerLine)) == "since \(ClockText.minutes(last)) · Try now ›")
    #expect(String(localized: card.statusLine) == "No connection since \(ClockText.minutes(last))")
    #expect(!card.reconnectsItself)
  }

  @Test("A wait the bot asked for says when it ends, and Try now is hidden until then")
  func waitSaysWhen() throws {
    let failure = try #require(ReadFailure(APIError.limited(cause: "too many failed sign-in checks", retryAfter: 396),
      at: now))
    let until = now.addingTimeInterval(396)
    #expect(failure.cause == .wait(until: until))
    let card = try #require(message(.neverConnected(failure: failure), nextRead: now.addingTimeInterval(3)))
    #expect(card.kind == .wait && card.action == nil)
    #expect(String(localized: card.title) == "The server asked us to wait")
    #expect(String(localized: card.line(now: now))
      == "Too many tries from this network. Next try at \(ClockText.minutes(until)).")
    #expect(card.secondsLeft(now: now) == 396)
    #expect(String(localized: card.line(now: until)) == "The wait is over. Trying again now.")
    #expect(failure.pause(poll: 3, now: now) == 396)
  }

  @Test("A Retry-After longer than the bot's longest window is capped")
  func waitIsCapped() throws {
    let failure = try #require(ReadFailure(APIError.limited(cause: "x", retryAfter: 86_400), at: now))
    #expect(failure.cause == .wait(until: now.addingTimeInterval(TimeInterval(ReadFailure.longestWaitSeconds))))
  }

  @Test("No network and an ended sign-in show at once, each with its own words and action")
  func offlineAndSignedOut() throws {
    let offline = try #require(ReadFailure(APIError.offline("The Internet connection appears to be offline."), at: now))
    #expect(offline.cause == .offline)
    let offlineCard = try #require(message(.neverConnected(failure: offline)))
    #expect(String(localized: offlineCard.title) == "Your iPhone is offline")
    #expect(String(localized: offlineCard.line(now: now)) == "Check Wi-Fi or mobile data.")
    #expect(offlineCard.action == .tryNow)
    #expect(offlineCard.chain(now: now).first?.health == .failing)
    let ended = try #require(ReadFailure(BotSessionError.signInAgain, at: now))
    #expect(ended.cause == .signedOut)
    let endedCard = try #require(message(.neverConnected(failure: ended)))
    #expect(endedCard.action == .signIn)
    #expect(String(localized: endedCard.title) == "Signed out on this iPhone")
    #expect(String(localized: endedCard.line(now: now)) == "This doesn't stop the bot or change your positions.")
    // A 401 alone is no ended sign-in: the session renews the token before the next read.
    let refused = ReadFailure(APIError.refused(status: 401, error: "unauthorized", cause: "x"), at: now)
    #expect(refused?.cause == .noAnswer)
    var reads = ReadFailures()
    reads.failed(offline, hadAnswer: true)
    #expect(reads.shown == offline, "no network is no hiccup: it shows at once")
  }

  @Test("Trades are said safe only when the last answer showed every position protected, or none open")
  func safetyFromTheLastAnswer() throws {
    let current = try response("status-response-v1.json")
    let status = try #require(current.status)
    let card = try #require(message(.stale(lastSuccess: now, failure: unreachable), tries: 2, response: current))
    let protected = status.positions.allSatisfy { $0.stop.state.isProtected }
    #expect((card.safeLine != nil) == protected)
    #expect(card.safety == (protected ? .protected(positions: status.positions.count) : .unprotected))
    let never = try #require(message(.neverConnected(failure: unreachable)))
    #expect(never.safeLine == nil, "no answer, no claim")
  }

  @Test("The words never show an API code; the raw failure is kept for the technical details")
  func noApiCodes() throws {
    let failure = try #require(ReadFailure(APIError.refused(status: 503, error: "unavailable", cause: "restarting"),
      at: now))
    #expect(failure.cause == .noAnswer)
    #expect(failure.reason == "restarting")
    let card = try #require(message(.neverConnected(failure: failure), nextRead: now.addingTimeInterval(3), tries: 1))
    #expect(card.reason == "restarting")
    let words = [card.title, card.line(now: now), try #require(card.footer(now: now))].map { String(localized: $0) }
      + card.chain(now: now).map(\.value)
    #expect(!words.contains { $0.contains("503") || $0.contains("unavailable") })
    #expect(String(localized: try #require(card.footer(now: now))) == "Tries: 1 · next in 3\u{00A0}s")
  }

  @Test("A Try now that got no answer in its time is a failed try, with words and no code")
  func tryTimeout() {
    let failure = ReadFailure.tryTimedOut
    #expect(failure.cause == .noAnswer)
    #expect(failure.detail == "No answer in 10\u{00A0}s")
    var reads = ReadFailures()
    reads.failed(failure, hadAnswer: true, at: now)
    #expect(reads.inRow == 1 && reads.failingSince == now)
  }

  @Test("Countdowns read short at any length")
  func countdownText() {
    #expect(ConnectionCountdown.text(seconds: 45) == "45\u{00A0}s")
    #expect(ConnectionCountdown.text(seconds: 134) == "2\u{00A0}min 14\u{00A0}s")
    #expect(ConnectionCountdown.text(seconds: 3_900) == "1\u{00A0}h 5\u{00A0}min")
  }

  @Test("Only a link that never answered and is failing is never connected")
  func neverConnectedFlag() throws {
    #expect(!ConnectionState.connecting.isNeverConnected)
    #expect(!ConnectionState.connected.isNeverConnected)
    #expect(ConnectionState.neverConnected(failure: unreachable).isNeverConnected)
    #expect(!ConnectionState.stale(lastSuccess: now, failure: unreachable).isNeverConnected)
    let state = ConnectionState.make(configured: true, response: nil, failure: unreachable, lastSuccess: nil)
    #expect(state == .neverConnected(failure: unreachable))
    #expect(state.hasNoData && !state.isLastKnown)
  }

  @Test("The API answering without a bot status is its own state, its cause kept for the details")
  func noBotStatus() throws {
    let state = ConnectionState.make(configured: true, response: try response("status-response-v1.unavailable.json"),
      failure: nil, lastSuccess: now)
    guard case .noBotStatus(let cause) = state else {
      Issue.record("expected noBotStatus, got \(state)")
      return
    }
    #expect(state.hasNoData)
    #expect(message(state)?.reason == cause)
  }

  @Test("A failure keeps the API client's description; a cancelled read is no failure")
  func failureFromError() {
    #expect(ReadFailure(APIError.unreachable("offline"))?.detail == APIError.unreachable("offline").errorDescription)
    #expect(ReadFailure(CancellationError()) == nil)
  }

  @Test("One failed read between answers shows nothing; the second in a row shows the failure")
  func oneFailedPollIsNoOutage() {
    let failure = ReadFailure(detail: "offline")
    var reads = ReadFailures()
    reads.failed(failure, hadAnswer: true, at: now)
    #expect(reads.shown == nil)
    reads.answered()
    reads.failed(failure, hadAnswer: true, at: now)
    #expect(reads.shown == nil)
    reads.failed(failure, hadAnswer: true, at: now)
    #expect(reads.shown == failure)
    #expect(reads.pause(poll: 3, now: now) == 3)
    reads.answered()
    #expect(reads.shown == nil && reads.inRow == 0)
  }

  @Test("Before any answer the first failure shows at once: there is nothing else to show")
  func firstFailureWithoutDataShows() {
    let failure = ReadFailure(detail: "offline")
    var reads = ReadFailures()
    reads.failed(failure, hadAnswer: false)
    #expect(reads.shown == failure)
    reads.failed(CancellationError(), hadAnswer: false)
    #expect(reads.inRow == 1)
  }
}
