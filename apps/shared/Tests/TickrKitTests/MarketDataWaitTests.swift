import Foundation
import Testing
@testable import TickrKit

/// GET /chart held while the bot's market data refuses it (`MarketDataWait`).
@Suite struct MarketDataWaitTests {
  let bot = URL(filePath: "/bot")
  let other = URL(filePath: "/other")
  let start = Date(timeIntervalSince1970: 1_764_600_000)
  let off = APIError.refused(status: 503, error: "unavailable", cause: "off")

  func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

  @Test func aRefusalWithoutRetryAfterWaitsLongerEachTimeUpToTheLongest() {
    let wait = MarketDataWait()
    var elapsed: TimeInterval = 0
    var expected = MarketDataWait.firstWait
    for _ in 0..<6 {
      wait.refused(bot, off, now: at(elapsed))
      #expect(wait.held(bot, now: at(elapsed + expected - 1)) == off)
      #expect(wait.held(bot, now: at(elapsed + expected)) == nil)
      elapsed += expected
      expected = min(expected * MarketDataWait.growth, MarketDataWait.longestWait)
    }
    #expect(expected == MarketDataWait.longestWait)
  }

  @Test func refusalsOfReadsSentTogetherCountOnce() {
    let wait = MarketDataWait()
    wait.refused(bot, off, now: at(0))
    wait.refused(bot, off, now: at(1))
    #expect(wait.held(bot, now: at(MarketDataWait.firstWait)) == nil)
  }

  @Test func theBotsRetryAfterIsTheWait() {
    let wait = MarketDataWait()
    let limited = APIError.limited(cause: "budget", retryAfter: 7)
    wait.refused(bot, limited, now: at(0))
    #expect(wait.held(bot, now: at(6)) == limited)
    #expect(wait.held(bot, now: at(7)) == nil)
  }

  @Test func aLongRetryAfterHoldsTheChartNoLongerThanTheConnection() {
    let wait = MarketDataWait()
    let longest = ReadFailure.longestWaitSeconds
    let limited = APIError.limited(cause: "auth", retryAfter: longest * 2)
    wait.refused(bot, limited, now: at(0))
    #expect(wait.held(bot, now: at(TimeInterval(longest - 1))) == limited)
    #expect(wait.held(bot, now: at(TimeInterval(longest))) == nil)
  }

  @Test func anAnswerEndsTheHoldAndTheWaitStartsOver() {
    let wait = MarketDataWait()
    wait.refused(bot, off, now: at(0))
    wait.refused(bot, off, now: at(MarketDataWait.firstWait))
    wait.answered(bot)
    #expect(wait.held(bot, now: at(MarketDataWait.firstWait)) == nil)
    wait.refused(bot, off, now: at(MarketDataWait.firstWait))
    #expect(wait.held(bot, now: at(MarketDataWait.firstWait * 2)) == nil)
  }

  @Test func otherFailuresAndOtherBotsAreNotHeld() {
    let wait = MarketDataWait()
    wait.refused(bot, .refused(status: 400, error: "bad_request", cause: "x"), now: at(0))
    wait.refused(bot, .unreachable("down"), now: at(0))
    #expect(wait.held(bot, now: at(1)) == nil)
    wait.refused(bot, off, now: at(0))
    #expect(wait.held(other, now: at(1)) == nil)
  }
}
