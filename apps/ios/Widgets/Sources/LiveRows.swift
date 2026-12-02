import SwiftUI
import TickrDesign
import TickrKit

/// One open position: its symbol, the bar from its stop to its target with a knob at the last
/// price, and its unrealized result. Without a target the bar gives way to "stop $X"; without a
/// last price the knob goes and the result reads "—"; without a stop the row is tinted red.
struct LiveRow: View {
  let position: ActivityPosition
  /// The alarm's position, or one without a stop: red, behind a "!" so it never rests on colour.
  let alarmed: Bool

  var body: some View {
    HStack(spacing: Tokens.Space.m) {
      HStack(spacing: Tokens.Space.xs) {
        if alarmed {
          Image(systemName: LiveCompactTrailing.alarmSymbol)
            .foregroundStyle(Palette.onLoss, Palette.lossFill)
        }
        Text(position.symbol)
      }
      .font(Tokens.LiveActivity.symbol)
      .foregroundStyle(alarmed ? Palette.lossText : Palette.textPrimary)
      .fixedSize()
      .frame(minWidth: Tokens.LiveActivity.symbolColumn, alignment: .leading)
      middle
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(position.unrealized.map(Money.signedUSD) ?? ApiText.missing)
        .font(Tokens.LiveActivity.figure)
        .monospacedDigit()
        .foregroundStyle(position.unrealized.map(Palette.result) ?? Palette.textQuaternary)
        .fixedSize()
        .frame(minWidth: Tokens.LiveActivity.figureColumn, alignment: .trailing)
    }
  }

  /// The bar while the position has a stop below a target; "stop $X" while it has a stop only.
  @ViewBuilder private var middle: some View {
    if position.showsBar {
      StopTargetBar(progress: position.progress, barHeight: Tokens.LiveActivity.barHeight,
        knob: Tokens.LiveActivity.knob, ring: nil)
    } else if let stop = position.stop {
      Text(L10n.stopAt(Money.usdPrice(stop)))
        .font(Tokens.LiveActivity.figure)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize()
    }
  }
}

/// The open positions' rows (at most `limit`, never leaving out an unprotected one, in the bot's
/// order), then how many more are open; dimmed while the bot is silent or the update is late,
/// since they are the last ones pushed.
struct LiveRows: View {
  let state: TickrActivityAttributes.ContentState
  /// The most rows the surface has room for: `Tokens.LiveActivity.maxRows` on the Lock Screen,
  /// `islandMaxRows` on the expanded island.
  let limit: Int

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      ForEach(state.shownPositions(limit: limit), id: \.symbol) { position in
        LiveRow(position: position, alarmed: state.alarmed(position))
      }
      if let more = state.moreLine(limit: limit) {
        Text(more)
          .font(Tokens.LiveActivity.figure)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .opacity(state.muted ? Tokens.LiveActivity.silentRows : 1)
  }
}

/// The coloured line of a paused, alarmed, flat or waiting activity, behind the state's dot.
struct LiveStateLine: View {
  let state: TickrActivityAttributes.ContentState

  var body: some View {
    if let line = state.stateLine {
      HStack(spacing: Tokens.Space.s) {
        LiveDot(tone: state.tone, ringed: state.ringed)
        (state.silentLine ?? state.waitingLine ?? Text(line))
          .font(Tokens.LiveActivity.line)
          .foregroundStyle(state.tone.text)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }
}
