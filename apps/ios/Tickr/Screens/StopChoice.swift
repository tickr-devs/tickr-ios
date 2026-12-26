import SwiftUI
import TickrDesign
import TickrKit

// Stop bot with open positions on the iPhone (backlog V4 variant A; board IOSHome): the choice
// in the bot-control sheet, the close-and-stop steps in it, and Start the bot on Home's
// stopped-with-positions card.

extension AppModel {
  /// The close-and-stop's steps while the status shows one (`StopWatch.steps`); nil otherwise.
  var stopSteps: [StopStepRow]? { stopWatch.steps(status) }

  /// Why the followed close-and-stop was refused, once the bot recorded it so.
  var stopRefusal: String? { stopWatch.refusal(status) }

  /// Nobody watches the open positions: Home's card in place of the position rows. While the link is
  /// down only a stop the bot itself reported counts.
  var stoppedPositions: StoppedPositions? {
    readFailure == nil ? StoppedPositions.make(unattended: response) : StoppedPositions.make(status)
  }
}

/// The sheet's question once Stop the bot was held with positions open: what happens to them,
/// as two action cards, and Cancel. Leave open stops the bot on a tap (the stop was already
/// held); Close and stop sells everything at market, so it is held as long as Close all.
struct StopChoicePane: View {
  @Environment(AppModel.self) private var model
  let symbols: [String]
  let send: (OperatorCommand) -> Void
  let cancel: () -> Void

  /// SF Symbols of the two answers.
  static let closeSymbol = "rectangle.portrait.and.arrow.right"
  static let leaveSymbol = "stop.circle"

  var body: some View {
    let list = symbols.formatted(.list(type: .and))
    VStack(spacing: Tokens.Space.m) {
      // Once an answer is on its way nothing is left to choose: its name stands there instead.
      Text(sent.map { $0 == .stopBotMode(.leaveOpen) ? StopText.leaveOpen(symbols.count) : StopText.closeAndStop }
        ?? StopText.chooseTitle(symbols.count))
        .font(Tokens.Typography.headline)
        .foregroundStyle(Palette.textPrimary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
      // Close and stop stands first: the sheet's Stop was held where the second answer stands.
      answer(.stopBotMode(.closeAndStop), title: StopText.closeAndStop, done: CommandCardText.stopDone,
        detail: StopText.closeAndStopDetail(list), symbol: Self.closeSymbol, tone: .loss,
        press: .hold(seconds: Tokens.Hold.closeAllSeconds))
        // Other positions, another card: a hold begun for the earlier list sells nothing.
        .id(symbols)
        .accessibilityIdentifier(AccessibilityID.stopCloseAndStop)
      answer(.stopBotMode(.leaveOpen), title: StopText.leaveOpen(symbols.count), done: CommandCardText.stopDone,
        detail: StopText.leaveOpenDetail(symbols.count), symbol: Self.leaveSymbol, tone: .warning, press: .tap)
        .accessibilityIdentifier(AccessibilityID.stopLeaveOpen)
      Button(role: .cancel, action: cancel) {
        // The answer goes on whatever the sheet does: "Cancel" would promise otherwise.
        Text(model.stopCard.phase == .ready ? L10n.Common.cancel : L10n.Control.done)
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.action(.secondary, size: .large))
      .accessibilityIdentifier(AccessibilityID.botControlCancel)
    }
    .staysWhileItComes()
  }

  /// The answer on its way or just done; nil while the question stands.
  private var sent: OperatorCommand? {
    let answers: [OperatorCommand] = [.stopBotMode(.leaveOpen), .stopBotMode(.closeAndStop)]
    return answers.first { model.phase($0) != .ready }
  }

  private func answer(
    _ command: OperatorCommand, title: LocalizedStringResource, done: LocalizedStringResource,
    detail: LocalizedStringResource, symbol: String, tone: Tone, press: ActionCard.Press
  ) -> some View {
    let phase = model.phase(command)
    let sent = CommandPress.command(command)
    return FollowedCard(sent) {
      ActionCard(Text(title), done: Text(done), consequence: Text(detail), symbol: symbol, tone: tone,
        press: press, phase: phase, doneLine: Text(CommandCardText.stopDoneLine), busy: Text(sent.busyTitle),
        busyLine: Text(model.desk.line(sent)),
        afterHold: command == .stopBotMode(.leaveOpen) ? .takesShortTap : .waitsAtTheFinger) { send(command) }
        // The other answer rests once one is on its way.
        .commandOff(phase == .ready && (!model.canCommand || model.stopCard.phase != .ready), model.commandRest)
    }
  }
}

/// The sheet during a close-and-stop: its steps as the bot reports them, Start bot once the bot
/// stopped, and Done (the close goes on in the bot whatever the app does).
struct StopStepsPane: View {
  @Environment(AppModel.self) private var model
  let rows: [StopStepRow]
  let done: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      Text(StopText.closeAndStop)
        .font(Tokens.Typography.headline)
        .foregroundStyle(Palette.textPrimary)
      StopStepsList(rows, event: model.status?.writtenAt)
      // Start waits until the stop has shown that it is done: it lands where the stop was held, and a
      // repeated hold must not start the bot again.
      if rows.last?.phase == .done, model.stopCard.phase == .ready {
        StartBotCard()
      }
      Button(action: done) {
        Text(L10n.Control.done)
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.action(.ghost, size: .large))
      .accessibilityIdentifier(AccessibilityID.botControlCancel)
    }
  }
}

/// Start the bot (the API starts the bot job on its host, preflight first) as the library's action card, held
/// 1 s, on Home and in Settings; while the bot trades real money Face ID follows the hold
/// (`BotControl.needsOwnerToStart`).
struct StartBotCard: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    let live = BotControl.needsOwnerToStart(live: model.tradesLive)
    let card = model.startCard
    let line = CommandCardText.startLine(open: model.status?.positions.count)
    FollowedCard(.start) {
      ActionCard(Text(CommandCardText.startTitle), done: Text(CommandCardText.startDone),
        consequence: Text(live ? CommandCardText.thenBiometry(String(localized: line), Biometrics.name) : line),
        symbol: BotControl.resumeSymbol, tone: .accent, press: .hold(seconds: Tokens.Hold.startSeconds),
        phase: card.phase, doneLine: Text(CommandCardText.startDoneLine), busy: Text(CommandPress.start.busyTitle),
        busyLine: Text(card.line), afterHold: .waitsForAPause) {
        Task {
          if live {
            let reason = String(localized: L10n.Control.reason(String(localized: L10n.Control.startBot)))
            await model.startBot(confirmOwner: { await Biometrics.confirm(reason) })
          } else {
            await model.startBot()
          }
        }
      }
      .commandOff(card.phase == .ready && !model.canStartBot, model.linkLost ? .noLink : nil)
    }
  }
}
