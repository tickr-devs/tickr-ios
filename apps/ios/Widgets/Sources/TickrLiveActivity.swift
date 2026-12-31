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

/// The trading day's Live Activity (mockup v361, board PLiveStates), started, updated and ended by
/// the bot's push (the app also starts it when it opens with none on the phone while the bot has
/// one live): the Lock Screen card and the Dynamic Island (compact, minimal, expanded), both
/// black. The card is the tickr.bot wordmark over the state line, the day's result and "Updated"
/// on the right, up to two position rows, and the Positions, Chart and Activity buttons, within
/// the system's 160 pt. A stale activity (no push before its stale date, which a late push causes
/// as well as a silent server) waits calmly with its last rows; only the bot's own silent push
/// shows the silent bot's alarm.
struct TickrLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: TickrActivityAttributes.self) { context in
      LiveLockScreen(state: context.state.shown(stale: context.isStale))
        .environment(\.colorScheme, .dark)
        .activityBackgroundTint(Palette.liveCard)
        .activitySystemActionForegroundColor(Palette.textPrimary)
    } dynamicIsland: { context in
      let state = context.state.shown(stale: context.isStale)
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          StillWordmark(height: Tokens.LiveActivity.wordmark)
        }
        DynamicIslandExpandedRegion(.trailing) {
          LiveDayResult(result: state.dayResult, font: Tokens.LiveActivity.headerFigure, muted: state.muted)
        }
        DynamicIslandExpandedRegion(.bottom) {
          LiveCardBody(state: state, buttonsInset: Tokens.LiveActivity.expandedButtonsInset)
        }
      } compactLeading: {
        LiveCompactLeading(state: state)
      } compactTrailing: {
        LiveCompactTrailing(state: state)
      } minimal: {
        LiveMinimal(state: state)
      }
      .keylineTint(state.tone.fill)
      .contentMargins(.horizontal, Tokens.LiveActivity.expandedMargin, for: .expanded)
      .contentMargins(.bottom, Tokens.LiveActivity.expandedBottomMargin, for: .expanded)
    }
  }
}

/// The compact island's leading side: the wordmark's "t", the state's mark and the open
/// positions' count (none with no position open).
struct LiveCompactLeading: View {
  let state: TickrActivityAttributes.ContentState

  var body: some View {
    HStack(spacing: Tokens.LiveActivity.compactGap) {
      WordmarkMark(height: Tokens.LiveActivity.compactMark)
      LiveMark(tone: state.tone, ringed: state.ringed, waiting: state.waiting)
      if state.state != .flat {
        Text(String(state.positions.count))
          .font(Tokens.LiveActivity.compact)
          .monospacedDigit()
          .foregroundStyle(Palette.textPrimary)
          .fixedSize()
      }
    }
  }
}

/// The minimal island, which iOS shows while another app's activity takes the island: the
/// wordmark's "t", so the activity reads as Tickr.bot at a glance, in a ring coloured by the
/// day's result, red while a stop is not confirmed or the bot is silent.
struct LiveMinimal: View {
  let state: TickrActivityAttributes.ContentState

  var body: some View {
    ZStack {
      Circle().strokeBorder(ringColor, lineWidth: Tokens.LiveActivity.minimalRingWidth)
      WordmarkMark(height: Tokens.LiveActivity.minimalMark)
    }
    .frame(width: Tokens.LiveActivity.minimalRing, height: Tokens.LiveActivity.minimalRing)
  }

  /// The ring's colour: red during the alarm (a stop not confirmed, or the bot silent), grey
  /// while the update is late, else the day's result as the card shows it (green up, pink down,
  /// grey at zero).
  private var ringColor: Color {
    if state.waiting { return Palette.textTertiary }
    if state.state == .alarm { return Palette.lossFill }
    return Tone.result(state.dayResult).fill
  }
}

/// The compact island's trailing side, two short lines that fit its fixed height: the day's
/// result (grey while nothing new arrives), or during the alarm the red "!" and the symbol whose
/// stop is not confirmed, or "Bot" while the bot is silent; under it "Refresh" and the
/// update's age, held to a fixed width so the timer never stretches the island, or a clock and
/// the time of the last update while nothing new arrives.
struct LiveCompactTrailing: View {
  /// The alarm's badge.
  static let alarmSymbol = "exclamationmark.circle.fill"

  let state: TickrActivityAttributes.ContentState

  var body: some View {
    VStack(alignment: .trailing, spacing: .zero) {
      if !state.waiting, state.state == .alarm, state.isSilent || state.alarmSymbol != nil {
        // On the result's baseline, in the result's font, so the line ends where the
        // result ends in every other state.
        HStack(alignment: .firstTextBaseline, spacing: Tokens.LiveActivity.compactBadgeGap) {
          Image(systemName: Self.alarmSymbol)
            .foregroundStyle(Palette.onLoss, Palette.lossFill)
          Group {
            if let symbol = state.alarmSymbol {
              Text(symbol)
            } else {
              Text(L10n.botShort)
            }
          }
          .font(Tokens.LiveActivity.compactFigure)
          .foregroundStyle(Palette.lossText)
        }
        .font(Tokens.LiveActivity.compactFigure)
        .fixedSize()
      } else {
        LiveDayResult(result: state.dayResult, font: Tokens.LiveActivity.compactFigure, muted: state.muted)
      }
      if let time = state.statusTime {
        Group {
          if state.muted {
            HStack(spacing: Tokens.LiveActivity.compactCaptionGap) {
              Image(systemName: LiveMark.clockSymbol)
              Text(verbatim: ClockText.minutes(time))
                .fixedSize()
            }
          } else {
            LiveAge(word: L10n.ageWord, dimmedWord: nil, time: time, refresh: state.refreshWindow,
              timerWidth: state.refreshWindow == nil
                ? Tokens.LiveActivity.compactTimerWidth : Tokens.LiveActivity.compactCountdownWidth,
              gap: Tokens.LiveActivity.compactCaptionGap)
          }
        }
        .font(Tokens.LiveActivity.compactCaption)
        .monospacedDigit()
        .foregroundStyle(Palette.textTertiary)
      }
    }
    // A running timer draws its last digit past the frame it measured, and the island's rounded
    // corner clips the second line's last glyph: both lines end this far inside the region.
    .padding(.trailing, Tokens.LiveActivity.compactTrailingInset)
  }
}

/// The Lock Screen card: the wordmark beside the day's result, then the card's body, with the
/// same margin on every side in every state, its height the content's own (at most 160 pt, the
/// system's cap).
struct LiveLockScreen: View {
  let state: TickrActivityAttributes.ContentState

  var body: some View {
    LiveLockContent(state: state)
      .padding(Tokens.LiveActivity.cardMargin)
  }
}

/// The Lock Screen card's content, without its margins.
struct LiveLockContent: View {
  let state: TickrActivityAttributes.ContentState

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.LiveActivity.headerGap) {
      HStack(alignment: .center, spacing: Tokens.Space.s) {
        StillWordmark(height: Tokens.LiveActivity.wordmark)
        Spacer(minLength: Tokens.Space.s)
        LiveDayResult(result: state.dayResult, font: Tokens.LiveActivity.headerFigure, muted: state.muted)
      }
      LiveCardBody(state: state)
    }
  }
}

/// Everything under the wordmark and the result, the same on the Lock Screen and the expanded
/// island, within the system's 160 pt: the state line, the silent footnote,
/// at most one row (the most urgent position; the Positions button counts them all) and the
/// buttons.
struct LiveCardBody: View {
  let state: TickrActivityAttributes.ContentState
  /// The buttons' side inset, in points: the expanded island's rounded bottom corners need one.
  var buttonsInset: CGFloat = .zero

  var body: some View {
    // One fixed layout per state, never `ViewThatFits`: a fitting choice takes all the height the
    // system offers, so the card grew to 160 pt and its margins changed from state to state.
    LiveCardStack(state: state, rows: state.rowLimit, buttonsInset: buttonsInset)
  }
}

/// The card's body with `rows` position rows: the state line beside "Updated", the rows, the silent footnote and the buttons.
struct LiveCardStack: View {
  let state: TickrActivityAttributes.ContentState
  let rows: Int
  var buttonsInset: CGFloat = .zero

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        // The age keeps its fixed width; the state line takes the rest.
        LiveStateLine(state: state)
        Spacer(minLength: Tokens.Space.s)
        if let time = state.updatedTime {
          LiveAge(word: L10n.updatedWord, dimmedWord: L10n.updatedAtWord, time: time, refresh: state.refreshWindow,
            timerWidth: Tokens.LiveActivity.cardTimerWidth,
            gap: Tokens.Space.xs)
            .font(Tokens.LiveActivity.caption)
            .foregroundStyle(Palette.textTertiary)
        }
      }
      if rows > 0 {
        LivePositions(state: state, limit: rows)
      }
      // Only what is true while the bot is silent (board PSilentFoot), else nothing.
      if state.isSilent, let footnote = state.silentFootnote {
        Text(footnote)
          .font(Tokens.LiveActivity.line)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
      }
      LiveButtons(chip: state.positions.isEmpty ? nil : state.positions.count)
        .padding(.top, Tokens.LiveActivity.buttonsGap)
        .padding(.horizontal, buttonsInset)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// The three buttons that open the app on a tab: Positions (with the open positions' count in
/// a chip, none with no position open), Chart and Activity.
struct LiveButtons: View {
  let chip: Int?

  var body: some View {
    HStack(spacing: Tokens.Space.s) {
      LiveButton(link: .positions, title: L10n.positions, chip: chip)
      LiveButton(link: .chart, title: L10n.chart)
      LiveButton(link: .activity, title: L10n.activity)
    }
  }
}

/// One of the card's buttons: a light fill, its title and its count in a chip, if it has one.
struct LiveButton: View {
  let link: AppLink
  let title: LocalizedStringResource
  var chip: Int?

  var body: some View {
    Link(destination: link.url) {
      HStack(spacing: Tokens.Space.xs) {
        Text(title)
          .fixedSize()
        if let chip {
          Text(String(chip))
            .font(Tokens.LiveActivity.caption)
            .monospacedDigit()
            .fixedSize()
            .padding(.horizontal, Tokens.Space.xs)
            .frame(minWidth: Tokens.LiveActivity.chipHeight, minHeight: Tokens.LiveActivity.chipHeight)
            .background(Capsule().fill(Palette.liveChip))
        }
      }
      .font(Tokens.LiveActivity.button)
      .foregroundStyle(Palette.textPrimary)
      // The label's room on each side is part of the button's least width: a long label (with
      // its chip) takes more than a third of the row, and the other buttons give way.
      .padding(.horizontal, Tokens.Space.s)
      .frame(maxWidth: .infinity, minHeight: Tokens.LiveActivity.buttonHeight)
      .background(RoundedRectangle(cornerRadius: Tokens.LiveActivity.buttonRadius)
        .fill(Palette.liveButton))
    }
  }
}
