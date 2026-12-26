import AppKit
import SwiftUI
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

/// The day calendar in its popover: with room for it all nothing scrolls, and with less the calendar
/// scrolls under its button.
@MainActor
@Suite struct DayPopoverFitTests {
  /// Height of the popover on an unfolded iPhone, less than the calendar with its button needs, in
  /// points.
  static let low: CGFloat = 430
  /// Room for the calendar of any month, in points.
  static let tall: CGFloat = 900

  /// The scroll views the popover draws in `height` points.
  private func scrolls(height: CGFloat) throws -> Int {
    let today = try WireDate("2026-11-16")
    let picker = TradingDayPicker(days: [], today: today, shown: today, next: nil,
      place: .popover(width: TradingDaysPopover.width)) { _ in }
    let view = NSHostingView(rootView: picker)
    view.frame = CGRect(x: 0, y: 0, width: TradingDaysPopover.width, height: height)
    view.layoutSubtreeIfNeeded()
    return count(in: view)
  }

  private func count(in view: NSView) -> Int {
    view.subviews.reduce(view is NSScrollView ? 1 : 0) { $0 + count(in: $1) }
  }

  @Test("The calendar scrolls only where it has less height than it needs")
  func scrollsOnlyWhenLow() throws {
    #expect(try scrolls(height: Self.tall) == 0)
    #expect(try scrolls(height: Self.low) == 1)
  }
}
