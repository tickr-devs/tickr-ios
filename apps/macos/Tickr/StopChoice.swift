import SwiftUI
import TickrDesign
import TickrKit

/// Stop bot with open positions on the Mac (backlog V4 variant A; boards Main, MainNarrow): the
/// words of its three-button alert, the close-and-stop steps in place of the Bot card's buttons,
/// and Start bot beside them and on the stopped-with-positions panel.
enum StopChoice {
  /// Accessibility ids of the alert's two answers, for the UI tests.
  static let closeAndStopID = "stop-close-and-stop"
  static let leaveOpenID = "stop-leave-open"

  /// The alert's title: "Stop the bot with 2 positions open?".
  static func title(_ stop: StopQuestion) -> String {
    guard case .choose(let symbols) = stop else { return String(localized: L10n.Bot.stopQuestion) }
    return String(localized: StopText.chooseTitle(symbols.count))
  }

  /// The alert's message: what each answer does, one paragraph each.
  static func explanation(_ stop: StopQuestion) -> String {
    guard case .choose(let symbols) = stop else { return BotAction.stopBot.explanation }
    return [String(localized: StopText.closeAndStopDetail(symbols.formatted(.list(type: .and)))),
      String(localized: StopText.leaveOpenDetail)].joined(separator: Format.lineSeparator + Format.lineSeparator)
  }
}

extension AppModel {
  /// The close-and-stop's steps while the status shows one (`StopWatch.steps`); nil otherwise.
  var stopSteps: [StopStepRow]? { stopWatch.steps(status) }

  /// Why the followed close-and-stop was refused, once the bot recorded it so.
  var stopRefusal: String? { stopWatch.refusal(status) }

  /// The bot stopped with positions open: the panel in place of the position view.
  var stoppedPositions: StoppedPositions? { StoppedPositions.make(status) }
}

/// The Bot card's foot during a close-and-stop: the four steps in place of Pause and Stop, and
/// once the bot stopped, Start bot.
struct StopStepsSection: View {
  @Environment(AppModel.self) private var model
  let rows: [StopStepRow]

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      StopStepsList(rows, event: model.status?.writtenAt)
      // Start waits until the stop has shown that it is done: it lands where the stop was held, and a
      // repeated hold must not start the bot again.
      if rows.last?.phase == .done, model.stopCard.phase == .ready {
        OverviewStartButton()
      }
    }
  }
}

/// Start the bot on Overview (`AppModel.startBot`, the API's start on the bot's host, preflight first) as the button library's
/// action card, held 1 s: the hold is the confirmation, and while the bot trades live Touch ID
/// or the password follows it (`AppModel.needsOwner`).
struct OverviewStartButton: View {
  @Environment(AppModel.self) private var model

  /// Accessibility id of the card, for the UI tests.
  static let id = "start-bot"

  var body: some View {
    let card = model.startCard
    FollowedCard(.start) {
      ActionCard(Text(CommandCardText.startTitle), done: Text(CommandCardText.startDone),
        consequence: Text(model.cardLine(CommandCardText.startLine, for: nil)), symbol: BotAction.resumeSymbol,
        tone: .accent, press: .hold(seconds: Tokens.Hold.startSeconds), phase: card.phase,
        doneLine: Text(CommandCardText.startDoneLine), busy: Text(CommandPress.start.busyTitle),
        busyLine: Text(card.line)) {
        Task { await model.startBot() }
      }
      .commandOff(card.phase == .ready && !model.canStartBot, model.fetchError == nil ? nil : .noLink)
      .accessibilityIdentifier(Self.id)
    }
  }
}
