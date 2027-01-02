import Observation
import SwiftUI
import Synchronization
import Testing
@testable import Tickr
import TickrDesign
import TickrKit
import TickrScreens

/// Which screens the app shows: the Mac screens on an iPad in regular width and on the unfolded
/// iPhone Duo in landscape, with a connection; every other iPhone, landscape Pro Max included,
/// and the folded Duo keep the iPhone screens.
@Suite struct ScreenLayoutTests {
  /// A full-screen iPad in landscape, in points.
  private static let iPad = CGSize(width: 1_194, height: 834)
  /// A Pro Max in landscape, the widest iPhone that does not fold.
  private static let proMax = CGSize(width: 956, height: ScreenLayout.phoneLandscapeHeight)
  /// The unfolded Duo in landscape, as the Simulator has it (2026-11-26).
  private static let unfoldedDuo = CGSize(width: 951, height: 669)
  /// The folded Duo in landscape.
  private static let foldedDuo = CGSize(width: ScreenLayout.foldedDuoLength, height: 466)

  private static func pick(
    _ idiom: UIUserInterfaceIdiom, _ width: UserInterfaceSizeClass?, _ window: CGSize, configured: Bool = true
  ) -> ScreenLayout {
    ScreenLayout.pick(idiom: idiom, width: width, window: window, configured: configured)
  }

  @Test func onlyTheIPhoneScreensKeepATabBarTopForPushedScreens() {
    #expect(ScreenLayout.compact.tabBarTop(kept: 794) == 794)
    #expect(ScreenLayout.regular.tabBarTop(kept: 794) == nil)
  }

  @Test("Only the folded Duo has a large title in the bar's row, not an iPhone that lies in landscape")
  func titleInBarRow() {
    let beside = EdgeInsets(top: 0, leading: 60, bottom: 20, trailing: 0)
    func inRow(_ window: CGSize, _ insets: EdgeInsets) -> Bool {
      let room = CGSize(
        width: window.width - insets.leading - insets.trailing, height: window.height - insets.top - insets.bottom)
      return ScreenLayout.titleInBarRow(room, insets: insets)
    }
    #expect(inRow(Self.foldedDuo, beside))
    #expect(inRow(CGSize(width: Self.foldedDuo.height, height: Self.foldedDuo.width), beside), "upright")
    #expect(!inRow(Self.proMax, beside), "turned back upright, its title must still be a large one")
    #expect(!inRow(Self.unfoldedDuo, beside))
    #expect(!inRow(CGSize(width: 440, height: 956), EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)))
  }

  @Test func iPadInRegularWidthShowsTheMacScreens() {
    #expect(Self.pick(.pad, .regular, Self.iPad) == .regular)
  }

  @Test func iPadInCompactWidthShowsTheIPhoneScreens() {
    #expect(Self.pick(.pad, .compact, Self.iPad) == .compact)
    #expect(Self.pick(.pad, nil, Self.iPad) == .compact)
  }

  @Test func proMaxInLandscapeKeepsItsOwnScreens() {
    #expect(Self.pick(.phone, .regular, Self.proMax) == .compact)
  }

  @Test func unfoldedDuoInLandscapeShowsTheMacScreens() {
    #expect(Self.pick(.phone, .regular, Self.unfoldedDuo) == .regular)
  }

  @Test func foldedDuoInLandscapeKeepsTheIPhoneScreens() {
    #expect(Self.pick(.phone, .regular, Self.foldedDuo) == .compact)
  }

  @Test func duoInCompactWidthShowsTheIPhoneScreens() {
    #expect(Self.pick(.phone, .compact, Self.unfoldedDuo) == .compact)
  }

  @Test func accessibilityTextSizesShowTheIPhoneScreens() {
    #expect(ScreenLayout.pick(idiom: .pad, width: .regular, window: Self.iPad, configured: true, largeText: true) == .compact)
    #expect(ScreenLayout.pick(idiom: .phone, width: .regular, window: Self.unfoldedDuo, configured: true, largeText: true)
      == .compact)
  }

  @Test func noConnectionShowsTheIPhoneScreensThatPair() {
    #expect(Self.pick(.pad, .regular, Self.iPad, configured: false) == .compact)
    #expect(Self.pick(.phone, .regular, Self.unfoldedDuo, configured: false) == .compact)
  }

  @Test("A page carried over by a fold keeps its figures; the first page and the next one opened count them")
  func figuresStandOnlyOnACarriedPage() {
    typealias Page = CarriedPage.Page
    let home = Page.tab(.home)
    let overview = Page.section(.overview)
    let symbols = Page.symbols(.regular)
    let trades = Page.section(.trades)
    var pages = CarriedPage()
    #expect(!pages.stands(home), "the launch")
    pages.opens(home)
    #expect(!pages.stands(home))
    #expect(pages.stands(overview), "while the other layout is first built")
    pages.opens(overview)
    #expect(pages.stands(overview))
    pages.opens(overview)
    #expect(pages.stands(overview), "a resized window opens nothing")
    pages.opens(symbols)
    #expect(!pages.stands(symbols))
    pages.opens(overview)
    #expect(!pages.stands(overview), "back from the Symbols screen that took its place")
    pages.opens(home)
    #expect(pages.stands(home), "folded again")
    pages.opens(overview)
    pages.opens(trades)
    #expect(!pages.stands(trades))
    pages.opens(overview)
    #expect(!pages.stands(overview), "opened again by hand")
    pages.opens(.tab(.positions))
    #expect(pages.stands(.tab(.positions)), "folded on another tab of the same section")
    pages.opens(home)
    #expect(!pages.stands(home), "Home opened after that fold")
  }

  @Test("A Symbols screen counts as the page only where it is on screen: over Home and over the Overview")
  func aSymbolsScreenLeftOpenIsNotThePageBehindIt() {
    typealias Page = CarriedPage.Page
    for open in [false, true] {
      #expect(Page(.regular, tab: .home, section: .trades, symbolsOpen: open) == .section(.trades))
      #expect(Page(.compact, tab: .activity, section: .overview, symbolsOpen: open) == .tab(.activity))
      #expect(Page(.compact, tab: .positions, section: .overview, symbolsOpen: open) == .tab(.positions))
    }
    #expect(Page(.regular, tab: .activity, section: .overview, symbolsOpen: true) == .symbols(.regular))
    #expect(Page(.compact, tab: .home, section: .trades, symbolsOpen: true) == .symbols(.compact))
    #expect(Page(.compact, tab: .home, section: .trades, symbolsOpen: false) == .tab(.home))
  }

  @Test func aSectionSurvivesARoundTripThroughTheOtherLayout() {
    for section in [AppSection.overview, .chart, .trades, .backtest] {
      #expect(AppSection(AppTab(section)) == section)
    }
    for tab in [AppTab.home, .chart, .activity, .lab] {
      #expect(AppTab(AppSection(tab)) == tab)
    }
  }

  @Test func sectionsWithoutTheirOwnTabMapToWhereTheyLive() {
    #expect(AppTab(AppSection.risk) == .home)
    #expect(AppTab(AppSection.lab) == .lab)
    #expect(AppSection(AppTab.positions) == .overview)
  }
}

/// The design's pull-to-refresh ring (p-refresh v220): its arc fills with the pull and is full
/// where UIKit starts the refresh; it stands centred in the gap under the bar, and while the
/// refresh runs the gap is UIKit's refresh inset. The bar's gap to the first card never shrinks
/// below the old title row's.
@Suite struct PullRefreshTests {
  @MainActor @Test func aRefreshEndsOnlyOnceTheFingerLifts() async {
    let lift = FingerLift()
    await lift.lifted()
    lift.touch(true)
    let waiter = Task { await lift.lifted() }
    lift.touch(false)
    await waiter.value
    #expect(!lift.touching)
  }

  @Test func arcFillsWithThePull() {
    #expect(PullRefreshGap.fill(pull: 0) == 0)
    #expect(PullRefreshGap.fill(pull: Tokens.Loading.refreshTrigger / 2) == 0.5)
    #expect(PullRefreshGap.fill(pull: Tokens.Loading.refreshTrigger) == 1)
    #expect(PullRefreshGap.fill(pull: Tokens.Loading.refreshTrigger * 2) == 1)
  }

  @MainActor @Test func scrollingTheContentChangesNothingOnScreen() {
    // What a screen's ring reads must stay the same on every frame of a scroll: a change there
    // redraws it at the display's rate.
    let rest: CGFloat = 168
    let pull = PullState()
    pull.moved(inset: rest, offset: -rest)
    pull.phase(idle: false)
    let changed = Mutex(false)
    withObservationTracking {
      _ = (pull.gap, pull.rest, pull.refreshing, pull.closing, pull.bandTop)
    } onChange: {
      changed.withLock { $0 = true }
    }
    // The large title folds on the way: the inset shrinks while the content moves up.
    for step in 1...60 { pull.moved(inset: max(rest - CGFloat(step), 116), offset: CGFloat(step) * 10 - rest) }
    #expect(!changed.withLock { $0 })
  }

  @MainActor @Test func aPullOpensTheGapAndItsRefreshClosesIt() {
    let rest: CGFloat = 168
    let pull = PullState()
    pull.moved(inset: rest, offset: -rest)
    pull.phase(idle: false)
    pull.moved(inset: rest, offset: -rest - 40)
    #expect(pull.gap == 40)
    pull.began()
    // UIKit's refresh inset never counts as the resting one, at rest too.
    let held = rest + Tokens.Loading.refreshInset
    pull.moved(inset: held, offset: -held)
    pull.phase(idle: true)
    #expect(pull.rest == rest)
    #expect(pull.gap == Tokens.Loading.refreshInset)
    pull.phase(idle: false)
    pull.ended()
    #expect(pull.closing)
    pull.moved(inset: rest, offset: -rest)
    pull.phase(idle: true)
    #expect(pull.gap == 0)
    #expect(!pull.closing)
  }

  @Test func refreshingHoldsTheInsetAsTheGap() {
    // At rest under a 168 pt bar inset, then settled with UIKit's refresh inset above the content.
    let rest: CGFloat = 168
    #expect(PullRefreshGap.gap(offset: -rest, rest: rest) == 0)
    #expect(PullRefreshGap.gap(offset: -(rest + Tokens.Loading.refreshInset), rest: rest) == Tokens.Loading.refreshInset)
  }

  @Test func theRingDoesNotJumpWhenTheRefreshStarts() {
    // The finger holds the content 180 pt down; UIKit adds its refresh inset at the trigger and
    // the content stays where the finger holds it: the gap, and so the ring, stays put.
    let rest: CGFloat = 168
    let held = -(rest + Tokens.Loading.refreshTrigger + 6)
    let before = PullRefreshGap.gap(offset: held, rest: rest)
    let after = PullRefreshGap.gap(offset: held, rest: rest)
    #expect(before == after)
    #expect(PullRefreshGap.fill(pull: before) == 1)
  }

  @Test func ringStandsCentredInTheGap() {
    let gap = Tokens.Loading.refreshInset
    #expect(PullRefreshGap.ringTop(gap: gap) == (gap - Tokens.Loading.refreshSpinner) / 2)
    #expect(PullRefreshGap.ringTop(gap: Tokens.Loading.refreshSpinner) == 0)
  }

  @Test func ringSlidesOutFromUnderTheBar() {
    // While the gap is smaller than the ring, the ring's bottom stands on the gap's lower edge.
    let gap = Tokens.Loading.refreshSpinner / 2
    #expect(PullRefreshGap.ringTop(gap: gap) + Tokens.Loading.refreshSpinner == gap)
  }

  /// The gap under the bar to the first card is not smaller than the old title row left.
  @Test func gapUnderTheBarDoesNotShrink() {
    #expect(ScreenBarMetrics.systemMargin + ScreenBarMetrics.gapBelow >= ScreenBarMetrics.oldGap)
  }

  /// A pushed screen's title leaves the bar where it would be cut: a name wider than the page, and
  /// every name at an accessibility text size.
  @Test func aPushedScreensTitleIsNeverCut() {
    let small: CGFloat = 375
    let large: CGFloat = 440
    let long = L10n.Settings.historyBackups
    #expect(ScreenBarMetrics.titleWraps(long, page: small, at: .xxxLarge))
    #expect(!ScreenBarMetrics.titleWraps(long, page: small, at: .large))
    #expect(!ScreenBarMetrics.titleWraps(long, page: large, at: .xxxLarge))
    #expect(!ScreenBarMetrics.titleWraps(L10n.Settings.account, page: small, at: .xxxLarge))
    #expect(!ScreenBarMetrics.titleWraps(long, page: nil, at: .xxxLarge))
    #expect(ScreenBarMetrics.titleWraps(L10n.Settings.account, page: large, at: .accessibility1))
  }

  /// On an iPhone's side the bar takes a line under its title only where the line stands whole: the
  /// day and time beside a search field, never a sentence, and not on the smallest iPhone.
  @MainActor @Test func aLineUnderTheTitleIsNeverCut() {
    let context = "Wed Nov 25 · 10:48 ET"
    let ends: [CGFloat] = [100, SymbolsView.barSearch]
    let phone = ScreenBarMetrics.barRoom(page: 750, insets: 124)
    let small = ScreenBarMetrics.barRoom(page: 667, insets: 0)
    #expect(phone == 750)
    #expect(small < 667)
    #expect(ScreenBarMetrics.subtitleFits(context, beside: ends, room: phone))
    #expect(ScreenBarMetrics.subtitleFits(context, beside: ends, room: nil))
    #expect(!ScreenBarMetrics.subtitleFits(context, beside: ends, room: small))
    #expect(!ScreenBarMetrics.subtitleFits("Wed Nov 25 · no discovery pass recorded for this day", beside: ends, room: phone))
  }

  /// On a folded Duo, whose title would share the bar's row with a message, every pushed page has its
  /// name over the content, before the page is laid out too.
  @Test func aPushedScreensNameLeavesTheRowOfAFoldedDuo() {
    for page: CGFloat? in [nil, 375, 650] {
      #expect(ScreenBarMetrics.titleWraps(L10n.Settings.account, page: page, at: .large, inRow: true))
      #expect(!ScreenBarMetrics.titleWraps(L10n.Settings.account, page: page, at: .large, inRow: false))
    }
  }
}

@MainActor @Suite struct LaunchLandingTests {
  @Test func landsOnlyOnTheWholeWordmark() {
    let height = Tokens.Size.wordmark
    let whole = CGRect(x: 16, y: 70, width: Wordmark.width(height: height), height: height)
    #expect(LaunchLanding.isWhole(whole, height: height))
    // The mark alone, before "ickr.bot" has been measured.
    let narrow = CGRect(x: 16, y: 70, width: Wordmark.markWidth(height: height), height: height)
    #expect(!LaunchLanding.isWhole(narrow, height: height))
    // Whole, but still sliding in from the left as the bar places it.
    let sliding = CGRect(x: -27, y: 64, width: Wordmark.width(height: height), height: height)
    #expect(!LaunchLanding.isWhole(sliding, height: height))
  }

  @Test("The iPhone screens' model reads the bot only while its screens show, never in the background")
  func onlyTheShownScreensReadTheBot() {
    #expect(ScreenLayout.compact.readsAppModel(active: true))
    #expect(!ScreenLayout.regular.readsAppModel(active: true))
    #expect(!ScreenLayout.compact.readsAppModel(active: false))
    #expect(!ScreenLayout.regular.readsAppModel(active: false))
  }
}

/// Coming to the Mac screens on Chart.
@Suite @MainActor struct OpensFullChartTests {
  @Test func onlyTheUnfoldedDuoOnChartOpensIt() {
    #expect(AdaptiveRoot.opensFullChart(idiom: .phone, section: .chart))
    #expect(!AdaptiveRoot.opensFullChart(idiom: .phone, section: .overview))
    #expect(!AdaptiveRoot.opensFullChart(idiom: .pad, section: .chart))
  }
}

/// What goes along as a Duo folds or unfolds.
@Suite struct CarriedPlacesTests {
  /// Home and the Overview on today, nothing open, changed by `edit`.
  private static func places(_ edit: (inout CarriedPlaces) -> Void) -> CarriedPlaces {
    var places = CarriedPlaces(tab: .home, section: .overview, sectionSymbol: "", settingsShown: false)
    edit(&places)
    return places
  }

  private static let trade = OpenPlaces.TradeKey(symbol: "WXYZ", openedAt: Date(timeIntervalSince1970: 0))

  @Test("The section follows the tab, and Positions, which the Overview shows, keeps its own")
  func sectionAndTab() {
    #expect(Self.places { $0.tab = .lab }.carried(to: .regular).section == .backtest)
    let lab = Self.places { ($0.tab, $0.labShown) = (.lab, true) }.carried(to: .regular)
    #expect(lab.section == .lab && lab.labShown)
    #expect(lab.carried(to: .compact).tab == .lab && lab.carried(to: .compact).labShown)
    #expect(Self.places { $0.section = .chart }.carried(to: .compact).tab == .chart)
    #expect(Self.places { $0.tab = .positions }.carried(to: .compact).tab == .positions)
  }

  @Test("The shown day and the symbol go along both ways, an unpicked symbol never")
  func dayAndSymbol() throws {
    let day = try WireDate("2026-12-17")
    let wide = Self.places { ($0.tabDay, $0.tabSymbol) = (day, "WXYZ") }.carried(to: .regular)
    #expect(wide.sectionDay == day && wide.sectionSymbol == "WXYZ")
    let phone = Self.places { ($0.sectionDay, $0.sectionSymbol) = (day, "ABCD") }.carried(to: .compact)
    #expect(phone.tabDay == day && phone.tabSymbol == "ABCD")
    #expect(Self.places { $0.tabDay = day }.carried(to: .compact).tabDay == nil, "back on today there, today here")
    #expect(Self.places { $0.sectionSymbol = "ABCD" }.carried(to: .regular).sectionSymbol == "ABCD")
    #expect(Self.places { $0.tabSymbol = "WXYZ" }.carried(to: .compact).tabSymbol == "WXYZ")
  }

  @Test("Settings stays open unfolding from Home only, and folding shows it on Home, alone")
  func settings() {
    #expect(Self.places { $0.settingsShown = true }.carried(to: .regular).settingsShown)
    #expect(!Self.places { ($0.settingsShown, $0.tab) = (true, .chart) }.carried(to: .regular).settingsShown)
    let folded = Self.places {
      ($0.settingsShown, $0.tab, $0.section, $0.symbolsTab) = (true, .chart, .chart, .fastMovers)
    }.carried(to: .compact)
    #expect(folded.settingsShown && folded.tab == .home && folded.symbolsTab == nil)
  }

  @Test("Risk goes along both ways, and one closed on the iPhone's screens stays closed")
  func risk() throws {
    let wide = Self.places { $0.riskShown = true }.carried(to: .regular)
    #expect(wide.section == .risk && wide.riskShown)
    let phone = wide.carried(to: .compact)
    #expect(phone.tab == .home && phone.riskShown)
    #expect(Self.places { $0.section = .risk }.carried(to: .regular).section == .overview, "left on Home")
    #expect(!Self.places { $0.riskShown = true }.carried(to: .compact).riskShown, "left on the Mac screens")
    #expect(Self.places { ($0.riskShown, $0.tab) = (true, .chart) }.carried(to: .regular).section == .chart)
    let day = try WireDate("2026-12-17")
    #expect(Self.places { ($0.riskShown, $0.tabDay) = (true, day) }.carried(to: .regular).section == .overview)
    let settings = Self.places { ($0.settingsShown, $0.section) = (true, .risk) }.carried(to: .compact)
    #expect(settings.settingsShown && !settings.riskShown, "Settings is pushed on Home alone")
  }

  @Test("The Symbols screen goes along, and a trade while its own section shows")
  func symbolsAndTrade() {
    #expect(Self.places { $0.symbolsTab = .fastMovers }.carried(to: .compact).symbolsTab == .fastMovers)
    #expect(Self.places { ($0.trade, $0.section) = (Self.trade, .trades) }.carried(to: .compact).trade == Self.trade)
    #expect(Self.places { ($0.trade, $0.section) = (Self.trade, .chart) }.carried(to: .compact).trade == nil)
    #expect(Self.places { ($0.trade, $0.tab) = (Self.trade, .activity) }.carried(to: .regular).trade == Self.trade)
  }

  @Test("A trade has one name in today's status and in the day's record, on both sets of screens")
  func tradeKey() throws {
    let today = try #require(try fixture(StatusV1.self, "status-v1.example.json").tradesToday.first)
    let recorded = try #require(try fixture(DayV1.self, "day-v1.json").trades.first { $0.symbol == today.symbol })
    #expect(TradeLine(today, recorded: []).key == recorded.key)
    #expect(TradeLine(recorded).key == recorded.key)
  }
}

/// The whole-screen chart fitted to the screen.
@Suite struct FullChartFitTests {
  @Test func thePriceTakesTheWholeRoomWithoutPanes() {
    #expect(FullChartFit.heights(room: 250, panes: 0) == PaneHeights(price: 250))
  }

  @Test func thePanesKeepTheirHeightWhileTheyTakeNoMoreThanTheirShare() {
    let heights = FullChartFit.heights(room: 400, panes: 2)
    #expect(heights == PaneHeights(price: 256, pane: 72))
    #expect(heights.total(panes: 2) == 400)
  }

  @Test(arguments: 1...5)
  func thePriceKeepsMostOfTheRoomHoweverManyPanes(panes: Int) {
    let heights = FullChartFit.heights(room: 250, panes: panes)
    #expect(heights.price >= 150)
    #expect(heights.total(panes: panes) == 250)
  }

  @Test(arguments: 0...5)
  func thePanesNeverReachPastALittleRoom(panes: Int) {
    #expect(FullChartFit.heights(room: 90, panes: panes).total(panes: panes) == 90)
    // None offered on the way through a turn: still a price pane to divide by.
    #expect(FullChartFit.heights(room: 0, panes: panes).price > 0)
  }

  /// A study with too few candles says so inside its low pane, at the largest text size too.
  @Test(arguments: [DynamicTypeSize.large, .accessibility5])
  @MainActor func aWaitingPanesWordsStayInALowPane(size: DynamicTypeSize) throws {
    let heights = FullChartFit.heights(room: 220, panes: 3)
    #expect(heights.isSmall)
    let words = CandleChart.waitingWords(
      ChartText.macd(Studies.macdFast, Studies.macdSlow, Studies.macdSignal), oneLine: heights.isSmall)
      .environment(\.dynamicTypeSize, size)
    let needed = UIHostingController(rootView: words).sizeThatFits(in: CGSize(width: 480, height: 1_000))
    #expect(needed.height > 0 && needed.height <= heights.pane)
  }

  @Test func theSideColumnFollowsTheScreenAsADuoUnfoldsAndFolds() {
    #expect(FullChartFit.opensSide(screenLength: 951))
    #expect(!FullChartFit.opensSide(screenLength: ScreenLayout.foldedDuoLength))
    // An iPhone 17e less its bars.
    #expect(FullChartFit.opensSide(screenLength: 763))
  }
}

/// The Chart's symbol and day: a bar kept on top, or the first thing of the page.
@MainActor @Suite struct ChartHeaderTests {
  @Test(arguments: DynamicTypeSize.allCases)
  func itScrollsOnlyAtTheAccessibilitySizes(size: DynamicTypeSize) {
    let scrolls = ChartTab.headerScrolls(at: size, full: false, showsBoard: true, connected: true)
    #expect(scrolls == (size >= .accessibility1))
  }

  @Test func itStaysOffThePageWithoutAChartOrOnTheWholeScreen() {
    #expect(!ChartTab.headerScrolls(at: .accessibility5, full: true, showsBoard: true, connected: true))
    #expect(!ChartTab.headerScrolls(at: .accessibility5, full: false, showsBoard: false, connected: true))
    #expect(!ChartTab.headerScrolls(at: .accessibility5, full: false, showsBoard: true, connected: false))
  }

  @Test func theBarStandsOnlyOverAChart() {
    #expect(ChartTab.hasDayBar(at: .large, full: false, showsBoard: true, connected: true))
    #expect(!ChartTab.hasDayBar(at: .accessibility1, full: false, showsBoard: true, connected: true))
    #expect(!ChartTab.hasDayBar(at: .large, full: true, showsBoard: true, connected: true))
    #expect(!ChartTab.hasDayBar(at: .large, full: false, showsBoard: false, connected: true), "a failed read, or no days")
    #expect(!ChartTab.hasDayBar(at: .large, full: false, showsBoard: true, connected: false))
  }
}

/// The Chart tab builds a new `CandleChart` on every status read; `HeldChart` draws it again only
/// when `==` says it draws something else.
@MainActor @Suite struct HeldChartTests {
  /// The inputs of a chart, each of which a test may change alone.
  @MainActor private struct Inputs {
    var series: ChartSeries
    var times = ChartTimes.day
    var studies = CandleStudies(candles: [])
    var atr: [Double?] = []
    var trades: [DayTrade] = []
    var position: ChartHolding?
    var events: [ChartEvent] = []
    var lines = CandleChart.Lines()
    var livePrice: Double? = 12.3
    var viewport = ChartViewport()
    var replaySlots: Int?
    var growsBars = true
    var drawings = DrawingSession()
    var comparison: ChartComparison?
    var link: ChartSync?
    var half = ChartSync.Half.first
    var closesAt: Date?
    var botClockOffset: TimeInterval = 0
    var heights = PaneHeights()
    var framed = true
    var expand: (@MainActor () -> Void)? = {}
    var closePane: ((CandleChart.Pane) -> Void)? = { _ in }
    var chartWidth: CGFloat = 0

    var chart: CandleChart {
      CandleChart(
        series: series, times: times, studies: studies, readoutShapes: ReadoutShapes(series.candles), atr: atr,
        trades: trades, position: position, events: events, lines: lines, livePrice: livePrice,
        viewport: .constant(viewport), replaySlots: replaySlots, growsBars: growsBars, drawings: drawings,
        comparison: comparison, link: link, half: half,
        closesAt: closesAt, botClockOffset: botClockOffset, heights: heights,
        framed: framed, expand: expand, closePane: closePane, chartWidth: chartWidth)
    }
  }

  private static func inputs() throws -> Inputs {
    Inputs(series: ChartSeries(bars: try fixture(BarsV1.self, "bars-v1.json").bars, timeframe: .m1))
  }

  @Test func aChartWithOnlyNewClosuresIsTheSame() throws {
    let inputs = try Self.inputs()
    var again = inputs
    again.expand = {}
    again.closePane = { _ in }
    #expect(inputs.chart == again.chart)
  }

  @Test func aChangeOfAnyDrawnInputIsAnotherChart() throws {
    let inputs = try Self.inputs()
    let series = inputs.series
    let trades = try fixture(DayV1.self, "day-v1.json").trades
    let position = try #require(try fixture(StatusV1.self, "status-v1.example.json").position)
    let decisions = try fixture(DecisionsV1.self, "decisions-v1.json").decisions
    let events = ChartEvent.make(decisions, candles: series.candles)
    try #require(!trades.isEmpty && !events.isEmpty)
    let changes: [(input: String, change: @MainActor (inout Inputs) -> Void)] = [
      ("series", { $0.series = ChartSeries(bars: [], timeframe: .m1) }),
      ("times", { $0.times = ChartTimes(real: series, drawn: series, range: .oneDay) }),
      ("studies", { $0.studies = CandleStudies(candles: series.candles) }),
      ("atr", { $0.atr = [0.1] }),
      ("trades", { $0.trades = trades }),
      ("position", { $0.position = ChartHolding(position, in: nil, current: true) }),
      ("events", { $0.events = events }),
      ("lines", { $0.lines.rsi = true }),
      ("livePrice", { $0.livePrice = 12.4 }),
      ("replaySlots", { $0.replaySlots = series.candles.count }),
      ("growsBars", { $0.growsBars = false }),
      ("drawings", { $0.drawings = DrawingSession() }),
      ("comparison", { $0.comparison = ChartComparison(candles: series.candles, others: []) }),
      ("viewport", { $0.viewport.visible = ChartViewport.fewestVisible }),
      ("closesAt", { $0.closesAt = .distantFuture }),
      ("botClockOffset", { $0.botClockOffset = 1 }),
      ("heights", { $0.heights.price = 200 }),
      ("framed", { $0.framed = false }),
      ("expand", { $0.expand = nil }),
      ("closePane", { $0.closePane = nil }),
      ("chartWidth", { $0.chartWidth = 100 }),
    ]
    for (input, change) in changes {
      var changed = inputs
      change(&changed)
      #expect(changed.chart != inputs.chart, "\(input) is drawn, so it must be compared")
    }
  }

  @Test func behindAnotherTabTheChartStaysAsItWasLeft() throws {
    var inputs = try Self.inputs()
    let left = inputs.chart
    inputs.livePrice = 12.4
    let newer = inputs.chart
    let held = HeldChart.kept(left, shown: false)
    #expect(HeldChart.drawn(newer, held: held, shown: false) == left)
    // In front again: the newest at once, even before the held one is let go.
    #expect(HeldChart.drawn(newer, held: held, shown: true) == newer)
    #expect(HeldChart.kept(newer, shown: true) == nil)
  }
}
