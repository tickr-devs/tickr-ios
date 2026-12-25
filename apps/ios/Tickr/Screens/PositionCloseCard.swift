import SwiftUI
import TickrDesign
import TickrKit

/// The held card that closes the position on screen. It keeps its place for as long as any position
/// is open, whatever the close is doing, so no other card takes it under a finger. Once the broker
/// holds none of the position there is nothing to sell: the held answer that closes the trade from
/// the owner's own sale stands there instead, until the answer is "I did not sell it".
struct PositionCloseCard: View {
  @Environment(AppModel.self) private var model
  let position: Position

  var body: some View {
    let symbol = position.symbol
    let status = model.status
    let card = model.closeCard(symbol)
    let soldElsewhere = status?.close(of: symbol) == nil && status?.mismatch(of: symbol)?.brokerHoldsNone == true
    let kept = model.handSale.isKept(symbol)
    Group {
      if soldElsewhere, card.symbol == symbol {
        // Once sent, the held answer stays with its progress whatever is tapped above it.
        if !kept || model.phase(.soldByHand(symbol)) != .ready {
          handSaleCard.transition(.opacity)
        }
      } else {
        closeCard(card)
          // Another position is another card, and so is the same symbol bought again: a hold begun
          // on one never ends on the other.
          .id(model.desk.tradeID(card))
          .transition(.identity)
      }
    }
    // The held answer comes and goes with "I did not sell it" and "Ask again".
    .animation(Tokens.Motion.standard, value: kept)
  }

  private func closeCard(_ card: CommandDesk.CloseCard) -> some View {
    let close = OperatorCommand.flattenSymbol(card.symbol)
    let sent = CommandPress.command(close)
    return FollowedCard(sent) {
      ActionCard(Text(CommandCardText.closeTitle(card.symbol)), done: Text(CommandCardText.closeDone(card.symbol)),
        consequence: Text(CommandCardText.closeLine(position.quantity.grouped, stop: position.stop.state)),
        symbol: BotControl.flattenSymbol, tone: .loss, press: .hold(seconds: Tokens.Hold.closeSeconds), phase: card.phase,
        doneLine: Text(CommandCardText.closeDoneLine), busy: Text(sent.busyTitle), busyLine: Text(card.line)) {
        Task { await BotControl.send(close, model: model) }
      }
      .commandOff(card.phase == .ready && (!model.canCommand || card.rests),
        model.linkRest ?? (card.rests ? .closing : nil))
    }
  }

  /// "Did you sell it by hand?" over the held answer that closes the trade from the broker's fills.
  private var handSaleCard: some View {
    let command = OperatorCommand.soldByHand(position.symbol)
    let phase = model.phase(command)
    return VStack(alignment: .leading, spacing: Tokens.Space.s) {
      Text(HandSaleText.question)
        .font(Tokens.Typography.subheadlineStrong)
        .foregroundStyle(Palette.textPrimary)
        .padding(.horizontal, Tokens.Space.xxs)
      let sent = CommandPress.command(command)
      FollowedCard(sent) {
        ActionCard(Text(HandSaleText.yes), done: Text(HandSaleText.yesDone), consequence: Text(HandSaleText.yesLine),
          symbol: HandSaleQuestion.answerSymbol, tone: .warning, press: .hold(seconds: Tokens.Hold.closeSeconds),
          phase: phase, busy: Text(sent.busyTitle), busyLine: Text(model.desk.line(sent))) {
          Task { await BotControl.send(command, model: model) }
        }
        .commandOff(phase == .ready && !model.canCommand, model.linkRest)
      }
    }
  }
}
