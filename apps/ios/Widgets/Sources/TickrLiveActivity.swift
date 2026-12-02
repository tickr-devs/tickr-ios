import ActivityKit
import SwiftUI
import TickrDesign
import TickrKit
import WidgetKit

/// The extension's widgets: the trading day's Live Activity only.
@main
struct TickrWidgetBundle: WidgetBundle {
  var body: some Widget {
    TickrLiveActivity()
  }
}

/// The trading day's Live Activity (mockup v138), started, updated and ended by the bot's push
/// only: the Lock Screen card and the Dynamic Island (compact, minimal, expanded). The island is
/// always black; the rows are the Lock Screen card's. A stale activity (no push before its stale
/// date, which a late push causes as well as a silent server) waits calmly with its last rows;
/// only the bot's own silent push shows the silent bot's alarm.
struct TickrLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: TickrActivityAttributes.self) { context in
      LiveLockScreen(state: context.state.shown(stale: context.isStale))
        .activityBackgroundTint(Palette.surface)
        .activitySystemActionForegroundColor(Palette.textPrimary)
    } dynamicIsland: { context in
      let state = context.state.shown(stale: context.isStale)
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          HStack(spacing: Tokens.Space.s) {
            BrandMark(size: Tokens.LiveActivity.mark, live: false, drawsIn: false)
            Text(L10n.brand)
              .font(Tokens.LiveActivity.brand)
              .foregroundStyle(Palette.textPrimary)
              .fixedSize()
          }
        }
        DynamicIslandExpandedRegion(.trailing) {
          LiveDayResult(result: state.dayResult, font: Tokens.LiveActivity.headerFigure, muted: state.muted)
        }
        DynamicIslandExpandedRegion(.bottom) {
          VStack(alignment: .leading, spacing: Tokens.Space.s) {
            LiveStateLine(state: state)
            if state.state != .flat {
              LiveRows(state: state, limit: Tokens.LiveActivity.islandMaxRows)
              // The island's height is capped: the stops line only while every row shows.
              if state.hiddenPositions(limit: Tokens.LiveActivity.islandMaxRows).isEmpty {
                LiveStopsLine(state: state, limit: Tokens.LiveActivity.islandMaxRows)
              }
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
      } compactLeading: {
        LiveCompactLeading(state: state)
      } compactTrailing: {
        LiveCompactTrailing(state: state)
      } minimal: {
        LiveDot(tone: state.minimalTone, ringed: state.ringed)
      }
      .keylineTint(state.tone.fill)
      .contentMargins(.horizontal, Tokens.LiveActivity.expandedMargin, for: .expanded)
      .contentMargins(.bottom, Tokens.LiveActivity.expandedBottomMargin, for: .expanded)
    }
  }
}

/// The compact island's leading side: the state's dot and the open positions' count, or "Flat".
struct LiveCompactLeading: View {
  let state: TickrActivityAttributes.ContentState

  var body: some View {
    HStack(spacing: Tokens.Space.xs) {
      LiveDot(tone: state.tone, ringed: state.ringed)
      Group {
        if state.state == .flat {
          Text(L10n.flat)
        } else {
          Text(String(state.positions.count))
        }
      }
      .font(Tokens.LiveActivity.compact)
      .foregroundStyle(Palette.textPrimary)
      .fixedSize()
    }
  }
}

/// The compact island's trailing side: the day's result, or during the alarm the red "!" and
/// the symbol whose stop is not confirmed, or "Bot" while the bot is silent; while the update is
/// late, the time of the last pushed status in grey (or the greyed result without one).
struct LiveCompactTrailing: View {
  /// The alarm's badge.
  static let alarmSymbol = "exclamationmark.circle.fill"

  let state: TickrActivityAttributes.ContentState

  var body: some View {
    if state.waiting {
      Group {
        if let time = state.statusTime {
          Text(time, style: .time)
            .font(Tokens.LiveActivity.compact)
            .monospacedDigit()
            .foregroundStyle(Palette.textTertiary)
            .fixedSize()
        } else {
          LiveDayResult(result: state.dayResult, font: Tokens.LiveActivity.compactFigure, muted: true)
        }
      }
    } else if state.state == .alarm, state.isSilent || state.alarmSymbol != nil {
      HStack(spacing: Tokens.Space.xs) {
        Image(systemName: Self.alarmSymbol)
          .foregroundStyle(Palette.onLoss, Palette.lossFill)
        Group {
          if let symbol = state.alarmSymbol {
            Text(symbol)
          } else {
            Text(L10n.botShort)
          }
        }
        .foregroundStyle(Palette.lossText)
      }
      .font(Tokens.LiveActivity.compact)
      .fixedSize()
    } else {
      LiveDayResult(result: state.dayResult, font: Tokens.LiveActivity.compactFigure)
    }
  }
}

/// The Lock Screen card: the state's headline beside the day's result, the rows, and when the
/// broker last confirmed the stops (with their prices). Flat shows the day's last word only.
struct LiveLockScreen: View {
  let state: TickrActivityAttributes.ContentState

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        if state.state == .open, !state.isAnswering, !state.waiting {
          HStack(spacing: Tokens.Space.s) {
            LiveDot(tone: state.state.tone, ringed: true)
            Text(L10n.protected(state.positions.count))
              .font(Tokens.LiveActivity.line)
              .foregroundStyle(Palette.textPrimary)
              .fixedSize(horizontal: false, vertical: true)
          }
        } else {
          LiveStateLine(state: state)
        }
        Spacer(minLength: Tokens.Space.s)
        LiveDayResult(result: state.dayResult, font: Tokens.LiveActivity.headerFigure, muted: state.muted)
      }
      if state.state != .flat {
        LiveRows(state: state, limit: Tokens.LiveActivity.maxRows)
        LiveStopsLine(state: state, limit: Tokens.LiveActivity.maxRows, prices: true)
      }
    }
    .padding(Tokens.Space.l)
  }
}
