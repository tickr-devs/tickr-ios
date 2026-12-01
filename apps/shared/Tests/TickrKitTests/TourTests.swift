import Foundation
import Testing
@testable import TickrKit

/// The first-run tour (Tour.swift): when it starts, how it moves, what it remembers and which
/// target a tip points at.
@MainActor
@Suite struct TourTests {
  /// A fresh, empty UserDefaults for one test.
  private func defaults() -> UserDefaults {
    let name = "TourTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
  }

  @Test func twelveTipsInTheDesignsOrder() {
    #expect(TourStep.count == 12)
    #expect(TourStep.allCases.map(\.number) == Array(1...12))
    #expect(TourStep.paper.next == .today)
    #expect(TourStep.problems.next == nil)
    #expect(TourStep.paper.previous == nil)
    #expect(TourStep.close.screen == .positions)
    #expect(TourStep.activity.screen == .activity)
    #expect(TourStep.chart.screen == .chart)
    #expect(TourStep.settings.screen == .settings)
    #expect(TourStep.alerts.screen == .settings)
    #expect(TourStep.problems.screen == .home)
  }

  @Test func startsOnceOnTheFirstScreensThenNeverOnItsOwn() {
    let store = defaults()
    let tour = Tour(enabled: true, defaults: store)
    #expect(tour.screensShown())
    #expect(tour.step == .paper)
    #expect(!tour.screensShown())
    for _ in TourStep.allCases { tour.next() }
    #expect(tour.step == nil)
    #expect(tour.seen)
    #expect(tour.endings == 1)
    #expect(!Tour(enabled: true, defaults: store).screensShown())
  }

  @Test func skipEndsItAndRemembers() {
    let store = defaults()
    let tour = Tour(enabled: true, defaults: store)
    tour.screensShown()
    tour.next()
    tour.skip()
    #expect(tour.step == nil)
    #expect(tour.seen)
    #expect(tour.endings == 1)
    tour.skip()
    #expect(tour.endings == 1)
    #expect(tour.endedEarly == 1)
  }

  @Test func doneIsNotAnEarlyEndAndEachTipKnowsWhatIsLeft() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    for _ in TourStep.allCases { tour.next() }
    #expect(tour.endings == 1)
    #expect(tour.endedEarly == 0)
    #expect(TourStep.paper.left == TourStep.count - 1)
    #expect(TourStep.problems.left == 0)
    #expect(TourStep.paper < TourStep.today)
  }

  @Test func anInterruptionEndsItWithoutCountingItSeen() {
    let store = defaults()
    let tour = Tour(enabled: true, defaults: store)
    tour.screensShown()
    tour.next()
    tour.hold(.alarm, true)
    #expect(tour.step == nil)
    #expect(!tour.seen)
    #expect(tour.endings == 0)
    tour.hold(.alarm, false)
    #expect(tour.step == nil)
    #expect(tour.endings == 1)
    #expect(Tour(enabled: true, defaults: store).screensShown())
  }

  @Test func aFirstStartWaitsUntilNothingHoldsTheScreen() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.hold(.alarm, true)
    tour.hold(.update, true)
    #expect(tour.screensShown())
    #expect(tour.step == nil)
    #expect(!tour.screensShown())
    tour.replay()
    #expect(tour.step == nil)
    tour.hold(.alarm, false)
    #expect(tour.step == nil)
    tour.hold(.update, false)
    #expect(tour.step == .paper)
    #expect(tour.endings == 0)
  }

  @Test func backStopsAtTheFirstTip() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.screensShown()
    tour.back()
    #expect(tour.step == .paper)
    tour.next()
    tour.next()
    tour.back()
    #expect(tour.step == .today)
  }

  @Test func replayStartsFromTheFirstTipEvenWhenSeen() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.screensShown()
    tour.skip()
    tour.replay()
    #expect(tour.step == .paper)
  }

  @Test func turnedOffItNeverStartsOnItsOwnButReplays() {
    let tour = Tour(enabled: false, defaults: defaults())
    #expect(!tour.screensShown())
    #expect(tour.step == nil)
    tour.replay()
    #expect(tour.step == .paper)
  }

  @Test func aTipFindsItsTargetMarkedBeforeItShowedAndPrefersTheFirst() {
    let tour = Tour(enabled: true, defaults: defaults())
    let tab = CGRect(x: 10, y: 700, width: 60, height: 50)
    let close = CGRect(x: 300, y: 60, width: 80, height: 40)
    let bar = UUID()
    tour.report(.tab(.positions), frame: tab, mark: bar)
    tour.screensShown()
    #expect(tour.frames.isEmpty)
    #expect(tour.spot == nil)
    for _ in 1..<TourStep.close.number { tour.next() }
    #expect(tour.step == .close)
    #expect(tour.spot == tab)
    let button = UUID()
    tour.report(.closePositions, frame: close, mark: button)
    #expect(tour.spot == close)
    tour.gone(.closePositions, mark: button)
    #expect(tour.spot == tab)
  }

  @Test func onlyTheCurrentTipsTargetsAreObserved() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.screensShown()
    tour.report(.funnel, frame: CGRect(x: 0, y: 0, width: 1, height: 1), mark: UUID())
    #expect(tour.frames.isEmpty)
    tour.next()
    tour.next()
    #expect(tour.step == .funnel)
    #expect(tour.spot == CGRect(x: 0, y: 0, width: 1, height: 1))
  }

  @Test func aLeavingCopyOfATargetDoesNotTakeTheNewOnesFrame() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    for _ in 1..<TourStep.activity.number { tour.next() }
    let frame = CGRect(x: 200, y: 780, width: 70, height: 50)
    let leaving = UUID()
    let shown = UUID()
    tour.report(.tab(.activity), frame: frame, mark: leaving)
    tour.report(.tab(.activity), frame: frame, mark: shown)
    tour.gone(.tab(.activity), mark: leaving)
    #expect(tour.spot == frame)
    tour.gone(.tab(.activity), mark: shown)
    #expect(tour.spot == nil)
  }

  /// Back from a tab and Next to it again: the tab shown again reports its unchanged frame when
  /// it appears, before the copy of the tab that leaves goes.
  @Test func aTargetShownAgainAfterBackAndNextIsLitAgain() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    for _ in 1..<TourStep.activity.number { tour.next() }
    let frame = CGRect(x: 200, y: 780, width: 70, height: 50)
    let activityBar = UUID()
    let positionsBar = UUID()
    tour.report(.tab(.activity), frame: frame, mark: activityBar)
    tour.back()
    tour.report(.tab(.activity), frame: frame, mark: positionsBar)
    tour.gone(.tab(.activity), mark: activityBar)
    tour.next()
    tour.report(.tab(.activity), frame: frame, mark: activityBar)
    tour.gone(.tab(.activity), mark: positionsBar)
    #expect(tour.step == .activity)
    #expect(tour.spot == frame)
  }

  /// Close all draws nothing without positions: its empty frame is no target, and the tip lights
  /// the positions card instead of a dot.
  @Test func aTargetWithNoAreaIsNotLitAndTheTipFallsBack() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    for _ in 1..<TourStep.close.number { tour.next() }
    let card = CGRect(x: 20, y: 300, width: 400, height: 200)
    let button = UUID()
    tour.report(.closePositions, frame: CGRect(x: 380, y: 310, width: 0, height: 0), mark: button)
    tour.report(.position, frame: card, mark: UUID())
    #expect(tour.spot == card)
    tour.report(.closePositions, frame: CGRect(x: 380, y: 310, width: 80, height: 28), mark: button)
    #expect(tour.spot?.width == 80)
    tour.report(.closePositions, frame: .zero, mark: button)
    #expect(tour.spot == card)
  }

  /// A form section's rows each mark the section: the tip lights all of them as one area.
  @Test func aTargetDrawnByRowsIsLitAsTheirWholeArea() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    for _ in 1..<TourStep.alerts.number { tour.next() }
    let first = UUID()
    let second = UUID()
    tour.report(.alerts, frame: CGRect(x: 16, y: 200, width: 340, height: 44), mark: first, part: true)
    tour.report(.alerts, frame: CGRect(x: 16, y: 244, width: 340, height: 60), mark: second, part: true)
    #expect(tour.spot == CGRect(x: 16, y: 200, width: 340, height: 104))
    tour.gone(.alerts, mark: first)
    #expect(tour.spot == CGRect(x: 16, y: 244, width: 340, height: 60))
  }

  /// Each tab keeps its own tab bar while hidden, drawn elsewhere: the tip lights the copy that
  /// reported last, never the area of every copy.
  @Test func copiesOfATargetAreNeverJoined() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    for _ in 1..<TourStep.close.number { tour.next() }
    let shown = CGRect(x: 150, y: 1290, width: 115, height: 75)
    tour.report(.tab(.positions), frame: CGRect(x: 590, y: 545, width: 115, height: 75), mark: UUID())
    tour.report(.tab(.positions), frame: shown, mark: UUID())
    #expect(tour.spot == shown)
  }

  @Test func theMacsScreensStepBetweenDaysWithArrows() {
    #expect(TourStep.days.title(regular: true).key == "kit.tour.daysRegular")
    #expect(TourStep.days.title(regular: false).key == "kit.tour.days")
    #expect(TourStep.today.title(regular: true).key == TourStep.today.title(regular: false).key)
  }

  @Test func everyTipPointsAtSomething() {
    #expect(TourStep.allCases.allSatisfy { !$0.targets.isEmpty })
    #expect(TourStep.problems.targets == [.headline])
    #expect(TourStep.alerts.message(regular: false) != nil)
  }

  @Test func theBarStandsInTheLastScreenShownUntilItLeaves() {
    let tour = Tour(enabled: true, defaults: defaults())
    let home = UUID()
    let settings = UUID()
    let homeRoom = CGRect(x: 0, y: 0, width: 390, height: 700)
    let settingsRoom = CGRect(x: 0, y: 0, width: 390, height: 780)
    #expect(tour.room == nil)
    tour.reportRoom(homeRoom, mark: home)
    tour.reportRoom(settingsRoom, mark: settings)
    #expect(tour.room == settingsRoom)
    // The last screen to report its room owns the bar.
    tour.reportRoom(homeRoom.insetBy(dx: 1, dy: 1), mark: home)
    #expect(tour.room == homeRoom.insetBy(dx: 1, dy: 1))
    tour.reportRoom(settingsRoom, mark: settings)
    tour.roomGone(mark: settings)
    #expect(tour.room == homeRoom.insetBy(dx: 1, dy: 1))
    tour.reportRoom(.zero, mark: home)
    #expect(tour.room == nil)
  }

  /// The header's "Demo data" pill: the last copy to report owns it, it follows the header, it goes
  /// with its view, and no tip lights it.
  @Test func theDemoMarkFollowsTheHeaderAndIsNeverLit() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    let hidden = UUID()
    let shown = UUID()
    let frame = CGRect(x: 200, y: 50, width: 80, height: 20)
    tour.report(.demoMark, frame: frame, mark: hidden)
    tour.report(.demoMark, frame: frame.offsetBy(dx: 0, dy: 10), mark: shown)
    #expect(tour.demoMark == frame.offsetBy(dx: 0, dy: 10))
    tour.gone(.demoMark, mark: hidden)
    #expect(tour.demoMark == frame.offsetBy(dx: 0, dy: 10))
    #expect(tour.frames[.demoMark] == nil)
    tour.gone(.demoMark, mark: shown)
    #expect(tour.demoMark == nil)
  }

  @Test func theFirstTipSaysTheDayIsAnExample() throws {
    let line = try #require(TourStep.paper.message(regular: false))
    #expect(line.key == "kit.tour.paperLine")
  }
}
