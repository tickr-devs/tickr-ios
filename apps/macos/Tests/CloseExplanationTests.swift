import Foundation
import Testing
import TickrKit
@testable import TickrScreens

/// The words of a position's Close, in its question and its hint.
@MainActor @Suite struct CloseExplanationTests {
  @Test("A close says that it cancels the stop only where the broker has one", arguments: [
    (StopState.verified, true), (.pending, true), (.watched, false), (.missing, false), (.unknown, false), (nil, false),
  ] as [(StopState?, Bool)])
  func namesTheBrokersStop(stop: StopState?, named: Bool) {
    let said = BotAction.flatten(symbol: "ABCD").explanation(stop: stop)
    #expect(said.hasPrefix(String(localized: L10n.Bot.flattenExplanation)) == named)
    #expect(said.hasPrefix(String(localized: L10n.Bot.flattenExplanationNoStop)) == !named)
  }
}
