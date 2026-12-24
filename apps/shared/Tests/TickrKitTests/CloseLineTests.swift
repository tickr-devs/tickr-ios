import Testing
import TickrKit

@Suite struct CloseLineTests {
  /// "Stop cancelled first" is said only where a stop stands, or is on its way, at the broker; nil is a
  /// position the app no longer has.
  @Test("The close line names the stop only while the broker has one", arguments: [
    (StopState.verified, "kit.card.closeLine"),
    (.pending, "kit.card.closeLine"),
    (.watched, "kit.card.closeLineNoStop"),
    (.missing, "kit.card.closeLineNoStop"),
    (.unknown, "kit.card.closeLineNoStop"),
    (nil, "kit.card.closeLineNoStop"),
  ] as [(StopState?, String)])
  func closeLineNamesTheBrokersStop(stop: StopState?, key: String) {
    #expect(CommandCardText.closeLine("40", stop: stop).key == key)
  }
}
