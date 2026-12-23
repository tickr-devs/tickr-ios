import SwiftUI
import TickrDesign
import TickrKit

/// The trading day calendar under the toolbar's day (p-daypick, mockup v281): the shared
/// `TradingDayPicker` in a popover about the board's 420 points wide, on the Mac and the iPad.
/// A pick shows the day and closes the popover.
struct TradingDaysPopover: View {
  @Environment(AppModel.self) private var model
  /// Closes the popover.
  let close: () -> Void
  @State private var places = Container.shared.openPlaces()

  /// The popover's width (the p-daypick board's 420 px).
  static let width: CGFloat = 420
  /// The iPad's popover has a dismissing pan that takes a sideways drag first
  /// (`TradingDayPicker.swipeFirst`); a Mac popover has none, so its gestures stay as they are.
  #if os(iOS)
  static let swipeFirst = true
  #else
  static let swipeFirst = false
  #endif

  var body: some View {
    TradingDayPicker(days: model.days, today: model.today, shown: model.shownDay,
      next: model.response?.nextSessionDay, swipeFirst: Self.swipeFirst,
      marked: places.calendarDay, mark: { places.markCalendar($0) }, pick: { picked in
        if let picked, picked != model.today { model.selectedDay = picked } else { model.showToday() }
        close()
      })
    .padding(Tokens.Space.l)
    .frame(width: Self.width)
    .scrollsWhereTaller()
  }
}

extension View {
  /// A popover's content that scrolls where the popover got less height than it needs (the unfolded
  /// Duo): laid out at its own height there, it lost its first and last lines.
  func scrollsWhereTaller() -> some View {
    ViewThatFits(in: .vertical) {
      self
      ScrollView { self }
        .scrollEdgeHints(strip: false)
    }
  }
}
