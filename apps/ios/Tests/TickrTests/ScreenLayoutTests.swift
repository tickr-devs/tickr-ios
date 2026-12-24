import SwiftUI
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

  @Test func aSectionSurvivesARoundTripThroughTheOtherLayout() {
    for section in [AppSection.overview, .chart, .trades, .lab] {
      #expect(AppSection(AppTab(section)) == section)
    }
    for tab in [AppTab.home, .chart, .activity, .lab] {
      #expect(AppTab(AppSection(tab)) == tab)
    }
  }

  @Test func sectionsWithoutTheirOwnTabMapToWhereTheyLive() {
    #expect(AppTab(AppSection.risk) == .home)
    #expect(AppSection(AppTab.positions) == .overview)
  }

  @Test("Settings' back button names the section its sheet covers", arguments: AppSection.allCases)
  @MainActor func settingsGoBackToTheSection(section: AppSection) {
    #expect(String(localized: SettingsView(over: section).back) == String(localized: section.title))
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

  /// Only a pushed screen at an accessibility text size takes its title out of the bar.
  @Test func aPushedScreensLargestTitleWraps() {
    #expect(ScreenBarMetrics.titleWraps(pushed: true, at: .accessibility1))
    #expect(!ScreenBarMetrics.titleWraps(pushed: true, at: .xxxLarge))
    #expect(!ScreenBarMetrics.titleWraps(pushed: false, at: .accessibility5))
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

  @Test("The iPhone screens' model reads the bot under the Settings sheet over the Mac screens, never in the background")
  func settingsOverTheMacScreensReadsTheBot() {
    #expect(ScreenLayout.compact.readsAppModel(active: true, settingsShown: false))
    #expect(!ScreenLayout.regular.readsAppModel(active: true, settingsShown: false))
    #expect(ScreenLayout.regular.readsAppModel(active: true, settingsShown: true))
    #expect(!ScreenLayout.regular.readsAppModel(active: false, settingsShown: true))
    #expect(!ScreenLayout.compact.readsAppModel(active: false, settingsShown: false))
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
