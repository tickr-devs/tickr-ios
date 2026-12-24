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

  var body: some View {
    // Where the popover gets less height than it needs (the unfolded iPhone).
    ScrollsWhenTall {
      TradingDayPicker(days: model.days, today: model.today, shown: model.shownDay,
        next: model.response?.nextSessionDay,
        marked: places.calendarDay, mark: { places.markCalendar($0) }, pick: { picked in
          if let picked, picked != model.today { model.selectedDay = picked } else { model.showToday() }
          close()
        })
      .padding(Tokens.Space.l)
      .frame(width: Self.width)
    }
    #if os(iOS)
    .presentationSurface()
    #endif
  }
}
