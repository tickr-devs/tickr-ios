import SwiftUI
import Testing
@testable import Tickr
import TickrDesign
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

/// The landscape chart's price pane fitted to the screen's height.
@Suite struct LandscapeFitTests {
  private static let minimum: CGFloat = 120
  private static let reserve: CGFloat = 36

  private static func plot(visible: CGFloat, chrome: CGFloat) -> CGFloat {
    LandscapeFit.plot(visible: visible, chrome: chrome, reserve: reserve, minimum: minimum)
  }

  @Test func thePaneTakesTheRoomTheRestOfTheCardLeaves() {
    // A Pro Max: 300 points between the bars, 100 of symbols and card around the pane.
    #expect(Self.plot(visible: 300, chrome: 100) == 164)
  }

  @Test func thePaneNeverGoesUnderItsMinimum() {
    // An iPhone 17e as measured: 257 points between the bars, 144 of chrome.
    #expect(Self.plot(visible: 257, chrome: 144) == Self.minimum)
  }
}
