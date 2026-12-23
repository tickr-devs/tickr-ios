import Foundation
import Observation

/// What is open over a screen: the day calendar, the Symbols screen with its search, a closed
/// trade. The iPhone screens and the Mac screens are two sets of views, and folding or unfolding a
/// Duo (or resizing an iPad window) puts one in the other's place; both read this one, so what was
/// open stays open.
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
  /// The trading days' calendar is open.
  public var calendar = false
  /// The Symbols screen's tab while that screen is open over Home or the Overview; nil: closed.
  public var symbolsTab: SymbolsTab? {
    didSet { if symbolsTab == nil { symbolsSearch = "" } }
  }
  /// What was typed in the Symbols screen's search field.
  public var symbolsSearch = ""
  /// The closed trade the person opened; nil: none.
  public var trade: TradeKey?

  public init() {}

  /// Whether `layout` is the one shown: only its views may close what is open.
  public func isShown(_ layout: Layout) -> Bool { self.layout == layout }
}

extension DayTrade {
  /// The trade as `OpenPlaces` names it.
  public var key: OpenPlaces.TradeKey { OpenPlaces.TradeKey(symbol: symbol, openedAt: openedAt.date) }
}
