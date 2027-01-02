import Foundation
import Observation

/// What is open over a screen: the day calendar, the Symbols screen with its search, Risk, a closed
/// trade. The iPhone screens and the Mac screens are two sets of views, and folding or unfolding a
/// Duo (or resizing an iPad window) puts one in the other's place; both read this one, so what was
/// open stays open. It also keeps the period of the chart shown last, so the other layout's chart
/// opens on it.
@MainActor
@Observable
public final class OpenPlaces {
  /// The set of screens shown: the iPhone's, or the Mac's (also on iPad and the unfolded Duo).
  public enum Layout: Sendable { case phone, wide }

  /// One closed trade, as every document of it names it.
  public struct TradeKey: Hashable, Sendable {
    public let symbol: String
    public let openedAt: Date

    public init(symbol: String, openedAt: Date) {
      self.symbol = symbol
      self.openedAt = openedAt
    }
  }

  /// The layout shown now. A sheet that goes away with the layout it belonged to says it was
  /// closed; `isShown` tells that from the person closing it.
  public var layout: Layout = .wide
  /// The trading days' calendar is open. `showsCalendar` says when a layout may put it up.
  public private(set) var calendar = false {
    didSet { if !calendar { calendarDay = nil } }
  }
  /// The day marked in the open calendar and not shown yet; nil: none marked.
  public private(set) var calendarDay: WireDate?
  /// The layouts whose own calendar is on screen, from its first frame until it has gone.
  private var calendarsUp: Set<Layout> = []
  /// The Symbols screen's tab while that screen is open over Home or the Overview; nil: closed.
  public var symbolsTab: SymbolsTab? {
    didSet { if symbolsTab == nil { symbolsSearch = "" } }
  }
  /// What was typed in the Symbols screen's search field.
  public var symbolsSearch = ""
  /// The Risk screen is pushed on the iPhone's Home; on the Mac screens it is a section of its own.
  public var riskShown = false
  /// The Model lab is pushed on the iPhone's Backtest; on the Mac screens it is a section of its own.
  public var labShown = false
  /// The closed trade the person opened; nil: none.
  public var trade: TradeKey?
  /// The period of the chart shown last; nil before the first one.
  public private(set) var chartPeriod: ChartPeriod?

  public init() {}

  /// Whether `layout` is the one shown: only its views may close what is open.
  public func isShown(_ layout: Layout) -> Bool { self.layout == layout }

  /// The period a chart that comes on screen with `own` shows: the one shown last, in either
  /// layout; its own when it is the first.
  public func chartOpens(with own: ChartPeriod?) -> ChartPeriod? {
    if chartPeriod == nil { chartPeriod = own }
    return chartPeriod
  }

  /// The chart on screen shows `period` now.
  public func chartShows(_ period: ChartPeriod?) {
    if let period { chartPeriod = period }
  }

  /// Whether `layout` puts its calendar up now: only once the other one's has gone. A sheet asked
  /// for while another presentation still goes away is never shown, and says so to nobody.
  public func showsCalendar(_ layout: Layout) -> Bool {
    calendar && isShown(layout) && calendarsUp.subtracting([layout]).isEmpty
  }

  /// Opens or closes the calendar for `layout`, whose button was pressed or whose sheet went away.
  /// Pressed while it counts as open, it opens anew, so the button never goes dead.
  public func setCalendar(_ open: Bool, from layout: Layout) {
    guard isShown(layout) else { return }
    guard open, calendar else { return calendar = open }
    calendar = false
    calendarsUp = []
    Task { calendar = true }
  }

  /// Remembers the day marked in the open calendar. The Mac's own window keeps its calendar itself,
  /// so nothing is remembered there.
  public func markCalendar(_ day: WireDate) {
    if calendar { calendarDay = day }
  }

  /// The calendar of `layout` came on screen, or has gone from it.
  public func calendarIs(up: Bool, in layout: Layout) {
    if up { calendarsUp.insert(layout) } else { calendarsUp.remove(layout) }
  }
}

extension DayTrade {
  /// The trade as `OpenPlaces` names it.
  public var key: OpenPlaces.TradeKey { OpenPlaces.TradeKey(symbol: symbol, openedAt: openedAt.date) }
}
