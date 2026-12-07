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
/// order); the Positions button counts them all. Dimmed while the bot is silent or the update is
/// late, since they are the last ones pushed.
struct LiveRows: View {
  let state: TickrActivityAttributes.ContentState
  /// The most rows the card has room for (`ContentState.rowLimit`).
  let limit: Int

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      ForEach(state.shownPositions(limit: limit), id: \.symbol) { position in
        LiveRow(position: position, alarmed: state.alarmed(position))
      }
    }
  }
}

/// How the card shows the open positions in the room it has (proposal: the build picks one).
enum LivePositionsLook {
  /// Rows with the stop-to-target bar, most urgent first, as many as fit.
  case rows
  /// One line of symbol and result chips, most urgent first, and "+N" for the rest.
  case chips
  /// One line: the best and the worst position by result.
  case summary

  /// The look this build draws.
  static let current: LivePositionsLook = .rows
}

/// The open positions in the card's body, in `LivePositionsLook.current`.
struct LivePositions: View {
  let state: TickrActivityAttributes.ContentState
  /// The most rows the card has room for.
  let limit: Int

  var body: some View {
    Group {
      switch LivePositionsLook.current {
      case .rows:
        LiveRows(state: state, limit: limit)
      case .chips:
        LiveChips(state: state)
      case .summary:
        LiveSummary(state: state)
      }
    }
    .opacity(state.muted ? Tokens.LiveActivity.silentRows : 1)
  }
}

/// One position as a chip: its symbol and its result, red behind a "!" while alarmed.
struct LiveChip: View {
  let position: ActivityPosition
  let alarmed: Bool

  var body: some View {
    HStack(spacing: Tokens.Space.xs) {
      if alarmed {
        Image(systemName: LiveCompactTrailing.alarmSymbol)
          .foregroundStyle(Palette.onLoss, Palette.lossFill)
      }
      Text(position.symbol)
        .font(Tokens.LiveActivity.symbol)
        .foregroundStyle(alarmed ? Palette.lossText : Palette.textPrimary)
      Text(position.unrealized.map(Money.signedUSD) ?? ApiText.missing)
        .font(Tokens.LiveActivity.figure)
        .monospacedDigit()
        .foregroundStyle(position.unrealized.map(Palette.result) ?? Palette.textQuaternary)
    }
    .fixedSize()
  }
}

/// One line of chips, most urgent first: as many as fit, then "+N" for the rest.
struct LiveChips: View {
  let state: TickrActivityAttributes.ContentState

  var body: some View {
    let ranked = state.rankedPositions
    ViewThatFits(in: .horizontal) {
      ForEach(Array(stride(from: ranked.count, through: 1, by: -1)), id: \.self) { shown in
        HStack(spacing: Tokens.Space.m) {
          ForEach(ranked.prefix(shown), id: \.symbol) { position in
            LiveChip(position: position, alarmed: state.alarmed(position))
          }
          if shown < ranked.count {
            Text(L10n.more(ranked.count - shown))
              .font(Tokens.LiveActivity.figure)
              .foregroundStyle(Palette.textTertiary)
              .fixedSize()
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// One line: the best position on the left and the worst on the right; with one position, its
/// chip. A position that needs a look takes the left place instead, red behind its "!".
struct LiveSummary: View {
  let state: TickrActivityAttributes.ContentState

  var body: some View {
    let ranked = state.rankedPositions
    let byResult = state.positions.sorted { ($0.unrealizedCents ?? .zero) > ($1.unrealizedCents ?? .zero) }
    HStack(spacing: Tokens.Space.m) {
      if let first = ranked.first, state.alarmed(first) || ranked.count == 1 {
        LiveChip(position: first, alarmed: state.alarmed(first))
      } else if let best = byResult.first {
        summaryText(L10n.best(best.symbol, best.unrealized.map(Money.signedUSD) ?? ApiText.missing),
          result: best.unrealized)
      }
      Spacer(minLength: Tokens.Space.s)
      if ranked.count > 1, let worst = byResult.last {
        summaryText(L10n.worst(worst.symbol, worst.unrealized.map(Money.signedUSD) ?? ApiText.missing),
          result: worst.unrealized)
      }
    }
  }

  private func summaryText(_ text: LocalizedStringResource, result: Decimal?) -> some View {
    Text(text)
      .font(Tokens.LiveActivity.figure)
      .monospacedDigit()
      .foregroundStyle(result.map(Palette.result) ?? Palette.textQuaternary)
      .fixedSize()
  }
}
