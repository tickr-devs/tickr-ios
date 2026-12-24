import Testing
@testable import TickrKit

/// How a close of one cause reads: its words, its tag's look and its kind.
private struct ExpectedClose: Sendable {
  let cause: String
  let title: String
  let look: Board.ExitLook
  let kind: Board.ExitKind

  init(_ cause: String, _ title: String, _ look: Board.ExitLook, _ kind: Board.ExitKind) {
    self.cause = cause
    self.title = title
    self.look = look
    self.kind = kind
  }
}

@Suite struct ExitReasonTests {
  @Test func knownExitReasonsGetTitlesUnknownNeverTheirCode() {
    #expect(Board.exitReasonTitle("stopped-out") == "stopped out")
    #expect(Board.exitReasonTitle("something-new") == String(localized: L10n.reasonOther))
    #expect(Board.exitReasonTitle("order-resolved-by-operator") == "resolved by the operator")
    #expect(Board.exitKind("order-resolved-by-operator") == .forced)
  }

  /// Every cause the bot's engine and commands close a trade with has words of its own.
  @Test(arguments: [
    ExpectedClose("watched-stop-breach", "stopped out", .stoppedOut, .ordinary),
    ExpectedClose("stop-filled-during-scale-out", "stopped out", .stoppedOut, .ordinary),
    ExpectedClose("watched-stop-blind", "quotes lost", .other, .forced),
    ExpectedClose("shutdown", "bot stopped", .other, .forced),
    ExpectedClose("operator-emergency", "closed", .other, .forced),
    ExpectedClose("sold-by-hand", "sold by hand", .other, .ordinary),
    ExpectedClose("gone-at-broker-closed-by-operator", "resolved by the operator", .other, .forced),
  ])
  fileprivate func everyCloseHasWords(close: ExpectedClose) {
    #expect(Board.exitReasonTitle(close.cause) == close.title)
    #expect(Board.exitLook(close.cause) == close.look)
    #expect(Board.exitKind(close.cause) == close.kind)
  }

  /// A replay's trade (a what-if) carries the replay's words: the same map reads
  /// them, never as the raw value ("STRATEGY_EXIT").
  @Test func replayExitReasonsReadAsTheBotsOwn() {
    #expect(Board.exitReasonTitle("stop") == Board.exitReasonTitle("stopped-out"))
    #expect(Board.exitReasonTitle("strategy_exit") == Board.exitReasonTitle("strategy-exit"))
    #expect(Board.exitReasonTitle("flatten") == Board.exitReasonTitle("session-flatten"))
    #expect(Board.exitReasonTitle("end_of_data") == "bars ran out")
    #expect(Board.exitLook("stop") == .stoppedOut)
    #expect(Board.exitLook("strategy_exit") == .strategy)
    #expect(Board.exitLook("flatten") == .other)
    #expect(Board.exitLook("end_of_data") == .other)
    #expect(Board.exitKind("flatten") == .forced)
  }
}
