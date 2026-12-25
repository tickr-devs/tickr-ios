import SwiftUI
import TickrDesign
import TickrKit

/// Stop bot with open positions on the Mac (backlog V4 variant A; boards Main, MainNarrow): the
/// question it asks, the close-and-stop steps in place of the Bot card's buttons,
/// and Start bot beside them and on the stopped-with-positions panel.
enum StopChoice {
  /// Accessibility ids of the question's two answers, for the UI tests.
  static let closeAndStopID = "stop-close-and-stop"
  static let leaveOpenID = "stop-leave-open"
}

/// What happens to the open positions once Stop the bot was held: the same question as on the iPhone,
/// as two action cards that each say what they do, and Cancel. Leave open stops the bot on a tap (the
/// stop was already held); Close and stop sells everything at market, so it is held as long as Close
/// all. An answer closes the sheet, and the Bot card follows the stop.
struct StopChoiceSheet: View {
  @Environment(AppModel.self) private var model
  /// The question as it stands: its symbols follow the open positions (`AppModel.confirming`).
  let question: PendingConfirmation

  /// The sheet's width on the Mac, in points: each card's line fits in two.
  static let width: CGFloat = 520

  var body: some View {
    #if os(macOS)
    content
      .frame(width: Self.width)
      .presentationSurface()
    #else
    ScrollView { content }
      .scrollBounceBehavior(.basedOnSize)
      .scrollEdgeHints()
      .sheetFitsContent()
      .staysWhileItComes()
      .presentationSurface()
    #endif
  }

  private var content: some View {
    VStack(spacing: Tokens.Space.m) {
      Text(StopText.chooseTitle(symbols.count))
        .font(Tokens.Typography.headline)
        .foregroundStyle(Palette.textPrimary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
      ActionCard(Text(StopText.closeAndStop), done: Text(CommandCardText.stopDone),
        consequence: Text(StopText.closeAndStopDetail(symbols.formatted(.list(type: .and)))),
        symbol: BotAction.flattenSymbol, tone: .loss, press: .hold(seconds: Tokens.Hold.closeAllSeconds),
        afterHold: .waitsAtTheFinger) { model.accept(question, mode: .closeAndStop) }
        // Other positions, another card: a hold begun for the earlier list sells nothing.
        .id(symbols)
        .accessibilityIdentifier(StopChoice.closeAndStopID)
      ActionCard(Text(StopText.leaveOpen(symbols.count)), done: Text(CommandCardText.stopDone),
        consequence: Text(StopText.leaveOpenDetail(symbols.count)), symbol: BotAction.stopSymbol, tone: .warning, press: .tap,
        afterHold: .takesShortTap) { model.accept(question, mode: .leaveOpen) }
        .accessibilityIdentifier(StopChoice.leaveOpenID)
      Button(role: .cancel) { model.withdraw(question) } label: {
        Text(L10n.Common.cancel).frame(maxWidth: .infinity)
      }
      .buttonStyle(.action(.secondary, size: .large))
      .keyboardShortcut(.cancelAction)
    }
    .padding(Tokens.Space.l)
  }

  private var symbols: [String] {
    guard case .choose(let symbols) = question.stop else { return [] }
    return symbols
  }
}

extension AppModel {
  /// The close-and-stop's steps while the status shows one (`StopWatch.steps`); nil otherwise.
  var stopSteps: [StopStepRow]? { stopWatch.steps(status) }

  /// Why the followed close-and-stop was refused, once the bot recorded it so.
  var stopRefusal: String? { stopWatch.refusal(status) }

  /// The bot stopped with positions open: the panel in place of the position view.
  var stoppedPositions: StoppedPositions? { StoppedPositions.make(status) }

  /// Overview's one Start stands on the panel that warns about the open positions, so the Bot card
  /// beside it offers none.
  var startStandsOnPanel: Bool { isLive && stoppedPositions != nil }
}

/// The Bot card's foot during a close-and-stop: the four steps in place of Pause and Stop, and
/// once the bot stopped, Start bot (on the panel of the positions still open while there are any).
struct StopStepsSection: View {
  @Environment(AppModel.self) private var model
  let rows: [StopStepRow]

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      StopStepsList(rows, event: model.status?.writtenAt)
      // Start waits until the stop has shown that it is done: it lands where the stop was held, and a
      // repeated hold must not start the bot again.
      if rows.last?.phase == .done, model.stopCard.phase == .ready, !model.startStandsOnPanel {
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
    let line = String(localized: CommandCardText.startLine(open: model.status?.positions.count))
    FollowedCard(.start) {
      ActionCard(Text(CommandCardText.startTitle), done: Text(CommandCardText.startDone),
        consequence: Text(model.cardLine(line, for: nil)), symbol: BotAction.resumeSymbol,
        tone: .accent, press: .hold(seconds: Tokens.Hold.startSeconds), phase: card.phase,
        doneLine: Text(CommandCardText.startDoneLine), busy: Text(CommandPress.start.busyTitle),
        busyLine: Text(card.line), afterHold: .waitsForAPause) {
        Task { await model.startBot() }
      }
      .commandOff(card.phase == .ready && !model.canStartBot, model.linkLost ? .noLink : nil)
      .accessibilityIdentifier(Self.id)
    }
  }
}
