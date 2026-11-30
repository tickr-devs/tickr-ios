import SwiftUI
import TickrDesign
import TickrKit

/// One open position: its symbol, the bar from its stop to its target with a knob at the last
/// price, and its unrealized result. Without a target the bar gives way to "stop $X"; without a
/// last price the knob goes and the result reads "—". The alarm's position, or one without a stop,
/// shows its symbol red with the alarm's "!" badge (board PLiveText, case 4).
struct LiveRow: View {
  let position: ActivityPosition
  /// The alarm's position, or one without a stop.
  let alarmed: Bool

  var body: some View {
    HStack(spacing: Tokens.Space.m) {
      HStack(spacing: Tokens.Space.xs) {
        Text(position.symbol)
          .foregroundStyle(alarmed ? Palette.lossText : Palette.textPrimary)
        if alarmed {
          Image(systemName: LiveCompactTrailing.alarmSymbol)
            .foregroundStyle(Palette.onLoss, Palette.lossFill)
            .accessibilityHidden(true)
        }
      }
      .font(Tokens.LiveActivity.symbol)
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

/// The open positions' rows in the bot's order, at most `Tokens.LiveActivity.maxRows` with the
/// unprotected ones first, then "+17 more · −$3.20 open" for the rest; dimmed while the bot is
/// silent, since they are the last ones pushed.
struct LiveRows: View {
  let state: TickrActivityAttributes.ContentState

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      ForEach(state.shownRows, id: \.symbol) { position in
        LiveRow(position: position, alarmed: state.unprotected(position))
      }
      if let more = state.moreLine {
        Text(more)
          .font(Tokens.LiveActivity.footnote)
          .monospacedDigit()
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .opacity(state.isSilent ? Tokens.LiveActivity.silentRows : 1)
  }
}

/// The coloured line of a paused, alarmed or flat activity, behind the state's dot.
struct LiveStateLine: View {
  let state: TickrActivityAttributes.ContentState

  var body: some View {
    if let line = state.stateLine {
      HStack(spacing: Tokens.Space.s) {
        LiveDot(tone: state.state.tone, ringed: state.state.ringed)
        (state.silentLine ?? Text(line))
          .font(Tokens.LiveActivity.line)
          .foregroundStyle(state.state.tone.text)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }
}
