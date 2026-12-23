import Testing
@testable import TickrKit

/// What `restore` does with the bot's answer (`LiveActivityRestoreStep.after`).
@Suite struct LiveActivityRestoreStepTests {
  typealias Step = LiveActivityRestoreStep
  static let channel = "dHN0LXNyY2gtY2hubA=="
  static let other = "c2Vjb25kLWNoYW5uZWw="

  /// The step for a started card that asked for `requested`, the app in front and a card showing
  /// unless told otherwise.
  static func step(asked requested: String?, bot: String?, shown: Bool = true, front: Bool = true) -> Step {
    Step.after(started: .some(requested), bot: bot, shown: shown, front: front, showing: true)
  }

  @Test func aCardOnTheBotsChannelIsCorrected() {
    #expect(Self.step(asked: Self.channel, bot: Self.channel) == .correct)
  }

  @Test func aCardOnAnotherChannelRestartsOnlyInFront() {
    #expect(Self.step(asked: Self.other, bot: Self.channel) == .restart)
    #expect(Self.step(asked: Self.other, bot: Self.channel, front: false) == .correct)
  }

  @Test func aTokenCardMovesToTheBotsChannelAndStaysWithNone() {
    #expect(Self.step(asked: nil, bot: Self.channel) == .restart)
    #expect(Self.step(asked: nil, bot: nil) == .correct)
  }

  @Test func aChannelIOSRefusedIsNotAskedForAgain() {
    // Asked for the bot's channel, refused, started on its token: the same channel, no restart.
    #expect(Self.step(asked: Self.channel, bot: Self.channel) == .correct)
  }

  @Test func theBotShowingNoneEndsTheStartedCard() {
    #expect(Self.step(asked: Self.other, bot: nil, shown: false) == .correct)
  }

  @Test func withNothingStartedTheBotsCardStartsOnlyInFrontAndWhenNoneShows() {
    #expect(Step.after(started: nil, bot: Self.channel, shown: true, front: true, showing: false) == .start)
    #expect(Step.after(started: nil, bot: Self.channel, shown: true, front: false, showing: false) == .none)
    #expect(Step.after(started: nil, bot: Self.channel, shown: true, front: true, showing: true) == .none)
    #expect(Step.after(started: nil, bot: nil, shown: false, front: true, showing: false) == .none)
  }
}
