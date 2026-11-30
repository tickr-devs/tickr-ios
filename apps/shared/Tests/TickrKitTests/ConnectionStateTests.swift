import Foundation
import Testing
@testable import TickrKit

@Suite("Connection state: what the connection card says about the link to the bot")
struct ConnectionStateTests {
  let now = Date(timeIntervalSince1970: 1_800_000_000)
  let host = "api.tickr.bot"
  let unreachable = ReadFailure(detail: "The bot's API did not answer: Could not connect to the server.")

  func response(_ name: String) throws -> StatusResponseV1 {
    try Wire.decoder().decode(StatusResponseV1.self, from: fixture(name))
  }

  func message(_ state: ConnectionState, nextRead: Date? = nil) -> ConnectionMessage? {
    state.message(nextRead: nextRead, host: host, device: .iPhone)
  }

  @Test("A link with no address is not configured, whatever was read")
  func notConfigured() throws {
    let state = ConnectionState.make(configured: false, response: try response("status-response-v1.json"),
      failure: unreachable, lastSuccess: now)
    #expect(state == .notConfigured)
    #expect(state.hasNoData)
    #expect(message(state)?.action == nil)
  }

  @Test("Before the first answer, and once connected, the card is not shown")
  func noCard() throws {
    #expect(message(ConnectionState.make(configured: true, response: nil, failure: nil, lastSuccess: nil)) == nil)
    let connected = ConnectionState.make(configured: true, response: try response("status-response-v1.json"),
      failure: nil, lastSuccess: now)
    #expect(connected == .connected)
    #expect(message(connected) == nil)
    #expect(!connected.isLastKnown)
  }

  @Test("Nothing answering names the host and counts down to the app's next read")
  func noAnswerCountsDown() throws {
    let last = now.addingTimeInterval(-60)
    let state = ConnectionState.make(configured: true, response: try response("status-response-v1.json"),
      failure: unreachable, lastSuccess: last)
    #expect(state.isLastKnown)
    let card = try #require(message(state, nextRead: now.addingTimeInterval(3)))
    #expect(card.kind == .noAnswer)
    #expect(String(localized: card.title) == "Can’t reach api.tickr.bot")
    #expect(String(localized: card.line(now: now)) == "The server doesn’t answer. Trying again in 3 s.")
    #expect(String(localized: card.line(now: now.addingTimeInterval(5))) == "The server doesn’t answer. Trying again now.")
    #expect(card.action == .tryNow && card.canTry(now: now))
    #expect(card.lastAnswer == last)
  }

  @Test("A wait the bot asked for counts down its Retry-After, and Try now waits for its end")
  func waitCountsDownRetryAfter() throws {
    let failure = try #require(ReadFailure(APIError.limited(cause: "too many failed sign-in checks", retryAfter: 134),
      at: now))
    #expect(failure.cause == .wait(until: now.addingTimeInterval(134)))
    let card = try #require(message(.neverConnected(failure: failure), nextRead: now.addingTimeInterval(3)))
    #expect(card.kind == .wait)
    #expect(String(localized: card.line(now: now)) == "The server asked to wait. Trying again in 2 min 14 s.")
    #expect(!card.canTry(now: now))
    #expect(card.canTry(now: now.addingTimeInterval(134)))
    #expect(failure.pause(poll: 3, now: now) == 134)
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
    #expect(String(localized: offlineCard.title) == "No internet on this iPhone")
    #expect(offlineCard.action == nil)
    #expect(offlineCard.details(address: host, now: now).isEmpty)
    let ended = try #require(ReadFailure(BotSessionError.signInAgain, at: now))
    #expect(ended.cause == .signedOut)
    #expect(try #require(message(.neverConnected(failure: ended))).action == .signIn)
    // A 401 alone is no ended sign-in: the session renews the token before the next read.
    let refused = ReadFailure(APIError.refused(status: 401, error: "unauthorized", cause: "x"), at: now)
    #expect(refused?.cause == .noAnswer)
    var reads = ReadFailures()
    reads.failed(offline, hadAnswer: true)
    #expect(reads.shown == offline, "no network is no hiccup: it shows at once")
  }

  @Test("The details are plain words: address, last answer, reason, next try and the bot, no API code")
  func detailsInWords() throws {
    let failure = try #require(ReadFailure(APIError.refused(status: 503, error: "unavailable", cause: "restarting"),
      at: now))
    #expect(failure.cause == .noAnswer)
    #expect(failure.reason == "restarting")
    let card = try #require(message(.neverConnected(failure: failure), nextRead: now.addingTimeInterval(3)))
    let rows = card.details(address: host, now: now)
    #expect(rows.map { String(localized: $0.label) } == ["Address", "Last answer", "Reason", "Next try", "Bot"])
    #expect(Array(rows.map(\.value).prefix(4)) == [host, "None yet", "restarting", "in 3 s"])
    #expect(!rows.contains { $0.value.contains("503") || $0.value.contains("unavailable") })
  }

  @Test("Countdowns read short at any length")
  func countdownText() {
    #expect(ConnectionCountdown.text(seconds: 45) == "45 s")
    #expect(ConnectionCountdown.text(seconds: 134) == "2 min 14 s")
    #expect(ConnectionCountdown.text(seconds: 3_900) == "1 h 5 min")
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

  @Test("The API answering without a bot status is its own state, its cause behind Details")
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
    reads.failed(failure, hadAnswer: true)
    #expect(reads.shown == nil)
    reads.answered()
    reads.failed(failure, hadAnswer: true)
    #expect(reads.shown == nil)
    reads.failed(failure, hadAnswer: true)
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
