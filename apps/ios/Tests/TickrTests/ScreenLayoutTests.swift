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
  @Test func arcFillsWithThePull() {
    #expect(PullRefreshGap.fill(pull: 0) == 0)
    #expect(PullRefreshGap.fill(pull: Tokens.Loading.refreshTrigger / 2) == 0.5)
    #expect(PullRefreshGap.fill(pull: Tokens.Loading.refreshTrigger) == 1)
    #expect(PullRefreshGap.fill(pull: Tokens.Loading.refreshTrigger * 2) == 1)
  }

  @Test func refreshingHoldsTheInsetAsTheGap() {
    #expect(PullRefreshGap.gap(pull: 0, refreshing: false) == 0)
    #expect(PullRefreshGap.gap(pull: 0, refreshing: true) == Tokens.Loading.refreshInset)
  }

  @Test func ringStandsCentredInTheGap() {
    let gap = Tokens.Loading.refreshInset
    #expect(PullRefreshGap.ringTop(gap: gap) == (gap - Tokens.Loading.refreshSpinner) / 2)
    #expect(PullRefreshGap.ringTop(gap: Tokens.Loading.refreshSpinner / 2) == 0)
  }

  /// The gap under the bar to the first card is not smaller than the old title row left.
  @Test func gapUnderTheBarDoesNotShrink() {
    #expect(ScreenBarMetrics.systemMargin + ScreenBarMetrics.gapBelow >= ScreenBarMetrics.oldGap)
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
}
