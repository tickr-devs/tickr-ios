import SwiftUI
import TickrKit
#if os(iOS)
import UIKit
#endif

/// The trading day calendar (p-daypick): a quick chip back to today and one to the last trading day, a
/// Monday-to-Friday month with each trading day's result and its marks (closed, half day, needs a
/// look, next session), a legend with the month's total, the picked day's summary and Show this
/// day. The iPhone's day sheet and the Mac and iPad day popover; read from GET /days alone.
public struct TradingDayPicker: View {
  /// Points a sideways swipe on the month travels before it counts, and before it changes the
  /// month.
  static let swipeStart: CGFloat = 20
  static let swipeDistance: CGFloat = 40
  /// Largest text size of the month's grid: five columns of a result such as "−$1,234" fit a
  /// 375 pt phone up to it (at the two sizes above it they need about 420 pt).
  static let largestGridText = DynamicTypeSize.xLarge
  /// Accessibility id of the calendar, for the UI tests.
  public static let id = "day-picker"

  let days: [DaySummary]
  let today: WireDate
  let next: WireDate?
  let pick: @MainActor (WireDate?) -> Void
  /// Told each day marked in the grid, before Show this day.
  let mark: @MainActor (WireDate) -> Void
  /// Only these days can be picked (the Lab's replay days), recorded or not; nil: every recorded
  /// day and today. Without it there are no quick chips (no live today to go back to).
  let only: Set<WireDate>?
  /// The width of the popover the calendar fills, in points: it then brings its own inset and, given
  /// less height than it needs, scrolls under its button. nil: in a sheet, which does that itself.
  let popover: CGFloat?
  @State private var month: DayCalendar.Month
  @State private var chosen: WireDate
  /// Where the calendar of a low popover is scrolled.
  @State private var place = ScrollPosition(edge: .top)

  /// `shown` the day shown now (today when live); `next` the day of the bot's next run by its
  /// schedule; `marked` the day the calendar opens on where it was open before in another layout; `popover` the
  /// width of the popover it fills;
  /// `pick` shows a day (nil: today, live).
  public init(
    days: [DaySummary], today: WireDate, shown: WireDate, next: WireDate?,
    only: Set<WireDate>? = nil, marked: WireDate? = nil, popover: CGFloat? = nil,
    mark: @escaping @MainActor (WireDate) -> Void = { _ in },
    pick: @escaping @MainActor (WireDate?) -> Void
  ) {
    self.only = only
    self.popover = popover
    self.days = days
    self.today = today
    self.next = next
    self.pick = pick
    self.mark = mark
    _month = State(initialValue: DayCalendar.Month(marked ?? shown))
    _chosen = State(initialValue: marked ?? shown)
  }

  private var months: [DayCalendar.Month] {
    guard let only else { return DayCalendar.months(days, including: today) }
    return Set(only.map { DayCalendar.Month($0) }).sorted(by: >)
  }
  /// The months before and after the shown one that hold a recorded day (or today).
  private var previousMonth: DayCalendar.Month? { months.first { $0 < month } }
  private var nextMonth: DayCalendar.Month? { months.last { $0 > month } }

  public var body: some View {
    arranged
    .animation(Tokens.Motion.standard, value: month)
    .sensoryFeedback(.selection, trigger: chosen)
    .onChange(of: chosen) { _, day in mark(day) }
    #if os(macOS)
    // On the Mac ← → move between the days that can be picked and Return shows the one moved to.
    .focusable()
    .focusEffectDisabled()
    .onKeyPress(.leftArrow) { move(-1) }
    .onKeyPress(.rightArrow) { move(1) }
    .onKeyPress(.return) {
      pick(picked)
      return .handled
    }
    #endif
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(Self.id)
  }

  /// The calendar over its button. In a popover lower than both (the unfolded iPhone) the button
  /// stands as a bar and the calendar scrolls under it: scrolled together, the button lay below the
  /// popover's edge with nothing to say so.
  @ViewBuilder private var arranged: some View {
    if let popover {
      ViewThatFits(in: .vertical) {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          page
          show
        }
        .padding(Tokens.Space.l)
        ScrollView(.vertical) { page.padding([.horizontal, .top], Tokens.Space.l) }
          .scrollBounceBehavior(.basedOnSize)
          .scrollEdgeHints()
          .scrollPosition($place)
          // The marked day's result stands last: a pick brings it into view over the button.
          .onChange(of: chosen) { withAnimation(Tokens.Motion.standard) { place.scrollTo(edge: .bottom) } }
          .safeAreaBar(edge: .bottom, spacing: Tokens.Space.m) {
            show.padding([.horizontal, .bottom], Tokens.Space.l)
          }
      }
      .frame(width: popover)
    } else {
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        page
        show
      }
    }
  }

  /// Everything over the button.
  private var page: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      if only == nil { chips }
      header
      DayPickGrid(month: month, days: days, today: today, next: next, only: only, chosen: chosen) { chosen = $0 }
        .id(month)
        // Five columns hold the month's figures up to `largestGridText`; past it a cell's figure
        // would push the grid off the screen. The chips, the month, the summary and the button
        // keep growing, and a long press on a day shows its words large.
        .dynamicTypeSize(...Self.largestGridText)
        .contentShape(Rectangle())
        // A tap ends before the swipe's least distance, so the cells' own taps still pick a day.
        .modifier(MonthSwipe(turn: turn))
      DayPickLegend(days: DayPick.recordedDays(in: month, days: days),
        total: DayCalendar.total(of: month, days: days.filter { $0.session != .closed }))
      DayPickSummary(day: chosen, summary: days.first { $0.day == chosen }, today: today)
    }
  }

  private var show: some View {
    Button {
      pick(picked)
    } label: {
      Text(DayPickWords.show).frame(maxWidth: .infinity)
    }
    .buttonStyle(.action(.primary))
  }

  /// Today, live, shown at once; the last trading day, picked in the grid for Show this day.
  private var chips: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.s) { chipButtons }
      VStack(alignment: .leading, spacing: Tokens.Space.s) { chipButtons }
    }
  }

  @ViewBuilder
  private var chipButtons: some View {
    Button {
      pick(nil)
    } label: {
      HStack(spacing: Tokens.Space.xs) {
        Circle()
          .fill(Palette.accent)
          .frame(width: Tokens.Size.dotSmall, height: Tokens.Size.dotSmall)
          .accessibilityHidden(true)
        Text(DayPickWords.todayLive)
      }
    }
    .buttonStyle(.chip(selected: chosen == today, tone: .accent))
    if let last = DayPick.lastTradingDay(days, before: today) {
      Button {
        chosen = last
        month = DayCalendar.Month(last)
      } label: {
        Text(DayPickWords.lastDay)
      }
      .buttonStyle(.chip(selected: chosen == last))
    }
  }

  /// ‹ November 2026 ›: the arrows always, the one that leads nowhere dimmed. When the month's
  /// words don't fit whole between the arrows (the largest text sizes) the month takes its own
  /// line over them, wrapping only between its words.
  private var header: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.s) {
        previousArrow
        Spacer(minLength: 0)
        monthTitle.fixedSize()
        Spacer(minLength: 0)
        nextArrow
      }
      VStack(spacing: Tokens.Space.xs) {
        monthTitle.fixedSize(horizontal: false, vertical: true)
        HStack(spacing: Tokens.Space.s) {
          previousArrow
          Spacer(minLength: 0)
          nextArrow
        }
      }
    }
    .buttonStyle(.glyph)
  }

  private var previousArrow: some View {
    Button {
      if let previous = previousMonth { month = previous }
    } label: {
      arrow(Symbols.previous)
    }
    .disabled(previousMonth == nil)
    .accessibilityLabel(Text(DayPickWords.previousMonth))
  }

  private var nextArrow: some View {
    Button {
      if let later = nextMonth { month = later }
    } label: {
      arrow(Symbols.next)
    }
    .disabled(nextMonth == nil)
    .accessibilityLabel(Text(DayPickWords.nextMonth))
  }

  @ViewBuilder private var monthTitle: some View {
    if let first = month.firstDay {
      Text(verbatim: first.formatted(Self.monthStyle))
        .font(Tokens.Typography.calloutMono.bold())
        .foregroundStyle(Palette.textPrimary)
        .multilineTextAlignment(.center)
        .contentTransition(.opacity)
    }
  }

  /// A month's name and year, in New York's calendar whatever the device's time zone.
  static var monthStyle: Date.FormatStyle {
    var style = Date.FormatStyle.dateTime.month(.wide).year()
    style.timeZone = WireDate.newYork.timeZone
    return style
  }

  private func arrow(_ symbol: String) -> some View {
    Image(systemName: symbol)
      .font(Tokens.Typography.chevron)
      .foregroundStyle(Palette.infoText)
      .frame(minWidth: Tokens.Size.touchTarget, minHeight: Tokens.Size.touchTarget)
      .dimmedWhenDisabled()
  }

  /// What Show this day shows: the chosen day; nil for today, live (never in a calendar of given
  /// days, which has no live day).
  private var picked: WireDate? { chosen == today && only == nil ? nil : chosen }

  /// The days ← → step through, oldest first: the given days, else the recorded open days and
  /// today.
  private var pickable: [WireDate] {
    if let only { return only.sorted() }
    return Array(Set(days.filter { $0.session != .closed }.map(\.day) + [today])).sorted()
  }

  /// Moves the picked day `step` places among `pickable`, and the month with it.
  private func move(_ step: Int) -> KeyPress.Result {
    let order = pickable
    guard let index = order.firstIndex(of: chosen) else { return .ignored }
    let target = index + step
    guard order.indices.contains(target) else { return .handled }
    chosen = order[target]
    month = DayCalendar.Month(chosen)
    return .handled
  }

  /// Turns the month after a sideways drag of `distance` points: to the right the month before, to
  /// the left the month after.
  private func turn(_ distance: CGFloat) {
    if distance > Self.swipeDistance, let previous = previousMonth {
      month = previous
    } else if distance < -Self.swipeDistance, let later = nextMonth {
      month = later
    }
  }
}

/// The month's sideways swipe. On the iPhone and the iPad it is `SidewaysPan`: with a SwiftUI drag
/// there, even one beside the other gestures, the sheet and the popover do not scroll by the days.
private struct MonthSwipe: ViewModifier {
  /// Told how far the finger went sideways, in points.
  let turn: @MainActor (CGFloat) -> Void

  func body(content: Content) -> some View {
    #if os(iOS)
    content.gesture(SidewaysPan(ended: turn))
    #else
    content.simultaneousGesture(
      DragGesture(minimumDistance: TradingDayPicker.swipeStart).onEnded { turn($0.translation.width) })
    #endif
  }
}

#if os(iOS)
/// A sideways drag that the scroll view and the popover around it wait for: an iPad popover's own
/// dismissing pan would else take it, and the month would never turn. A drag that starts
/// up or down is none, and fails at once, so the scroll view takes it: a SwiftUI drag put first
/// takes every direction, and the calendar could not be scrolled by its days.
private struct SidewaysPan: UIGestureRecognizerRepresentable {
  /// Told how far the finger went sideways, in points, as it lifts.
  let ended: @MainActor (CGFloat) -> Void

  func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

  func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
    let pan = UIPanGestureRecognizer()
    pan.delegate = context.coordinator
    return pan
  }

  func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
    if pan.state == .ended { ended(pan.translation(in: pan.view).x) }
  }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
      guard let pan = gesture as? UIPanGestureRecognizer else { return false }
      let speed = pan.velocity(in: pan.view)
      return abs(speed.x) > abs(speed.y)
    }

    func gestureRecognizer(
      _ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool {
      other is UIPanGestureRecognizer
    }
  }
}
#endif

/// The month's weeks, Monday to Friday, under the weekdays' short names.
struct DayPickGrid: View {
  let month: DayCalendar.Month
  let days: [DaySummary]
  let today: WireDate
  let next: WireDate?
  let only: Set<WireDate>?
  let chosen: WireDate
  let choose: (WireDate) -> Void

  var body: some View {
    let largest = DayPick.largest(in: month, days: days)
    Grid(horizontalSpacing: Tokens.Space.xs, verticalSpacing: Tokens.Space.xs) {
      GridRow {
        ForEach(Self.weekdays, id: \.self) { name in
          Text(verbatim: name)
            .font(Tokens.Typography.label)
            .foregroundStyle(Palette.textQuaternary)
            .frame(maxWidth: .infinity)
        }
      }
      .accessibilityHidden(true)
      ForEach(Array(DayCalendar.weeks(of: month, days: days).enumerated()), id: \.offset) { _, week in
        GridRow {
          ForEach(Array(week.enumerated()), id: \.offset) { _, cell in
            if let cell {
              DayPickCell(day: cell.day,
                kind: DayPick.kind(cell.day, summary: cell.summary, today: today, next: next, only: only),
                largest: largest, chosen: cell.day == chosen) { choose(cell.day) }
            } else {
              Color.clear.frame(maxWidth: .infinity, minHeight: DayPickCell.height)
            }
          }
        }
      }
    }
  }

  /// Short weekday names, Monday to Friday, in the user's language.
  static var weekdays: [String] {
    let names = Calendar.current.shortStandaloneWeekdaySymbols
    return Array(names[(DayCalendar.monday - 1)...(DayCalendar.friday - 1)])
  }
}
