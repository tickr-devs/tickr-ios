import Charts
import SwiftUI
import TickrDesign
import TickrKit

/// Overview: what the bot is doing now, its positions and protection, the day's result, and the
/// bot controls. For a recorded day it shows that day read-only.
struct OverviewView: View {
  @Environment(AppModel.self) private var model
  @State private var updates = Container.shared.appUpdates()
  @Environment(\.guestSignIn) private var guestSignIn

  /// The order in which the cards rise in as the screen appears.
  private enum Order: Int { case header = 0, result, flow, watching, positions, middle, right }

  /// Positions of the cards in the screen's `CardGrid`.
  enum Slot: Int {
    case header = 0, result, flow, watching, positions, safety, riskRoom, fastMovers, journal, guest
  }

  /// Narrowest screen, in points, with the design's three columns of cards; below it the cards
  /// sit in two columns (MainNarrow v110).
  static let threeColumnsMinWidth: CGFloat = 1040
  /// The design's column widths (CSS fr units): Watching closely over Risk room, Positions over
  /// Fast movers, Safety and the bot over the journal (Main v115, p-cardheights).
  static let columnWeights: [CGFloat] = [1, 1.4, 1]
  /// Positions beside Safety · bot on the two-column board (MainNarrow v110, 1024-point board:
  /// `grid-template-columns:minmax(0,1.15fr) minmax(0,1fr)`), and two equal columns below them.
  static let positionsSafetyWeights: [CGFloat] = [1.15, 1]
  static let twoColumnWeights: [CGFloat] = [1, 1]
  /// Padding around the cards on each side: the screen's widths above are the grid's plus twice this.
  static let padding = Tokens.Space.l
  /// Name of the cards' own coordinate space inside the scroll view: a card's place in it moves
  /// only when the cards above it change, never with the scroll offset.
  nonisolated static let contentSpace = "overview-content"
  /// Narrowest grid, in points, with the cards in two columns: two of the least grid column
  /// (`Tokens.Size.gridColumnMin`) and the gap between. Narrower (a window capped to a small
  /// display, `WindowFit`), the cards stack in one column, the Safety · bot card first after the
  /// header and the result, so its commands are reached without a sideways scroll.
  static let twoColumnsMinGridWidth: CGFloat = CardArrangement.columnsMinWidth(2)
  /// The same as a screen width: the grid and its padding.
  static let twoColumnsMinScreenWidth: CGFloat = twoColumnsMinGridWidth + padding * CardArrangement.paddedEdges
  /// Least size of the screen, in points: one column of cards and the padding; any height, the
  /// cards scroll. The window never scrolls the Overview sideways (`ScreenRoomFrame`).
  static let leastSize = CGSize(
    width: CardArrangement.columnsMinWidth(1) + padding * CardArrangement.paddedEdges, height: 0)

  /// The board for a grid `width` points wide: the arrangement `arrangements` picks for it.
  static func layout(gridWidth width: CGFloat) -> OverviewLayout {
    if width >= threeColumnsMinWidth - padding * CardArrangement.paddedEdges { return .board }
    if width >= headerBesideResultMinGridWidth { return .twoColumns }
    return width >= twoColumnsMinGridWidth ? .twoColumnsResultBelow : .oneColumn
  }

  /// Digits of a count in the sample line of the day's result: a busy day's trades.
  static let sampleDigits = 2

  /// The count the line of the day's result is measured with: `sampleDigits` nines, or as many as
  /// `trades` has. The wins and the losses never have more digits than the trades.
  static func sampleCount(trades: Int) -> Int {
    Int(String(repeating: "9", count: max(sampleDigits, String(trades).count))) ?? trades
  }

  /// Narrowest two-column grid, in points, with the day's result beside the header: the result's
  /// column (its ring and the words beside it, each on one line) and its gap, beside the wordmark
  /// and the day controls (`DayControls`) side by side, the parts of the header that never wrap.
  /// Narrower, the result is one line under it.
  static let headerBesideResultMinGridWidth: CGFloat = Tokens.Size.dayResultWidth + Tokens.Space.xl
    + Wordmark.width(height: Tokens.Size.wordmark) + Tokens.Space.m
    + DayControls.stepperWidth(today: String(localized: L10n.Common.today))

  /// The design's grid at the widest (Main, p-cardheights); two columns with the result beside the
  /// header, then one column with the Safety · bot card first after the header and the result
  /// (MainNarrow v110). The same cards in each: a resize moves them and never makes them anew.
  /// Every card is as tall as its content and the screen scrolls.
  static let arrangements: [CardArrangement] = [
    CardArrangement(minWidth: threeColumnsMinWidth - padding * CardArrangement.paddedEdges, rows: [
      headerBesideResult(Tokens.Size.dayResultWidth), single(.guest),
      single(.flow),
      // Three columns of their own (p-cardheights): every card as tall as its content, the
      // columns ending where they end; no card stretches to a neighbour's height.
      columns(columnWeights, [[.watching, .riskRoom], [.positions, .fastMovers], [.safety, .journal]]),
    ]),
    CardArrangement(minWidth: headerBesideResultMinGridWidth,
      rows: [headerBesideResult(Tokens.Size.dayResultWidth), single(.guest)] + twoColumnRows),
    CardArrangement(minWidth: twoColumnsMinGridWidth,
      rows: [single(.header), single(.result), single(.guest)] + twoColumnRows),
    CardArrangement(minWidth: 0, rows: [
      single(.header), single(.result), single(.guest), single(.safety), single(.flow), single(.positions),
      single(.watching), single(.riskRoom), single(.fastMovers), single(.journal),
    ]),
  ]

  /// The same grid on a recorded day, without the open positions and the bot's commands, which are
  /// today's alone.
  static let pastArrangements: [CardArrangement] = [
    CardArrangement(minWidth: threeColumnsMinWidth - padding * CardArrangement.paddedEdges, rows: [
      headerBesideResult(Tokens.Size.dayResultWidth), single(.guest), single(.flow),
      columns(columnWeights, [[.watching, .riskRoom], [.fastMovers], [.journal]]),
    ]),
    CardArrangement(minWidth: headerBesideResultMinGridWidth,
      rows: [headerBesideResult(Tokens.Size.dayResultWidth), single(.guest), single(.flow), pastPair]),
    CardArrangement(minWidth: twoColumnsMinGridWidth,
      rows: [single(.header), single(.result), single(.guest), single(.flow), pastPair]),
    CardArrangement(minWidth: 0, rows: [
      single(.header), single(.result), single(.guest), single(.flow), single(.watching), single(.riskRoom),
      single(.fastMovers), single(.journal),
    ]),
  ]

  private static let pastPair = columns(twoColumnWeights, [[.watching, .riskRoom], [.fastMovers, .journal]])

  /// Below the header and the result on the two-column board (MainNarrow v110, 1024 points).
  private static let twoColumnRows: [CardRow] = [
    single(.flow),
    sized(positionsSafetyWeights, [.positions, .safety]),
    single(.watching),
    sized(twoColumnWeights, [.riskRoom, .fastMovers]),
    single(.journal),
  ]

  /// The day's result in its own column `width` points wide beside the header, each at its own
  /// height.
  private static func headerBesideResult(_ width: CGFloat) -> CardRow {
    CardRow(
      columns: [
        CardColumn(width: .share(1), cards: [Slot.header.rawValue]),
        CardColumn(width: .fixed(width), cards: [Slot.result.rawValue]),
      ],
      columnGap: Tokens.Space.xl)
  }

  /// Cards side by side, each as tall as its own content (the two-column board's
  /// `align-items:start`).
  private static func sized(_ weights: [CGFloat], _ slots: [Slot]) -> CardRow {
    CardRow(columns: zip(weights, slots).map { CardColumn(width: .share($0), cards: [$1.rawValue]) })
  }

  /// Columns of cards, each as tall as its own.
  private static func columns(_ weights: [CGFloat], _ stacks: [[Slot]]) -> CardRow {
    CardRow(columns: zip(weights, stacks).map { CardColumn(width: .share($0), cards: $1.map(\.rawValue)) })
  }

  private static func single(_ slot: Slot) -> CardRow {
    CardRow(columns: [CardColumn(width: .share(1), cards: [slot.rawValue])])
  }

  /// The cards the shown day has nothing for: a recorded day's open positions and commands, and
  /// each part the bot did not record; and with an account the banner that says there is none.
  private var hidden: Set<Slot> {
    Self.hidden(live: model.isLive, watched: model.watching?.rows.count, recorded: { model.recorded($0) })
      .union(guestSignIn == nil ? [.guest] : [])
  }

  /// `hidden` of today (`live`) or of a recorded day whose parts `recorded` tells; `watched` is how
  /// many symbols it watched closely, nil until that was read.
  static func hidden(live: Bool, watched: Int?, recorded: (DayPart) -> Bool) -> Set<Slot> {
    guard !live else { return [] }
    var slots: Set<Slot> = [.positions, .safety]
    if !recorded(.screeners) { slots.insert(.flow) }
    if watched.map({ $0 == 0 }) ?? !recorded(.decisions) { slots.insert(.watching) }
    if !recorded(.symbols) { slots.insert(.fastMovers) }
    if !recorded(.events) { slots.insert(.journal) }
    return slots
  }

  /// `card`, or while the shown day has nothing for it an empty view that keeps its place in the
  /// grid's order (the arrangement leaves it out).
  @ViewBuilder private func card(_ slot: Slot, @ViewBuilder _ card: () -> some View) -> some View {
    if hidden.contains(slot) { Color.clear } else { card() }
  }

  var body: some View {
    let arrangements = (model.isLive ? Self.arrangements : Self.pastArrangements)
      .map { $0.without(Set(hidden.map(\.rawValue))) }
    // The visible width is read in the same layout pass that places the cards (no view state),
    // never a pass behind during a resize.
    GeometryReader { viewport in
      ScrollViewReader { proxy in
        ScrollView {
          CardGrid(arrangements: arrangements, spacing: Tokens.Space.l) {
            Header().rise(step: Order.header.rawValue)
            DayResult().tourTarget(.dayResult).rise(step: Order.result.rawValue)
            card(.flow) { LiveFlowCard().tourTarget(.funnel).rise(step: Order.flow.rawValue) }
            card(.watching) { WatchingCard().filling().rise(step: Order.watching.rawValue) }
            card(.positions) {
              PositionsCard().filling().tourTarget(.position).rise(step: Order.positions.rawValue).id(PositionsCard.id)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.contentSpace)).minY } action: { _ in
                  showSafetyFirstIfAsked(proxy)
                }
            }
            card(.safety) {
              SafetyCard().filling().tourTarget(.botControl).rise(step: Order.middle.rawValue).id(SafetyCard.id)
                // Also when a card above it changes height, which moves it whether or not the page's
                // content size changes. Its
                // place among the cards, not on screen: measured in the scroll view's space, the
                // scroll to the Positions card moved the Safety card, which scrolled again, a layout
                // pass after each until AppKit aborted the app ("bot.tickr.mac crashed" in the UI
                // tests, -[NSWindow _postWindowNeedsLayout] raising inside a layout pass).
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.contentSpace)).minY } action: { _ in
                  showSafetyFirstIfAsked(proxy)
                }
            }
            Group {
              RiskRoomCard().filling()
              card(.fastMovers) { FastMoversCard().filling() }
              card(.journal) { JournalCard().filling() }
            }
            .rise(step: Order.right.rawValue)
            card(.guest) { GuestBanner().rise(step: Order.flow.rawValue) }
          }
          .padding(Self.padding)
          .coordinateSpace(.named(Self.contentSpace))
          // The first-run tour's tip brings its card into view.
          .tourScroll(proxy, on: .home)
          // A journal line an event strip click marked brings itself into view.
          .environment(\.pageScroll, proxy)
          // The cards that change with the board (the day's result, Watching closely) read it
          // from the same width the grid picks its arrangement from.
          .environment(\.overviewLayout,
            Self.layout(gridWidth: viewport.size.width - Self.padding * CardArrangement.paddedEdges))
        }
        .scrollEdgeHints()
        // Also when the cards below grow (until they load, the page can be too short to bring the
        // card to the top) and when the window or its toolbar inset changes size (a display-sized
        // window lays the cards out again). Never on the scroll offset, so a scroll cannot ask
        // for another.
        .onScrollGeometryChange(for: [CGFloat].self) {
          [$0.contentSize.height, $0.containerSize.width, $0.containerSize.height, $0.contentInsets.top]
        } action: { _, _ in
          showSafetyFirstIfAsked(proxy)
        }
      }
    }
    // A newer App Store version above the cards (boards MacUpdates, IPadUpdates); without one
    // nothing shows and the cards keep the whole height.
    .safeAreaInset(edge: .top, spacing: .zero) {
      if updates.showsCard {
        UpdateAvailableCard()
          .padding([.horizontal, .top], Self.padding)
      }
    }
    // The cards wait under the launch's opening and rise as its mark flies to the header.
    .environment(\.risesHeld, !model.openingPlayed && !model.openingFlying)
    // Another day lands at once: no crossfade of one day's figures over the other's.
    .jumps(on: model.shownDay)
  }

  /// UI tests (`LayoutSweep.safetyFirst`, `LayoutSweep.positionsFirst`): the Safety · bot card
  /// or the Positions card at the top of the screen, kept there while the cards above it load, so
  /// a test clicks its commands without a scroll. The scroll runs after the layout pass that
  /// noticed the change, on the settled cards: asked inside that pass, it scrolled to where the
  /// card was before the pass (the card above the window on a display-sized window).
  private func showSafetyFirstIfAsked(_ proxy: ScrollViewProxy) {
    #if DEBUG && os(macOS)
    guard LayoutSweep.positionsFirst || LayoutSweep.safetyFirst else { return }
    let target = LayoutSweep.positionsFirst ? PositionsCard.id : SafetyCard.id
    Task { proxy.scrollTo(target, anchor: .top) }
    #endif
  }
}

/// Which of Overview's boards is shown (`OverviewView.arrangements`): the design's grid, two
/// columns, or one column (MainNarrow v110).
enum OverviewLayout {
  /// The design's three columns.
  case board
  /// Two columns, the day's result beside the header.
  case twoColumns
  /// Two columns, the header too narrow for the result beside it: the result under it on one line.
  case twoColumnsResultBelow
  /// One column.
  case oneColumn

  /// The day's result is one line under the header.
  var resultInline: Bool { self == .twoColumnsResultBelow || self == .oneColumn }
}

extension EnvironmentValues {
  /// Overview's board for the cards that change with it (`OverviewView.layout(gridWidth:)`).
  @Entry var overviewLayout = OverviewLayout.board
}

// MARK: header

private struct Header: View {
  @Environment(AppModel.self) private var model
  @Environment(\.windowFit) private var fit
  @Environment(\.openAppSettings) private var openAppSettings

  var body: some View {
    HStack(alignment: .center, spacing: Tokens.Space.l) {
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        if fit.titleBar.stepper {
          titleRow
        } else {
          // The day controls left the title bar (a window narrower than its comfortable width):
          // beside the name and its badges when they fit, else on their own line, right-aligned
          // (MainNarrow v110).
          ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Space.m) {
              titleRow
              Spacer(minLength: Tokens.Space.m)
              DayControls()
            }
            VStack(alignment: .trailing, spacing: Tokens.Space.s) {
              titleRow.frame(maxWidth: .infinity, alignment: .leading)
              DayControls()
            }
          }
        }
        // While the link is down the title bar's status line says so; the headline would only
        // repeat it in red. The one it replaces keeps its place, so nothing under it moves.
        if let alarm = model.headlineAlarm {
          PositionsAlarm(alarm, headline: model.headline).tourTarget(.headline)
        }
        if model.headlineAlarm == nil || model.headlineAddsToAlarm {
          if linkDown {
            banner(model.headlineBeforeLoss).hidden()
          } else {
            banner(model.headline)
          }
        }
      }
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// The last read of the bot failed: the connection banner speaks for the whole screen.
  private var linkDown: Bool { model.connectionState.failure != nil }

  /// The wordmark, the environment badge and, when the shown day needs a look, its verdict (mockup
  /// v191, page p-machead: the wordmark alone, no "Operator").
  private var titleRow: some View {
    // The badges go onto a second line rather than run past a narrow header (MainNarrow v110).
    WrapRow(spacing: Tokens.Space.m, lineSpacing: Tokens.Space.s) {
      // Muted while the link is down: nothing about the bot can be known, so no teal level.
      Wordmark(tone: linkDown ? .muted : .brand)
        .accessibilityAddTraits(.isHeader)
        // Hidden while the launch's opening flies its own wordmark here; shown as that one lands.
        .opacity(model.openingPlayed ? 1 : 0)
        .onGeometryChange(for: CGRect.self) { proxy in
          proxy.frame(in: .global)
        } action: { frame in
          // Only while the opening can still land here: afterwards a scroll would write the
          // model on every frame for nobody. A frame partly past the window's left edge is a
          // passing layout (an iPad's split view placing its column), never the landing.
          if !model.openingPlayed && frame.minX >= .zero {
            model.overviewMarkCentre = CGPoint(x: frame.midX, y: frame.midY)
          }
        }
      if let status = model.status {
        EnvironmentBadge(ApiText.environment(status.environment), raw: status.environment,
          accessibilityLabel: ApiText.environmentLabel(status.environment))
          .tourTarget(.environment)
      }
      // The shown day's clean-day verdict from the bot's journal, only when it needs a look
      // (mockup Main: a clean day says nothing new here).
      if let clean = model.days.first(where: { $0.day == model.shownDay })?.clean, clean.verdict == .notClean {
        CleanBadge(clean: clean)
      }
    }
  }

  /// `headline`: the live day's; a recorded day says which day it is.
  @ViewBuilder
  private func banner(_ headline: Headline) -> some View {
    let content = self.content(headline)
    // The gate badge sits with the countdown beside the headline (mockup v108), live only.
    let banner = HeadlineBanner(content.title, detail: content.detail, tone: content.tone, alarm: content.alarm,
      pulse: model.isLive ? AnyHashable(content.pulse) : nil, facts: model.isLive ? model.headlineFacts(headline) : nil)
      .tourMarked()
      .modifier(AlarmPulse(active: content.alarm))
    // A missing broker account: the headline opens Settings, where the account is chosen.
    if content.choosesAccount, let openAppSettings {
      Button { openAppSettings(.broker) } label: { banner }
        .buttonStyle(.plain)
    } else {
      banner.textSelection(.enabled)
    }
  }

  private struct Content {
    let title: String
    let detail: String?
    let tone: Tone
    let alarm: Bool
    /// A press opens Settings at the broker account card (`Headline.choosesAccount`).
    var choosesAccount = false
    /// What the dot pulses on: the title, but a stale status's age is no new event.
    let pulse: Headline.Pulse
  }

  private func content(_ headline: Headline) -> Content {
    if !model.isLive {
      let title = String(localized: L10n.Common.recordedDay(DayText.day(model.shownDay)))
      return Content(
        title: title, detail: String(localized: L10n.Overview.recordedDetail),
        tone: .highlight, alarm: false, pulse: .text(title))
    }
    return Content(title: headline.text, detail: headline.detail, tone: headline.tone,
      alarm: headline.severity == .alarm, choosesAccount: headline.choosesAccount, pulse: headline.pulse)
  }
}

/// Opens the app's Settings (the Mac's Settings window at a page, the iPad's Settings sheet at the same page). A struct, not
/// a bare closure, so the environment entry does not invalidate its readers on every update.
struct OpenAppSettingsAction {
  let run: @MainActor (SettingsTab) -> Void

  @MainActor func callAsFunction(_ tab: SettingsTab) { run(tab) }
}

extension EnvironmentValues {
  /// The screen's way to open Settings; nil where the screen has none.
  @Entry var openAppSettings: OpenAppSettingsAction?
}

/// A steady red glow around something that needs attention now. It fades in when the alarm
/// starts and out when it ends, and stays still in between: motion only on a real change.
struct AlarmPulse: ViewModifier {
  let active: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Blur radius of the glow, in points.
  static let glow: CGFloat = 10

  func body(content: Content) -> some View {
    content
      .shadow(color: active ? Palette.loss.opacity(Tokens.Opacity.medium) : .clear, radius: Self.glow)
      .animation(reduceMotion ? nil : Tokens.Motion.standard, value: active)
  }
}

/// The day's result beside the header, right-aligned (board PTodayRing, the Mac row): its caption,
/// then the ring with the figure inside and, beside it, the ring's parts in words, the closed
/// trades' wins and losses and the open positions; on the one-column board the same, leading
/// (MainNarrow v110, 640-point board).
private struct DayResult: View {
  @Environment(AppModel.self) private var model
  @Environment(\.overviewLayout) private var layout
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.figuresStand) private var stands
  /// The result as counted so far; nil before the first count, and while the result is not known.
  @State private var counted: Decimal?
  /// The day `counted` is of: another day's result lands at once, never counting through values
  /// no day had.
  @State private var countedDay: WireDate?

  /// The ring's side and line width and the gap to the words beside it, in points; the clear
  /// share of the circumference between its parts (board PTodayRing).
  static let ringSide: CGFloat = 132
  static let ringLine: CGFloat = 10
  static let ringGap: CGFloat = 14
  static let partGap = 0.012

  private var alignment: HorizontalAlignment { layout.resultInline ? .leading : .trailing }
  private var frameAlignment: Alignment { layout.resultInline ? .leading : .trailing }

  var body: some View {
    Group {
      if model.connectionState.isNeverConnected {
        // Nothing was ever read or the bot has written no status: the result is unknown, never
        // "$0.00" (mockup "no connection" v2), on screen and to VoiceOver.
        VStack(alignment: alignment, spacing: Tokens.Space.xxs) {
          CardLabel(L10n.Overview.dayResult)
          Text(verbatim: ApiText.missing)
            .font(Tokens.Typography.display)
            .foregroundStyle(Palette.textQuaternary)
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L10n.Overview.dayResultUnavailable))
      } else if model.dayPending {
        // The picked day's result is still being read: a skeleton, never "$0.00".
        VStack(alignment: alignment, spacing: Tokens.Space.xxs) {
          CardLabel(L10n.Overview.dayResult)
          Skeleton(L10n.Common.loading) { SkeletonLines(Tokens.Loading.fewLines, leadingValue: true) }
            .frame(width: Self.ringSide)
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
      } else {
        VStack(alignment: alignment, spacing: Tokens.Space.s) {
          CardLabel(L10n.Overview.dayResult)
          HStack(spacing: Self.ringGap) {
            ring
            facts
          }
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
      }
    }
    // A recorded day's own trades of the owner: a plain line under the result, never a cause
    // (the header's badge opens the causes, board DayReasons look B).
    .safeAreaInset(edge: .bottom, spacing: Tokens.Space.m) {
      if let clean = model.shownSummary?.clean {
        OwnTradesLine(clean)
      }
    }
    .onAppear { countUp() }
    .onChange(of: model.shownDayTotal) { countUp() }
    .onChange(of: model.shownDay) { countUp() }
  }

  /// The closed trades' part, then the open positions' part, each as long as its share of both
  /// and in its sign's colour; an empty track with "—" while an open position has no current
  /// price, never the closed trades alone.
  private var ring: some View {
    let parts = model.shownDayParts
    let closed = parts?.closed ?? 0
    let open = parts?.open ?? 0
    return ResultRing(fraction: parts?.closedShare ?? 0, color: Tone.result(closed).fill,
      trailing: parts?.openShare ?? 0, trailingColor: Tone.result(open).fill,
      halo: Tone.result(parts?.total ?? 0).fill, lineWidth: Self.ringLine, gap: Self.partGap) {
      VStack(spacing: Tokens.Space.xxs) {
        if model.isLive { CardLabel(L10n.Common.today) }
        if parts == nil {
          Text(verbatim: ApiText.missing)
            .font(Tokens.Typography.ringFigure)
            .foregroundStyle(Palette.textQuaternary)
            .accessibilityLabel(Text(L10n.Overview.dayResultUnavailable))
        } else {
          let total = parts?.total ?? 0
          RingFigure(Money.signedUSD(total)) {
            MoneyText(value: FigureCount.drawn(counted, of: total, stands: stands), font: $0)
          }
            .frame(maxWidth: RingFigureLimit.width(side: Self.ringSide, line: Self.ringLine))
        }
      }
    }
    .frame(width: Self.ringSide, height: Self.ringSide)
    // Drawn anew once the result has every price, so it fills once, never on from a part.
    .id(parts != nil)
    .accessibilityElement(children: .combine)
  }

  /// Beside the ring: its parts in words, the closed trades' counts, the open positions.
  private var facts: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      DayPartsLegend(model.shownDayParts,
        waiting: model.isLive ? model.todayWaitingParts : nil,
        font: Tokens.Typography.calloutMono.weight(.semibold), amount: Money.signedUSD)
      if model.dayKnown {
        dayCounts
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textTertiary)
      }
      if !model.positionSymbols.isEmpty {
        Text(L10n.Overview.openCount(model.positionSymbols.count))
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textTertiary)
      }
      if model.shownResultBeforeFees {
        // Wraps rather than cuts, in either language.
        Text(L10n.Overview.beforeFees)
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.warningText)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  /// The closed trades with their wins and losses on one line; where a longer language does not fit
  /// beside the ring, the wins and losses together under the trades, never one of them alone.
  /// A sample line decides, not the live counts, so a sale does not move the cards below; the
  /// sample is never shorter than the line it stands for.
  private var dayCounts: some View {
    let sample = OverviewView.sampleCount(trades: model.shownTradeCount)
    return ViewThatFits(in: .horizontal) {
      Text(L10n.Overview.dayCounts(sample, sample, sample))
        .hidden()
        .overlay(alignment: .leading) {
          Text(L10n.Overview.dayCounts(model.shownTradeCount, model.shownWins, model.shownLosses))
            .fixedSize()
        }
      VStack(alignment: .leading, spacing: 0) {
        Text(L10n.Trades.tradeCount(model.shownTradeCount))
        Text(L10n.Trades.winsLosses(model.shownWins, model.shownLosses))
      }
    }
  }

  private func countUp() {
    // Only today's live result counts on; a recorded day's lands at once when read.
    // The first count fills in; each later change of the live result keeps up with it.
    let sameDay = countedDay == nil || countedDay == model.shownDay
    countedDay = model.shownDay
    let motion = FigureCount.motion(counted: counted, stands: stands, entrance: Tokens.Motion.fill)
    withAnimation(sameDay && model.isLive && !reduceMotion ? motion : nil) { counted = model.shownDayTotal }
  }
}

// MARK: live flow

private struct LiveFlowCard: View {
  @Environment(AppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Accessibility id of the card, for the UI tests.
  static let id = "overview-live-flow"

  var body: some View {
    Card(model.isLive ? L10n.Flow.title : L10n.Flow.titleRecorded) {
      // The day's buys and their stops in the title row, before the time (board PFlowStopTitle,
      // variant C); in a narrow card the whole line goes under the title.
      if !model.dayPending && !model.flowPending, let stops = stopLine {
        // Nothing of the positions and stops of a bot that is silent, as on the iPhone; the line keeps
        // its place, so nothing under it moves.
        FunnelStopTitleLine(stops, live: model.isLive, current: model.isCurrent || !model.isLive) { time }
      } else {
        time
      }
    } content: {
      // The screeners' chips scrolling across the top, then the stages (mockup Main: no separate
      // latest-event line, the journal has every event). A day still being read, today's too, shows
      // a skeleton in their place, never "nothing recorded yet".
      let stale = model.flowStale
      Group {
        if model.dayPending || model.flowAwaited {
          // As tall as the chips: they come in without moving the buttons below the card.
          Skeleton(L10n.Common.loading) { FlowChipsOutline() }
        } else {
          if let chips = model.flow?.chips, !chips.isEmpty {
            FlowChips(chips: chips, moving: model.ornamentsMove(reduceMotion: reduceMotion))
          }
        }
        // A silent bot: no counts, no colours, as on the iPhone. The stages keep their height.
        let silent = model.isLive && model.botSilent
        let marks = self.marks
        let counts = FunnelCounts(flow: model.flow, symbols: model.symbols, marks: marks)
        // Made of the last counts for a silent bot too: `unknown` shows none and keeps their room.
        let stages = self.stages(counts).map { silent ? $0.unknown : $0.noted(awaited: model.flowAwaited) }
        Pipeline(stages: stages, marks: silent ? [] : marks,
          counts: silent ? FunnelCounts(flow: nil, symbols: nil) : counts,
          moving: model.isLive && !silent,
          sources: StageSources(flow: model.flow, skipped: model.skipped, watching: model.watching,
            status: model.isLive && !silent ? model.status : nil, settings: model.settings,
            checkHolds: !model.isLive || model.hearing?.holdsLastCheck != false))
      }
      .staleDimmed(stale)
      // A failed /flow read: the strip dates what the stages still show, or says there is none.
      CardStaleStrip(stale, popover: true) { [model] in await model.retry(.funnel) }
    }
    .accessibilityIdentifier(Self.id)
  }

  /// Live: a dot and the New York time of the bot's last status write, green while that status is
  /// current and the bot runs, as in the design, and grey otherwise; a recorded day says so.
  @ViewBuilder private var time: some View {
    if model.isLive, let written = model.status?.writtenAt.date {
      // A stopped bot's last status stays current for a while, so the state counts as well.
      let live = model.runsNow
      HStack(spacing: Tokens.Space.xs) {
        PulseDot(live ? Palette.profit : Palette.textQuaternary, size: Tokens.Size.dotSmall, pulsing: live,
          event: model.status?.botState)
        Text(L10n.Risk.clock(Format.marketTime(written)))
      }
      .font(Tokens.Typography.captionMono)
      .foregroundStyle(Palette.textQuaternary)
    } else {
      Text(L10n.Flow.recorded)
        .font(Tokens.Typography.captionMono)
        .foregroundStyle(Palette.textQuaternary)
    }
  }

  /// Today's symbols, each at its furthest stage.
  private var marks: [FlowMark] {
    FlowBoard.marks(flow: model.flow, skipped: model.skipped, status: model.isLive ? model.status : nil)
  }

  /// A stage's count, else the status's words for it (`FlowStages.value`).
  private func value(_ stage: SymbolStage, _ counts: FunnelCounts, words: String?) -> String? {
    FlowStages.value(count: counts.number(stage), words: words, awaited: model.flowAwaited)
  }

  private func stages(_ counts: FunnelCounts) -> [Pipeline.Stage] {
    let status = model.isLive ? model.status : nil
    let positions = status.map(Board.positions) ?? []
    // An open position whose stop is not verified outranks the day's count of verified stops.
    // A position the bot is selling is no alarm: its stop is off on purpose.
    let unprotected = status?.leastCovered
    // The one stage rule of both apps (`StatusV1.stopStageTone`): green with no position, else the
    // worst of the open and the day's stops; amber at best once the status no longer stands.
    let dayStops = (model.flow?.stops ?? []).map(\.state)
    let stopTone = status?.stopStageTone(day: dayStops, current: model.standingStatus != nil)
      ?? StopState.stageTone(open: [], day: dayStops)
    // The one rule of both apps too: amber in a close or a pause, red while the bot is stopped. A
    // recorded day keeps the stage's own colour.
    let riskTone = model.isLive
      ? Tone.risk(model.response, readFailed: model.fetchError != nil, run: model.botRun) : nil
    let reconcileText = reconcile.agrees == nil ? Palette.textQuaternary : reconcile.tone?.text
    return [
      .init(id: .screeners, name: PipelineStage.screeners.title, value: counts.number(.screeners),
        glyph: .screeners, color: PipelineStage.screeners.fill, text: PipelineStage.screeners.text),
      .init(id: .universe, name: PipelineStage.universe.title, value: counts.number(.universe), drop: counts.note(.universe),
        glyph: .universe, color: PipelineStage.universe.fill, text: PipelineStage.universe.text),
      // Quote and bars come from GET /symbols only (the flow keeps its six stages for older apps).
      .init(id: .quote, name: PipelineStage.quote.title, value: counts.number(.quote), note: model.symbolsError,
        drop: counts.note(.quote),
        glyph: .quote, color: PipelineStage.quote.fill, text: PipelineStage.quote.text),
      .init(id: .bars, name: PipelineStage.bars.title, value: counts.number(.bars), note: model.symbolsError,
        drop: counts.note(.bars),
        glyph: .bars, color: PipelineStage.bars.fill, text: PipelineStage.bars.text),
      .init(id: .strategy, name: PipelineStage.strategy.title,
        value: value(.strategy, counts, words: status.map { Format.strategy($0.strategy) }), drop: counts.note(.strategy),
        glyph: .strategy, color: PipelineStage.strategy.fill, text: PipelineStage.strategy.text),
      // The day's count, as in the design; only an entry block that needs the operator outranks
      // it. A calm pause ("not now") shows only when there is no count yet.
      .init(id: .risk, name: PipelineStage.risk.title,
        value: (status?.entryBlock?.attention == true ? String(localized: L10n.Flow.blocked) : nil)
          ?? value(.risk, counts, words: status?.entryBlock.map { _ in String(localized: L10n.Flow.waiting) }
            ?? (model.isCurrent ? String(localized: L10n.Flow.entriesAllowed) : nil)),
        drop: counts.note(.risk),
        glyph: .risk, color: riskTone?.fill ?? PipelineStage.risk.fill,
        text: riskTone?.text ?? PipelineStage.risk.text),
      .init(id: .order, name: PipelineStage.order.title,
        value: value(.order, counts, words: status.map { String(localized: L10n.Flow.closedCount($0.tradesToday.count)) }),
        drop: counts.note(.order),
        glyph: .order, color: PipelineStage.order.fill, text: PipelineStage.order.text),
      .init(id: .stop, name: PipelineStage.stop.title,
        value: unprotected.map { (status?.coverState($0) ?? $0.stop.state).title }
          ?? value(.stop, counts, words: positions.first.map { $0.stop.state.title }
            ?? status.map { _ in String(localized: L10n.Common.noPosition) }),
        glyph: .brokerStop, color: stopTone.fill, text: stopTone.text),
      .init(id: .reconcile, name: PipelineStage.reconcile.title, value: reconcile.value, note: reconcile.note,
        glyph: .reconcile, color: reconcile.tone?.fill ?? PipelineStage.reconcile.fill,
        text: reconcileText ?? PipelineStage.reconcile.text),
    ]
  }
}

extension FunnelCounts {
  /// "1,412": how many symbols reached `stage` on the shown day, grouped as every number of the
  /// apps; nil until read.
  fileprivate func number(_ stage: SymbolStage) -> String? {
    count(stage).map { Money.number(Decimal($0), fractionDigits: 0) }
  }
}

extension LiveFlowCard {
  fileprivate func flowCount(_ stage: FlowStage) -> Int? {
    model.flow?.stages.first { $0.stage == stage }?.count
  }

  fileprivate var reconcile: FlowStages.Reconcile { model.shownReconcile }

  /// The stop line's figures: the trades bought and the open positions' stops; nil before any buy.
  fileprivate var stopLine: FunnelStops? {
    FunnelStops(status: model.isLive ? model.status : nil, flow: model.flow, bought: flowCount(.order))
  }
}

extension Board.Event.Tone {
  var tickerTone: TickerItem.Tone {
    switch self {
    case .teal: return .teal
    case .green: return .green
    case .blue: return .blue
    case .amber: return .amber
    case .violet: return .violet
    case .red: return .red
    case .muted: return .muted
    }
  }

  /// The tone as a text colour, from the shared map (`Tone(_:)` in TickrDesign).
  var color: Color { TickrDesign.Tone(self).text }
}

/// The stages a setup passes through, on one line, with today's symbols as dots under the stage
/// each reached. Nothing moves on a timer: a dot flies to its new stage only when a read of the
/// bot's flow moves it there, a refused symbol drops into its stage's tray, and a stage pulses
/// once when its value changes. Hovering a stage highlights it; a click on a symbol stage opens
/// the Symbols screen on that stage's tab (every symbol, no caps); reconcile, which holds no
/// symbols, opens its detail (`StageDetailView`) in a popover anchored to it.
private struct Pipeline: View {
  /// The stages, in the order a setup passes them.
  enum StageID: Hashable {
    case screeners, universe, quote, bars, strategy, risk, order, stop, reconcile

    /// The flow stage whose symbols sit under this one; nil for quote, bars (GET /flow has no
    /// such stage) and reconcile.
    var flowStage: FlowStage? {
      switch self {
      case .screeners: .screeners
      case .universe: .universe
      case .strategy: .strategy
      case .risk: .risk
      case .order: .order
      case .stop: .stop
      case .quote, .bars, .reconcile: nil
      }
    }

    /// The stage of the detail a click opens.
    var pipeline: PipelineStage {
      switch self {
      case .screeners: .screeners
      case .universe: .universe
      case .quote: .quote
      case .bars: .bars
      case .strategy: .strategy
      case .risk: .risk
      case .order: .order
      case .stop: .stop
      case .reconcile: .reconcile
      }
    }
  }

  struct Stage: Identifiable {
    let id: StageID
    let name: LocalizedStringResource
    /// nil = the API does not report this stage yet, or the bot is silent (`unknown`).
    let value: String?
    /// Why the value is missing (a failed read, a silent bot), shown as its tooltip; nil = the API
    /// does not report it.
    var note: String?
    /// The small line under the value: how many the stage dropped and how many wait there
    /// ("−7 · 5 wait"), or the day's buys ("8 buys").
    var drop: String?
    /// The value and the line under it that a silent bot took away, for their room alone (each can
    /// take two lines): the cards below stay.
    var keptValue: String?
    var keptDrop: String?
    /// The stage's line glyph, as on the board.
    let glyph: DesignGlyph
    /// Fill colour of the stage (ring, glow) and the colour of its name.
    let color: Color
    let text: Color

    /// The stage while the bot is silent and nothing about it is known to hold: its name and glyph,
    /// grey, with no value. The value and the line under it keep their room.
    var unknown: Stage {
      Stage(id: id, name: name, value: nil, note: String(localized: L10n.Bot.notAnswering), keptValue: value,
        keptDrop: drop, glyph: glyph, color: Palette.textQuaternary, text: Palette.textQuaternary)
    }

    /// The stage with why its value is missing while the day's flow is `awaited` (`FlowStages.note`).
    func noted(awaited: Bool) -> Stage {
      var stage = self
      stage.note = FlowStages.note(note, awaited: awaited)
      return stage
    }
  }

  let stages: [Stage]
  /// Today's symbols, each at its furthest stage (FlowBoard).
  let marks: [FlowMark]
  let counts: FunnelCounts
  /// The shown day is today: a stage whose value changes pulses once. On a past day nothing moves.
  let moving: Bool
  /// What the stages' details are built from (`StageDetail`).
  let sources: StageSources
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Namespace private var board
  /// The stage under the pointer, highlighted.
  @State private var hovered: StageID?
  /// The stage whose detail popover is open (reconcile only).
  @State private var open: StageID?
  /// The stages stand on one line (`StageRows`), so a cascade can run along their rings.
  @State private var oneLine = true
  /// The last cascade the stages' values played, and a count of them.
  @State private var cascade = FunnelCascade(old: [], new: [])
  @State private var cascades = 0
  @Environment(AppModel.self) private var model

  /// Most dots a stage shows, on one row (PFunnelMotion); the rest are counted ("+404 more").
  static let poolCap = 7
  /// Blur of the soft glow around a reporting stage, in points.
  static let stageGlow: CGFloat = 9
  /// Blur of the glow around a stage under the pointer or with its detail open, in points.
  static let stageGlowHovered: CGFloat = 16

  var body: some View {
    // Read here, on the main actor: the geometry closure below is Sendable.
    let least = leastCellWidth
    // One row of stages while each keeps its ring and its longest word whole; else rows of five
    // and four (MainNarrow v110), so a name breaks only between its words. The track runs from
    // the centre of the first row's first ring to its last one's.
    StageRows(leastCellWidth: least, trackHeight: Tokens.Stroke.bold, trackY: Self.ringCentre) {
      Capsule().fill(Palette.separatorStrong)
      ForEach(stages) { stage in
        column(stage)
      }
    }
    // A status update that changes stages cascades along their rings (`FunnelCascade`, board
    // PFunnelMotion A), while the stages stand on one line; wrapped in rows, each ring waves alone.
    .overlay(alignment: .top) {
      if oneLine {
        FunnelCascadeLine(colors: stages.map(\.color), ringSide: Tokens.Size.stage, line: .cells,
          cascade: cascade, event: cascades)
          .frame(height: Self.ringBand)
      }
    }
    .onGeometryChange(for: Bool.self) { proxy in
      StageRows.perRow(count: stages.count, width: proxy.size.width, leastCellWidth: least) == stages.count
    } action: { oneLine = $0 }
    .onChange(of: stages.map(\.value)) { old, new in
      guard moving else { return }
      let next = FunnelCascade(old: old, new: new)
      guard !next.isEmpty else { return }
      cascade = next
      cascades += 1
    }
    // A dot's flight is the change of its mark between two reads, never a loop.
    .animation(reduceMotion ? nil : Tokens.Motion.standard, value: marks)
  }

  /// How far down a stage column its ring's centre is, in points (the column's top padding and
  /// half the ring).
  static let ringCentre = Tokens.Size.stage / 2 + Tokens.Space.xs
  /// The band the cascade line is drawn in, in points: the column's top padding, the ring and as
  /// much again below it, so the band's middle is the ring's centre (`ringCentre`).
  static let ringBand = Tokens.Space.xs + Tokens.Size.stage + Tokens.Space.xs

  private var leastCellWidth: CGFloat {
    // A silent bot's hidden values too: without them the stages could stand in fewer rows.
    StageRows.leastCellWidth(names: stages.map { String(localized: $0.name) },
      values: stages.compactMap { $0.value ?? $0.keptValue })
  }

  /// A stage as a button: hovering highlights it, a click opens its symbols (or reconcile's detail).
  private func column(_ stage: Stage) -> some View {
    let lit = hovered == stage.id || open == stage.id
    return Button {
      if let tab = SymbolsTab(stage.id.pipeline) {
        withAnimation(reduceMotion ? nil : Tokens.Motion.standard) { model.symbolsTab = tab }
      } else {
        open = stage.id
      }
    } label: {
      columnBody(stage, lit: lit)
        .padding(.vertical, Tokens.Space.xs)
        .background {
          RoundedRectangle(cornerRadius: Tokens.Radius.medium)
            .fill(stage.color.opacity(lit ? Tokens.Opacity.wash : 0))
        }
        .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.medium))
    }
    .buttonStyle(.plain)
    .linkPointer()
    .onHover { inside in
      if inside {
        hovered = stage.id
      } else if hovered == stage.id {
        hovered = nil
      }
    }
    .animation(reduceMotion ? nil : Tokens.Motion.quick, value: lit)
    .popover(isPresented: Binding(get: { open == stage.id }, set: { if !$0 { open = nil } }), arrowEdge: .bottom) {
      StageDetailView(name: stage.name, color: stage.color, detail: StageDetail.make(stage.id.pipeline, from: sources))
    }
    .frame(maxWidth: .infinity)
    .accessibilityLabel(Text(stage.name))
    .accessibilityValue(Text(verbatim: stage.value ?? Format.missing))
    .accessibilityHint(Text(L10n.Flow.stageDetailsHint))
  }

  private func columnBody(_ stage: Stage, lit: Bool) -> some View {
    let reported = stage.value != nil
    let strength = reported ? 1 : Tokens.Opacity.faint
    return VStack(spacing: Tokens.Space.xs) {
      ZStack {
        Circle().fill(Palette.surface)
        // The design's tint: the stage colour over the card, stronger under the pointer.
        Circle().fill(stage.color.opacity((lit ? Tokens.Opacity.faint : Tokens.Opacity.glow) * strength))
        Circle().strokeBorder(stage.color.opacity(lit ? 1 : strength), lineWidth: Tokens.Stroke.bold)
        DesignGlyphView(stage.glyph, side: Tokens.Size.stageGlyph)
          .foregroundStyle(stage.color.opacity(reported || lit ? 1 : Tokens.Opacity.border))
      }
      .frame(width: Tokens.Size.stage, height: Tokens.Size.stage)
      .shadow(color: reported || lit ? stage.color.opacity(lit ? Tokens.Opacity.medium : Tokens.Opacity.faint) : .clear,
        radius: lit ? Self.stageGlowHovered : Self.stageGlow)
      // Wrapped in rows (a narrow window), each ring waves alone when its value changes.
      .eventPulse(Circle(), color: stage.color, scale: Tokens.Motion.funnelWaveScale,
        event: reported && moving && !oneLine ? stage.value : nil)
      // The same rows in every column, so they line up across the stages (PFunnelMotion): name,
      // value, "−N", one row of dots, "+N more"; a row a stage has nothing for stays empty.
      Text(stage.name)
        .textCase(.uppercase)
        .font(Tokens.Typography.annotationBold)
        .tracking(Tokens.Typography.labelTracking)
        .foregroundStyle(reported ? stage.text : Palette.textQuaternary)
      if let value = stage.value {
        Text(verbatim: value)
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textTertiary)
          .contentTransition(.numericText())
      } else {
        Text(verbatim: stage.keptValue ?? Format.missing)
          .hidden()
          .overlay(alignment: .top) {
            Text(verbatim: Format.missing)
              .foregroundStyle(Palette.textQuaternary)
              .plainTip(stage.note ?? String(localized: L10n.Flow.notReported))
          }
          .font(Tokens.Typography.annotation)
      }
      outLine(stage)
      let here = stage.id.flowStage.map { flowStage in
        FlowMark.problemsFirst(marks.filter { $0.stage == flowStage && !$0.refused })
      } ?? []
      // A stop dot is green unless its own stop is waiting or unconfirmed: one unprotected
      // position reddens the stage, never the day's other stops. Nor does what holds up buying
      // now recolour the symbols that passed the risk check.
      pool(here, color: stage.id.flowStage == .stop ? Palette.profit
        : stage.id == .risk ? PipelineStage.risk.fill : stage.color)
      Text(L10n.Flow.more(max(here.count - Self.poolCap, 0)))
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
        .opacity(here.count > Self.poolCap ? 1 : 0)
        .accessibilityHidden(here.count <= Self.poolCap)
    }
    .frame(maxWidth: .infinity)
  }

  /// What explains the next count ("−7 · 5 wait"), the symbols left out and why on hover;
  /// an empty row when none.
  @ViewBuilder
  private func outLine(_ stage: Stage) -> some View {
    let here = SymbolStage(rawValue: stage.id.pipeline.rawValue)
    let line = PartsText(verbatim: stage.drop ?? stage.keptDrop ?? FunnelCounts.sampleNote)
      .multilineTextAlignment(.center)
      .font(Tokens.Typography.annotation)
      .foregroundStyle(stage.id == .risk ? Palette.seriesATRText : Palette.textQuaternary)
      .contentTransition(.numericText())
      .opacity(stage.drop == nil ? 0 : 1)
      .accessibilityHidden(stage.drop == nil)
    if let here, counts.dropped(here) != nil {
      line.hint(made: { Text(verbatim: Self.leftOut(counts.leftOut(here))) })
    } else {
      line
    }
  }

  /// The symbols the line counts, one a row, each with why.
  private static func leftOut(_ symbols: [(symbol: String, why: String?)]) -> String {
    symbols.map { [$0.symbol, $0.why].compactMap { $0 }.joined(separator: Format.itemSeparator) }
      .joined(separator: Format.lineSeparator)
  }

  /// The symbols whose furthest stage this is, as one row of at most `poolCap` dots under the
  /// stage's figures; a row as tall as a dot when there are none.
  private func pool(_ here: [FlowMark], color: Color) -> some View {
    HStack(spacing: Tokens.Space.xs) {
      ForEach(here.prefix(Self.poolCap)) { mark in
        MarkDot(mark: mark, color: color)
          .matchedGeometryEffect(id: mark.id, in: board)
          .transition(.scale(scale: Tokens.Motion.enterScale).combined(with: .opacity))
      }
    }
    .frame(minHeight: Tokens.Size.flowMark)
  }
}

/// One symbol on the live flow: filled in its stage's colour, amber while its broker stop waits,
/// red when it was never confirmed. Hover names it and why.
private struct MarkDot: View {
  let mark: FlowMark
  let color: Color

  var body: some View {
    let fill: Color = switch mark.tone {
    case .normal: color
    case .pending: Palette.warning
    case .alarm: Palette.loss
    }
    Circle().fill(fill)
      .frame(width: Tokens.Size.flowMark, height: Tokens.Size.flowMark)
      .hint(verbatim: [mark.id, mark.note].compactMap { $0 }.joined(separator: Format.lineSeparator))
      .accessibilityLabel(Text(verbatim: mark.id))
  }
}

// MARK: positions

private struct PositionsCard: View {
  @Environment(AppModel.self) private var model
  @State private var selected: String?
  /// The working entry whose chip is chosen (mockup v162), by symbol; nil shows a position.
  @State private var selectedEntry: String?

  var body: some View {
    let rows = model.positions
    let entries = model.entryRows
    // A chosen entry's chip wins; with no position open the first entry is shown.
    let entry = entries.first(where: { $0.symbol == selectedEntry }) ?? (rows.isEmpty ? entries.first : nil)
    let shown = entry == nil ? rows.first(where: { $0.id == selected }) ?? rows.first : nil
    let closeAll = closeAllShown
    let tabbed = rows.count + entries.count > 1 && model.stoppedPositions == nil
    let cancel = model.stoppedPositions == nil && entry?.phase != .cancelled ? entry : nil
    Card(title) {
      // Close all is about every position: beside their count, never in one position's detail.
      if closeAll {
        BotCommandCard(action: .closeAll, place: .window, compact: CommandCardText.closeAllShort)
          .fixedSize()
          .tourTarget(.closePositions)
      } else if let cancel, !tabbed {
        CancelEntryButton(row: cancel)
      }
    } content: {
      if closeAll { CommandNoteLine(.command(BotAction.closeAll.command)) }
      if tabbed {
        // One tab per open position with its result, as in the design, then one dashed chip per
        // working entry (mockup v162); a single position or entry alone needs none.
        // A tab never wraps or cuts its words (five positions stacked
        // "+$17.42" one character per line): when the results do not fit, the tabs show the
        // symbols alone, tinted by their result; when even those do not, they scroll sideways.
        HStack(spacing: Tokens.Space.s) {
          ViewThatFits(in: .horizontal) {
            tabs(rows, entries, shown: shown, entry: entry, results: true)
            tabs(rows, entries, shown: shown, entry: entry, results: false)
            ScrollView(.horizontal) { tabs(rows, entries, shown: shown, entry: entry, results: false) }
              .withoutScrollIndicators()
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          // Cancel entry for the entry shown (mockups v160, v162).
          if let cancel { CancelEntryButton(row: cancel) }
        }
      }
      if let stopped = model.stoppedPositions {
        // Bot stopped with positions open (boards Main, MainNarrow): the stopped bot's last
        // knowledge of them, in place of the live position view, with Start bot.
        StoppedPositionsPanel(stopped) { OverviewStartButton() }
      } else if let entry {
        WorkingEntryPanel(row: entry)
          .id(WorkingEntryPanel.idPrefix + entry.symbol)
          .transition(.opacity.combined(with: .scale(scale: PositionsCard.switchScale)))
      } else if let row = shown {
        PositionDetail(row: row, status: model.status, isTourClose: !closeAll)
          .id(row.id)
          .transition(.opacity.combined(with: .scale(scale: PositionsCard.switchScale)))
      } else {
        EmptyPositions()
      }
    }
    .animation(Tokens.Motion.standard, value: selected)
    .animation(Tokens.Motion.standard, value: selectedEntry)
    .animation(Tokens.Motion.standard, value: entries)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(Self.id)
  }

  /// Close all has its place: the bot holds positions, and it sells more than the one shown.
  private var closeAllShown: Bool {
    !model.positions.isEmpty && model.stoppedPositions == nil && model.closeAllStands
  }

  /// Accessibility id of the card, for the UI tests.
  static let id = "overview-positions"

  /// Scale a position's detail starts from when the selection changes.
  static let switchScale = 0.98

  /// The positions' tabs then the working entries' chips, in one row at their own width, the
  /// tabs with or without their results.
  private func tabs(
    _ rows: [PositionRow], _ entries: [EntryRow], shown: PositionRow?, entry: EntryRow?, results: Bool
  ) -> some View {
    HStack(spacing: Tokens.Space.s) {
      ForEach(rows) { row in
        PositionTab(row: row, status: model.status, current: model.standingStatus != nil,
          selected: row.id == shown?.id, showsResult: results) {
          selected = row.id
          selectedEntry = nil
        }
      }
      ForEach(entries) { row in
        EntryTab(row: row, selected: row.symbol == entry?.symbol) { selectedEntry = row.symbol }
      }
    }
    .fixedSize()
  }

  private var title: LocalizedStringResource {
    if model.connectionState.isNeverConnected || !model.dayKnown { return L10n.Position.titleUnknown }
    let count = model.positions.count
    if let limit = model.settings?.risk.maxOpenPositions {
      return L10n.Position.titleOfLimit(count, limit)
    }
    return L10n.Position.title(count)
  }
}

/// A position's tab on the Positions card: its symbol and open result, outlined when shown.
private struct PositionTab: View {
  let row: PositionRow
  /// The status the position was read from, never the model's latest: a sold position's tab fades out
  /// with its old position, whose stop is off, and the next status no longer has its close, so the
  /// two together would flash a missing stop.
  let status: StatusV1?
  /// Whether that status still stands; a silent bot's last one proves no stop.
  let current: Bool
  let selected: Bool
  /// Whether the open result is written beside the symbol; without it the symbol takes its colour.
  let showsResult: Bool
  let action: () -> Void

  var body: some View {
    let said = status?.stopSaid(row.position, current: current)
    Button(action: action) {
      HStack(spacing: Tokens.Space.xs) {
        StopDot(said?.state ?? row.position.stop.state)
        if showsResult || row.unrealized == nil {
          SymbolText(row.position.symbol).foregroundStyle(Palette.textPrimary)
        } else if let value = row.unrealized {
          SymbolText(row.position.symbol).foregroundStyle(Palette.result(value))
        }
        if showsResult, let value = row.unrealized {
          Text(verbatim: Money.signedUSD(value)).foregroundStyle(Palette.result(value))
        }
      }
      .fixedSize()
    }
    .buttonStyle(.chip(selected: selected))
    // The dot's state in words, as the iPhone's position tab says it; the result too, which the
    // narrow tab may not write.
    .accessibilityValue(Text(verbatim: [said?.title ?? Board.stopStateTitle(row.position.stop.state),
      row.unrealized.map(Money.signedUSD)].compactMap { $0 }.joined(separator: Format.itemSeparator)))
    .tip(Text(verbatim: row.unrealized.map(Money.signedUSD) ?? row.position.symbol))
  }
}

/// A working entry's chip beside the positions' tabs (mockup v162): dashed, its dot pulsing while
/// the order works, "QRST · entry".
private struct EntryTab: View {
  let row: EntryRow
  let selected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: Tokens.Space.xs) {
        EntryDot(row.phase)
        SymbolText(row.symbol).foregroundStyle(Palette.textPrimary)
        Text(verbatim: Format.itemSeparator.trimmingCharacters(in: .whitespaces))
          .foregroundStyle(Palette.textTertiary)
        Text(EntryText.chipWord).foregroundStyle(Palette.textTertiary)
      }
      .fixedSize()
    }
    .buttonStyle(.chip(selected: selected, dashed: true))
    .accessibilityLabel(Text(EntryText.chipLabel(row.symbol)))
    .accessibilityIdentifier(Self.idPrefix + row.symbol)
  }

  /// Accessibility id prefix of an entry's chip, for the UI tests.
  static let idPrefix = "entry-tab-"
}

/// The selected position (mockup p-poschart, variant C): the symbol over the open result with the
/// stop's protection beside them, the price since the fill across the card with the time under it
/// and the entry, stop and now labels right of it, the size, the price now with its R and the most
/// it can lose as three tiles, then "Close ABCD".
private struct PositionDetail: View {
  @Environment(AppModel.self) private var model
  let row: PositionRow
  /// The status the position was read from, never the model's latest: a sold position's card fades out
  /// with its old position, whose stop is off, and the next status no longer has its close, so the
  /// two together would flash a missing stop.
  let status: StatusV1?
  /// Without Close all in the header this position's Close is what the tour's Close tip lights.
  let isTourClose: Bool

  /// Accessibility id prefix of the position's close button.
  static let closePrefix = "position-close-"
  /// The width of the close's steps beside the symbol, in points: as wide as three step labels
  /// need. Where that does not fit beside the open result, the steps take a row of their own.
  static let closeWidth: CGFloat = 330

  /// The close whose steps stand in place of this position's stop.
  private var closing: PositionCloseV1? { status?.closeSteps(row.position) }
  /// Whether the bot has a close of this position, its steps shown or not.
  private var closeAsked: Bool { status?.close(of: row.position.symbol) != nil }
  /// The broker holds none of this position: it asks whether it was sold by hand.
  private var soldElsewhere: PositionMismatchV1? {
    status?.mismatch(of: row.position.symbol).flatMap { $0.brokerHoldsNone ? $0 : nil }
  }
  /// The held answer "I sold it" for this position is on its way or done.
  private var answering: Bool { model.phase(.soldByHand(symbol: row.position.symbol)) != .ready }

  /// Whether this position's question was answered "I did not sell it" (kept by the model, so it
  /// outlives this detail; `HandSaleAnswers`).
  private var keptOpen: Binding<Bool> {
    let symbol = row.position.symbol
    return Binding { model.handSale.isKept(symbol) } set: { model.handSale.set(symbol, kept: $0) }
  }

  var body: some View {
    let symbol = row.position.symbol
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      titleRow
      chart
      tiles
      // Close this position, as the library's held card. It keeps its place while its close works or
      // is stuck, so nothing takes it under a press. Once the broker holds none of the position there is
      // nothing to sell: the question whether it was sold by hand stands there with both answers
      // instead, until the answer is "I did not sell it".
      CommandColumns(columns: BotControls.columns) {
        let card = model.closeCard(symbol)
        if !closeAsked, soldElsewhere != nil, card.symbol == symbol {
          // Once sent, the held answer stays with its progress.
          if !keptOpen.wrappedValue || answering {
            HandSaleChoice(kept: keptOpen, answering: answering) {
              BotCommandCard(action: .soldByHand(symbol: symbol), place: .window)
            }
          }
        } else {
          BotCommandCard(action: .flatten(symbol: card.symbol), place: .window, identifier: Self.closePrefix + card.symbol,
            close: card)
            // Another position is another card, and so is the same symbol bought again: a hold begun
            // on one never ends on the other.
            .id(model.desk.tradeID(card))
            .transition(.identity)
        }
      }
      .background { if isTourClose { Color.clear.tourTarget(.closePositions) } }
    }
    .animation(Tokens.Motion.standard, value: closing)
    .animation(Tokens.Motion.standard, value: closeAsked)
    .animation(Tokens.Motion.standard, value: soldElsewhere)
    // The question comes and goes with "I did not sell it" and "Ask again".
    .animation(Tokens.Motion.standard, value: keptOpen.wrappedValue)
  }

  /// The symbol over the open result on the left; the stop's protection on the right, or on a row
  /// of its own where the card is too narrow for both whole.
  private var titleRow: some View {
    ViewThatFits(in: .horizontal) {
      // The close's steps are taller than the stop's pill: the symbol then stays at the top.
      HStack(alignment: closing == nil && soldElsewhere == nil ? .bottom : .top, spacing: Tokens.Space.m) {
        result
        Spacer(minLength: Tokens.Space.s)
        protection(width: Self.closeWidth)
      }
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        result
        protection(width: .infinity)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private var result: some View {
    VStack(alignment: .leading, spacing: 0) {
      SymbolText(row.position.symbol)
        .font(Tokens.PositionChart.symbolFont)
        .foregroundStyle(Palette.textPrimary)
      Group {
        if let value = row.unrealized {
          Text(verbatim: Money.signedUSD(value)).foregroundStyle(Palette.result(value))
        } else {
          Text(verbatim: Format.missing).foregroundStyle(Palette.textQuaternary)
        }
      }
      .font(Tokens.PositionChart.resultFont)
      .contentTransition(.numericText())
      .hint(L10n.Position.unrealized)
    }
    .fixedSize(horizontal: true, vertical: false)
  }

  /// What protects the position now: its stop, the steps of the close that released it on purpose,
  /// or, once the broker holds none of it, that heading and both share counts. The question whether it
  /// was sold by hand stands with the commands (`HandSaleChoice`).
  @ViewBuilder
  private func protection(width: CGFloat) -> some View {
    if let closing {
      CloseProgress(closing, quantity: row.quantity)
        .padding(.horizontal, Tokens.Space.m)
        .padding(.vertical, Tokens.Space.s)
        .frame(idealWidth: Self.closeWidth, maxWidth: width)
        .background((closing.step == .refused || closing.step == .notFilled ? Palette.loss : Palette.warning)
          .opacity(Tokens.Opacity.wash),
          in: RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous))
        .transition(.opacity)
    } else if let soldElsewhere {
      HandSaleQuestion(soldElsewhere, kept: keptOpen)
        .padding(.horizontal, Tokens.Space.m)
        .padding(.vertical, Tokens.Space.s)
        .frame(idealWidth: Self.closeWidth, maxWidth: width)
        .background(Palette.warning.opacity(Tokens.Opacity.wash),
          in: RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous))
        .transition(.opacity)
    } else {
      stop
    }
  }

  /// The price since the fill across the card; it opens the Chart on the position.
  private var chart: some View {
    let points = row.points
    return ChartLink(row.position.symbol) {
      Group {
        if points.count > 1, let last = points.last {
          PositionPriceChart(points: points, entry: row.entry, stop: row.stop, live: row.price != nil,
            entryLabel: Text(L10n.Position.entryLevel(Money.price(row.entry))),
            stopLabel: row.stop.map { Text(L10n.Position.stopLevel(Money.price($0))) },
            nowLabel: Text(L10n.Position.nowLevel(Money.price(last.price))))
        } else {
          Text(L10n.Position.waitingForBars)
            .font(Tokens.Typography.caption)
            .foregroundStyle(Palette.textQuaternary)
            .frame(maxWidth: .infinity)
            .frame(height: Tokens.PositionChart.height)
            .background(Palette.surfaceSunken,
              in: RoundedRectangle(cornerRadius: Tokens.PositionChart.radius, style: .continuous))
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(L10n.Position.chartLabel))
    }
  }

  /// Shares, Now and Max loss as three equal tiles.
  private var tiles: some View {
    let stale = row.isStale
    let price = (row.price ?? row.latestClose).map { Format.price($0) } ?? Format.missing
    let result = (stale ? row.latestResultR : row.resultR).map(Risk.text) ?? Format.missing
    let nowCaption = stale ? row.lastBarAt.map { Text(L10n.Position.lastBarCloseAt(Format.marketMinute($0))) }
      ?? Text(L10n.Position.lastBarClose) : Text(L10n.Position.now)
    let maxLoss = Risk.plannedLoss(entry: row.entry, stop: row.stop, quantity: row.quantity).map(Money.usd)
    return HStack(alignment: .top, spacing: Tokens.Space.s) {
      tile(Text(L10n.Position.sharesTile),
        value: String(localized: L10n.Position.quantityAt(Format.quantity(row.quantity), Format.price(row.entry))))
      tile(nowCaption, value: price, then: result, muted: stale)
        .plainTip(stale ? row.lastBarAt.map { L10n.Position.staleHelp(Format.marketMinute($0)) }
          ?? L10n.Position.lastBarClose : L10n.Position.now)
      tile(Text(L10n.Position.maxLossTile), value: maxLoss ?? Format.missing)
        .plainTip(L10n.Position.maxLossHelp)
    }
  }

  /// A caption over its figure in a sunken tile; a long figure wraps rather than being cut. A second
  /// figure (`then`) stands after a dot, or under the first without the dot when the line is too short.
  private func tile(_ caption: Text, value: String, then: String? = nil, muted: Bool = false) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      caption
        .font(Tokens.PositionChart.tileCaption)
        .foregroundStyle(Palette.textTertiary)
      Group {
        if let then {
          ViewThatFits(in: .horizontal) {
            Text(verbatim: [value, then].joined(separator: Format.itemSeparator))
            VStack(alignment: .leading, spacing: 0) {
              Text(verbatim: value)
              Text(verbatim: then)
            }
          }
        } else {
          Text(verbatim: value)
        }
      }
      .font(Tokens.PositionChart.tileValue)
      .foregroundStyle(muted ? Palette.textQuaternary : Palette.textPrimary)
      .contentTransition(.numericText())
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .padding(Tokens.Space.s)
    .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Tokens.PositionChart.radius, style: .continuous))
    .accessibilityElement(children: .combine)
  }

  /// The stop's glyph, "Protected" once the broker confirmed it (else the stop's state) and its price.
  /// A silent bot's working stop is amber, with the time of its last check.
  private var stop: some View {
    let state = row.position.stop.state
    let old = state.isProtected && model.standingStatus == nil
    let said = old ? status?.stopSaid(row.position, current: false) : nil
    return HStack(spacing: Tokens.Space.s) {
      StopGlyph(state: state, symbol: row.position.symbol, price: row.position.stop.price, style: .compact, said: said)
      VStack(alignment: .leading, spacing: 0) {
        Group {
          if state == .verified && !old {
            Text(L10n.Position.protected)
          } else {
            Text(verbatim: old ? model.stopTitle(row.position) : state.title)
          }
        }
        .font(Tokens.Typography.caption.weight(.semibold))
        .foregroundStyle((said?.state ?? state).tone.text)
        Text(L10n.Position.stopLevel(Format.price(row.stop)))
          .font(Tokens.Typography.captionMono)
          .foregroundStyle(Palette.textTertiary)
      }
      .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }
}

extension AppModel {
  /// `StopState.title` of a position's stop, or "Closing" while the bot sells the position, or when the
  /// broker's stop was last checked once the bot is silent.
  func stopTitle(_ position: Position) -> String {
    Self.stopTitle(position, in: status, current: standingStatus != nil)
  }

  static func stopTitle(_ position: Position, in status: StatusV1?, current: Bool) -> String {
    if let status, status.isClosing(position.symbol) { return String(localized: CloseStepText.closing) }
    guard let status, !current, position.stop.state == .verified else { return position.stop.state.title }
    return String(localized: L10n.Stop.checked(status.freshness.lastBrokerReadAt.map { ClockText.seconds($0.date) }
      ?? Format.missing))
  }

  /// The state a position's stop is coloured by (`StatusV1.stopSaid`): amber once the bot is silent.
  func stopTone(_ position: Position) -> StopState {
    status?.stopSaid(position, current: standingStatus != nil).state ?? position.stop.state
  }
}

extension StopState {
  /// "Stop ✓", "No stop": the protection of a position, in the person's language.
  var title: String {
    switch self {
    case .verified: return String(localized: L10n.Stop.verified)
    case .pending: return String(localized: L10n.Stop.pending)
    case .missing: return String(localized: L10n.Stop.missing)
    case .unknown: return String(localized: L10n.Stop.unknown)
    case .watched: return String(localized: L10n.Stop.watched)
    }
  }
}

private struct EmptyPositions: View {
  @Environment(AppModel.self) private var model

  /// Size of the radar, and the least height of the empty state, in points.
  static let radar: CGFloat = 120
  static let minHeight: CGFloat = 200

  var body: some View {
    HStack(spacing: Tokens.Space.xl) {
      Radar().frame(width: Self.radar, height: Self.radar)
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        Group {
          if !model.dayKnown {
            Text(L10n.Risk.entriesUnknown)
          } else {
            Text(L10n.Position.noPosition)
          }
        }
        .font(Tokens.Typography.title3Strong)
        Group {
          if model.isCurrent, let block = model.status?.entryBlock {
            // Paused, stopped or closed for entries: the bot's reason, as on the iPhone.
            Text(verbatim: ApiText.entryBlock(block))
          } else if model.waitsForSetup {
            Text(L10n.Position.waitingForSetup)
          } else {
            // Without a status of now, or with a bot that does not run, nobody waits for a setup:
            // what the bot's state is, as the headline says it.
            if model.dayKnown { Text(verbatim: model.headline.text) }
          }
        }
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textTertiary)
      }
      Spacer()
    }
    // Fills the card the row stretches, centred in it, never a band of blank under the words.
    .frame(maxWidth: .infinity, minHeight: Self.minHeight, maxHeight: .infinity)
  }
}

/// An own entry order working with nothing filled (mockups v160, v162), the one shown: in place
/// of the empty state, or of a position's detail when its chip is chosen. A ring with the order's
/// state (a clock while it works, a spinner while its cancel is on its way, a tick once the broker
/// cancelled it) beside its words; its Cancel entry sits in the card's header.
private struct WorkingEntryPanel: View {
  let row: EntryRow

  /// Size of the ring and its inner dashed ring's inset, in points.
  static let ring: CGFloat = 120
  static let ringInset: CGFloat = 20
  /// Size of the inner ring's dashes, in points.
  static let dash: [CGFloat] = [4, 4]

  var body: some View {
    HStack(spacing: Tokens.Space.xl) {
      ring(row)
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        HStack(spacing: Tokens.Space.s) {
          EntryDot(row.phase)
          SymbolText(row.symbol)
            .font(Tokens.Typography.figure)
            .foregroundStyle(Palette.textPrimary)
        }
        EntryFacts(row)
      }
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(Self.idPrefix + row.symbol)
    // Fills the card the row stretches, centred in it, as the empty state does.
    .frame(maxWidth: .infinity, minHeight: EmptyPositions.minHeight, maxHeight: .infinity)
  }

  /// Accessibility id prefix of an entry's row, for the UI tests.
  static let idPrefix = "working-entry-"

  private func ring(_ row: EntryRow) -> some View {
    let color = EntryLook.color(row.phase)
    return ZStack {
      Circle().fill(Palette.surfaceSunken)
      Circle().strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin)
      Circle()
        .stroke(color.opacity(Tokens.Opacity.border), style: StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Self.dash))
        .padding(Self.ringInset)
      switch row.phase {
      case .working:
        Image(systemName: EntryLook.workingSymbol).font(Tokens.Typography.symbolLarge).foregroundStyle(color)
      case .cancelling:
        Spinner()
      case .cancelled:
        Image(systemName: EntryLook.doneSymbol).font(Tokens.Typography.symbolLarge).foregroundStyle(Palette.profitText)
      }
    }
    .frame(width: Self.ring, height: Self.ring)
    .accessibilityHidden(true)
  }
}

/// A radar sweep with two blips while the bot scans for setups (ornament, as on the design).
private struct Radar: View {
  @Environment(AppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.scenePhase) private var scenePhase

  /// Rings, as a share of the radar's radius.
  static let rings = [1.0, 2.0 / 3, 1.0 / 3]
  /// Width of the sweep's tail.
  static let sweep = Angle.degrees(90)

  var body: some View {
    ZStack {
      ForEach(Self.rings, id: \.self) { scale in
        Circle().stroke(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin).scaleEffect(scale)
      }
      // Core Animation turns the sweep (see RadarSweep).
      RadarSweep(
        color: Palette.accent.opacity(Tokens.Opacity.border), width: Self.sweep,
        blips: [Palette.highlight, Palette.accent],
        turning: model.ornamentsMove(reduceMotion: reduceMotion),
        active: scenePhase == .active)
        .allowsHitTesting(false)
    }
    .accessibilityHidden(true)
  }
}

// MARK: safety and bot

private struct SafetyCard: View {
  @Environment(AppModel.self) private var model
  /// Grows to its row's height (`filling()`), as a `Card` does.
  @Environment(\.cardFills) private var fills

  /// Accessibility id of the card, for the UI tests.
  static let id = "overview-safety"

  var body: some View {
    // One card as in the design (mockup Main): "Bot" with the bot's state, one status line that
    // opens every safety check, then Pause entries and Stop bot, always in reach.
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      // The state is a few words, always on one line.
      SectionHeader(L10n.Common.bot) { BotPill().fixedSize() }
      BotStatusLine()
      Spacer(minLength: 0)
      BotSection()
    }
    .padding(Tokens.Space.l)
    .frame(maxWidth: .infinity, maxHeight: fills ? .infinity : nil, alignment: .topLeading)
    .tickrCard()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(Self.id)
  }
}

/// The bot's commands at the foot of the Safety card, as the design draws them.
private struct BotSection: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      // While the link is down the controls are off and quiet grey, and the connection banner
      // says "commands off": no red line repeats it here.
      // A close-and-stop shows its steps in place of the buttons (boards Main, MainNarrow),
      // driven only by the bot's status; a refusal brings the buttons back with its cause.
      if let rows = model.stopSteps {
        StopStepsSection(rows: rows)
      } else {
        BotControls()
          .grayscale(linkDown ? 1 : 0)
      }
      if let refusal = model.stopRefusal {
        Footnote(verbatim: refusal, color: Palette.lossText)
      }
      if model.saysCommandsAreOff {
        Footnote(CommandCardText.offWhileUntrusted, color: Palette.lossText)
      }
    }
  }

  private var linkDown: Bool { model.fetchError != nil }
}

// MARK: right column

/// The risk room, as tall as what it says: under its last line stands the card's own padding.
struct RiskRoomCard: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    Card(model.isLive ? L10n.RiskRoom.title : L10n.RiskRoom.recordedTitle) {
      if model.isLive {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          RoomWrittenAt()
          HeaderLink(L10n.RiskRoom.details) { model.section = .risk }
        }
      }
    } content: {
      if !model.isLive {
        recorded
      } else if let risk = model.settings?.risk {
        // The shared card (mockup Main): the bot's own room, three facts, then the last size in
        // one line with "Limits ›" opening every sizing limit. The app never computes a room the
        // bot did not report; whether the records agree is the Bot card's first check.
        let reservations = model.status?.openReservationsUsd?.value
        RiskRoomPanel(room: model.dailyRoom, current: model.standingStatus != nil, limit: risk.maxDailyLossUsd.value,
          reserved: reservations, facts: [
          RiskFact(.netResult, RiskRoomText.netResult,
            value: model.todayTotal.map(Money.signedUSD) ?? Format.missing,
            color: model.todayTotal.map(Palette.result) ?? Palette.textQuaternary,
            parts: DayPartsLine(model.todayResultParts, waiting: model.todayWaitingParts)),
          RiskFact(.reservations, RiskRoomText.reservations, value: reservations.map(Money.usd) ?? Format.missing,
            color: reservations.map { Tone.amount($0, .warning).text } ?? Palette.textQuaternary),
          RiskFact(.positions, RiskRoomText.positions, value: model.slotsText(risk.maxOpenPositions)),
        ], sizing: model.watching.map { watching in
          EntrySizing(size: watching.latestSize, configured: SizingLimits(
            plannedLossUsd: risk.plannedLossUsd.value, notionalCapUsd: risk.positionNotionalCapUsd.value,
            dailyRoomUsd: model.dailyRoom), text: .money)
        }, summary: true, roomNote: RiskRoomText.roomNote(model.status))
      } else if let error = model.settingsError {
        ReadFailureNote(L10n.ReadFailed.settings, detail: error, standsAlone: true)
      } else {
        Footnote(L10n.RiskRoom.reading)
      }
    }
  }

  /// A recorded day: its own result against the limit it traded under, whether its records agreed
  /// with the broker, then its last calculated size.
  @ViewBuilder private var recorded: some View {
    if model.dayPending {
      Skeleton(L10n.Common.loading) { SkeletonLines(Tokens.Loading.fewLines, leadingValue: true) }
    } else {
      RecordedRiskPanel(result: model.shownResult, limit: model.dayDocument?.maxDailyLossUsd?.value,
        day: DayText.day(model.shownDay))
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        Text(L10n.RiskRoom.brokerRecords)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textTertiary)
          .frame(maxWidth: .infinity, alignment: .leading)
        records
      }
      if let size = model.watching?.latestSize {
        EntrySizingSummary(sizing: EntrySizing(size: size, configured: nil, text: .money))
      }
    }
  }

  /// "match", or the day's causes behind "N to check ›"; a dash with the bot's cause when nothing says.
  @ViewBuilder private var records: some View {
    let check = model.shownReconcile
    if let clean = model.shownSummary?.clean, clean.verdict == .notClean {
      NeedsLookButton(clean)
    } else {
      Text(verbatim: check.value ?? Format.missing)
        .font(Tokens.Typography.calloutMono)
        .foregroundStyle(check.agrees.map { $0 ? Palette.profitText : Palette.warningText } ?? Palette.textQuaternary)
        .plainTip(check.note ?? String(localized: L10n.RiskRoom.brokerRecords))
    }
  }
}

private struct JournalCard: View {
  @Environment(AppModel.self) private var model

  /// Events the bot added while the card was on screen: each line washes once.
  @State private var arrived: Set<String> = []

  var body: some View {
    // A console on the sunken surface, as in the design; the lines are the shared journal's.
    Card(L10n.Journal.title, fill: Palette.surfaceSunken) {
      Text(L10n.Journal.latestFirst).font(Tokens.Typography.captionMono).foregroundStyle(Palette.textQuaternary)
    } content: {
      // The latest lines (at least `journalRows`, more in a tall window), then "Show all N ›".
      let events = lines
      if events.isEmpty {
        Group {
          if model.isLive || model.events != nil { Text(L10n.Journal.nothingYet) } else { Text(L10n.Journal.seeTrades) }
        }
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textTertiary)
      } else {
        // A click on the event strip marks its line here, or in the sheet when the card hides it.
        let focus = model.journalFocus.flatMap { Board.focus(of: $0, in: events) }
        CappedList(events, id: \.id, title: L10n.Journal.title, limit: Tokens.Lists.journalRows,
          spacing: 0, focus: focus, reveal: model.journalReveal) { _, event in
          JournalLine(event, arrived: arrived.contains(event.id), focused: event.id == focus,
            reveal: event.id == focus && model.journalReveal ? { model.journalReveal = false } : nil)
        }
        .textSelection(.enabled)
        .animation(Tokens.Motion.standard, value: events.map(\.id))
        .onArrival(of: events.map(\.id)) { arrived = $0 }
      }
    }
  }

  /// The shown day's journal; without it (an older bot), today's events from the status.
  private var lines: [Board.Event] {
    if let read = model.events {
      return Board.withResults(Board.journal(read, price: Money.price), model.shownSales)
    }
    return model.isLive ? (model.status.map(Board.events) ?? []) : []
  }
}

#if DEBUG
#Preview {
  OverviewView()
    .environment(PreviewAPI.model())
    .frame(width: PreviewAPI.windowWidth, height: PreviewAPI.windowHeight)
}
#endif
