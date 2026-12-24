import Testing
@testable import TickrKit

@Suite struct ExitReasonTests {
  @Test func knownExitReasonsGetTitlesUnknownNeverTheirCode() {
    #expect(Board.exitReasonTitle("stopped-out") == "stopped out")
    #expect(Board.exitReasonTitle("something-new") == String(localized: L10n.reasonOther))
    #expect(Board.exitReasonTitle("order-resolved-by-operator") == "resolved by the operator")
    #expect(Board.exitKind("order-resolved-by-operator") == .forced)
  }

  /// Every cause the bot's engine and commands close a trade with has words of its own.
  @Test(arguments: [
    ("watched-stop-breach", "stopped out"), ("stop-filled-during-scale-out", "stopped out"),
    ("watched-stop-blind", "quotes lost"), ("shutdown", "bot stopped"), ("operator-emergency", "closed"),
    ("sold-by-hand", "sold by hand"), ("gone-at-broker-closed-by-operator", "resolved by the operator"),
  ])
  func everyCloseHasWords(cause: String, title: String) {
    #expect(Board.exitReasonTitle(cause) == title)
    #expect(Board.exitLook(cause) == (title == "stopped out" ? .stoppedOut : .other))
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
