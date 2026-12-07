import Foundation
import Testing
@testable import TickrKit

/// Where a tour target that its screen scrolls into view will rest (`Tour.land(_:by:)`), and the
/// wait on the last tip's lit area while a new tip's target settles (`settling`, `held`).
@MainActor
@Suite struct TourLandingTests {
  /// A fresh, empty UserDefaults for one test.
  private func defaults() -> UserDefaults {
    let name = "TourLandingTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
  }

  @Test func aTargetOnItsWayRestsWhereItsScrollViewSaysUntilTheNextTip() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    let form = UUID()
    let other = UUID()
    let card = CGRect(x: 20, y: 600, width: 360, height: 120)
    let rest = CGRect(x: 20, y: 300, width: 360, height: 120)
    tour.report(.environment, frame: card, mark: UUID(), scroller: form)
    #expect(tour.scroller(of: .environment) == form)
    tour.land(rest, by: form)
    #expect(tour.landing == rest)
    tour.land(nil, by: other)
    #expect(tour.landing == rest)
    tour.land(nil, by: form)
    #expect(tour.landing == nil)
    tour.land(rest, by: form)
    tour.next()
    #expect(tour.landing == nil)
  }

  @Test func theSameTipShownAgainDoesNotWait() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    tour.replay()
    #expect(tour.step == .paper)
    #expect(!tour.settling)
  }

  @Test func aNewTipWaitsOnTheLastLitAreaUntilItsTargetSettles() {
    let tour = Tour(enabled: true, defaults: defaults())
    let card = CGRect(x: 20, y: 100, width: 360, height: 120)
    let room = CGRect(x: 0, y: 0, width: 400, height: 700)
    tour.report(.environment, frame: card, mark: UUID())
    tour.reportRoom(room, mark: UUID())
    tour.replay()
    #expect(!tour.settling)
    #expect(tour.spot == card)
    tour.next()
    #expect(tour.settling)
    #expect(tour.held == card)
    #expect(tour.heldRoom == room)
    tour.next()
    #expect(tour.held == card)
    tour.settled()
    #expect(!tour.settling)
    #expect(tour.held == nil)
    #expect(tour.heldRoom == nil)
    tour.next()
    tour.skip()
    #expect(!tour.settling)
  }

  @Test func twoStepsInOneSettleKnowTheHeldAreaIsOnAnotherScreen() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    for _ in 1..<TourStep.chart.number { tour.next() }
    tour.settled()
    // Chart, then Settings and Alerts before anything settles: the held area is the chart's.
    tour.next()
    tour.next()
    #expect(tour.step == .alerts)
    #expect(tour.heldScreen == .chart)
    #expect(tour.heldElsewhere)
    #expect(tour.slides)
    // Back twice to the chart in the same settle: Settings showed and slides out, so the chart's
    // held area stays unlit until the new target settles.
    tour.back()
    tour.back()
    #expect(tour.step == .chart)
    #expect(tour.heldElsewhere)
    #expect(tour.slides)
    tour.settled()
    #expect(tour.heldScreen == nil)
    #expect(!tour.heldElsewhere)
  }

  @Test func outAndBackBeforeTheScreenChangesKeepsTheHeldArea() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    for _ in 1..<TourStep.days.number { tour.next() }
    tour.settled()
    tour.screenDelay = .seconds(60)
    // Close's screen waits for the last tip to fade; Back comes first: Home never left.
    tour.next()
    #expect(tour.screen == .home)
    tour.back()
    #expect(tour.step == .days)
    #expect(!tour.heldElsewhere)
    #expect(!tour.slides)
  }

  @Test func outAndBackBetweenTabsAfterTheScreenChangedLightsNothing() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    for _ in 1..<TourStep.days.number { tour.next() }
    tour.settled()
    tour.next()
    #expect(tour.screen == .positions)
    tour.back()
    #expect(tour.step == .days)
    #expect(tour.heldElsewhere)
    #expect(!tour.slides)
  }

  @Test func leavingSettingsSlidesSwitchingTabsDoesNot() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    for _ in 1..<TourStep.alerts.number { tour.next() }
    tour.settled()
    tour.next()
    #expect(tour.step == .problems)
    #expect(tour.heldElsewhere)
    #expect(tour.slides)
    tour.settled()
    for _ in 0..<(TourStep.problems.number - TourStep.days.number) { tour.back() }
    tour.settled()
    #expect(tour.step == .days)
    tour.next()
    #expect(tour.heldElsewhere)
    #expect(!tour.slides)
  }

  @Test func aScrollDuringASettleMarksTheHeldAreaScrolledUntilItSettles() {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.replay()
    tour.next()
    tour.settled()
    // A person scrolling while no tip settles marks nothing.
    tour.scroll(true)
    tour.scroll(false)
    #expect(!tour.heldScrolled)
    tour.next()
    tour.scroll(true)
    #expect(tour.scrolling)
    #expect(tour.heldScrolled)
    #expect(!tour.landedInSettle)
    tour.land(CGRect(x: 0, y: 300, width: 300, height: 100), by: UUID())
    #expect(tour.landedInSettle)
    tour.scroll(false)
    #expect(tour.heldScrolled)
    tour.settled()
    #expect(!tour.heldScrolled)
    #expect(!tour.landedInSettle)
  }

  @Test func theScreenFollowsTheTipAndGoesWithTheTour() {
    let tour = Tour(enabled: true, defaults: defaults())
    #expect(tour.screen == nil)
    tour.replay()
    #expect(tour.screen == TourStep.paper.screen)
    for _ in 1..<TourStep.settings.number { tour.next() }
    #expect(tour.screen == .settings)
    tour.skip()
    #expect(tour.screen == nil)
  }

  @Test func withADelayTheScreenChangesOnlyAfterIt() async throws {
    let tour = Tour(enabled: true, defaults: defaults())
    tour.screenDelay = .milliseconds(20)
    tour.replay()
    #expect(tour.screen == .home)
    for _ in 1..<TourStep.close.number { tour.next() }
    #expect(tour.step == .close)
    #expect(tour.screen == .home)
    try await Task.sleep(for: .milliseconds(200))
    #expect(tour.screen == .positions)
  }

  @Test func aScreenSlidingOutKeepsTheBarOnTheScreenPushedOverIt() {
    let tour = Tour(enabled: true, defaults: defaults())
    let home = UUID()
    let settings = UUID()
    let homeRoom = CGRect(x: 0, y: 0, width: 390, height: 700)
    let settingsRoom = CGRect(x: 0, y: 0, width: 390, height: 780)
    tour.reportRoom(homeRoom, mark: home)
    tour.reportRoom(settingsRoom, mark: settings, moved: true)
    #expect(tour.room == settingsRoom)
    tour.reportRoom(homeRoom.offsetBy(dx: -100, dy: 0), mark: home, moved: true)
    #expect(tour.room == settingsRoom)
    tour.roomGone(mark: home)
    #expect(tour.room == settingsRoom)
  }
}
