import Foundation
import Testing
@testable import TickrKit

/// Where a tour target that its screen scrolls into view will rest (`Tour.land(_:by:)`).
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
}
