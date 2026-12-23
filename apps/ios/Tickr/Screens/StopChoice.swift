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
      Text(StopText.chooseTitle(symbols.count))
        .font(Tokens.Typography.headline)
        .foregroundStyle(Palette.textPrimary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
      Text(StopText.chooseBody(list))
        .font(Tokens.Typography.subheadline)
        .foregroundStyle(Palette.textTertiary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
      // Close and stop stands first: the sheet's Stop was held where the second answer stands.
      answer(.stopBotMode(.closeAndStop), title: StopText.closeAndStop, done: CommandCardText.closeAllDone(symbols.count),
        detail: StopText.closeAndStopDetail(list), symbol: Self.closeSymbol, tone: .loss,
        press: .hold(seconds: Tokens.Hold.closeAllSeconds))
        .accessibilityIdentifier(AccessibilityID.stopCloseAndStop)
      answer(.stopBotMode(.leaveOpen), title: StopText.leaveOpen, done: CommandCardText.stopDone,
        detail: StopText.leaveOpenDetail, symbol: Self.leaveSymbol, tone: .warning, press: .tap)
        .accessibilityIdentifier(AccessibilityID.stopLeaveOpen)
      Button(role: .cancel, action: cancel) {
        Text(L10n.Common.cancel)
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.action(.secondary, size: .large))
      .accessibilityIdentifier(AccessibilityID.botControlCancel)
    }
  }

  private func answer(
    _ command: OperatorCommand, title: LocalizedStringResource, done: LocalizedStringResource,
    detail: LocalizedStringResource, symbol: String, tone: Tone, press: ActionCard.Press
  ) -> some View {
    let phase = model.phase(command)
    return ActionCard(Text(title), done: Text(done), consequence: Text(detail), symbol: symbol, tone: tone,
      press: press, phase: phase,
      afterHold: command == .stopBotMode(.leaveOpen) ? .takesShortTap : .waitsAtTheFinger) { send(command) }
      .disabled(phase == .ready && !model.canCommand)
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
      if rows.last?.phase == .done {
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
    let phase = model.startPhase
    ActionCard(Text(CommandCardText.startTitle), done: Text(CommandCardText.startDone),
      consequence: Text(live
        ? CommandCardText.thenBiometry(String(localized: CommandCardText.startLine), Biometrics.name)
        : CommandCardText.startLine),
      symbol: BotControl.resumeSymbol, tone: .accent, press: .hold(seconds: Tokens.Hold.startSeconds), phase: phase) {
      Task {
        if live {
          let reason = String(localized: L10n.Control.reason(String(localized: L10n.Control.startBot)))
          await model.startBot(confirmOwner: { await Biometrics.confirm(reason) })
        } else {
          await model.startBot()
        }
      }
    }
    .disabled(phase == .ready && !model.canStartBot)
  }
}
