import Foundation

/// Texts of the chart on the whole screen: its top line and its side column.
public enum FullChartWords {
  static var bundle: LocalizedStringResource.BundleDescription { L10n.bundle }

  /// The button on the chart that opens it on the whole screen (VoiceOver).
  public static var open: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.open", defaultValue: "Full screen chart", bundle: bundle)
  }

  /// The × that leaves the whole-screen chart (VoiceOver).
  public static var close: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.close", defaultValue: "Close full screen", bundle: bundle)
  }

  /// The symbol's button, which opens the day's symbols (VoiceOver).
  public static var chooseSymbol: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.chooseSymbol", defaultValue: "Choose a symbol", bundle: bundle)
  }

  /// Title of the day's symbols.
  public static var symbols: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.symbols", defaultValue: "Symbols of the day", bundle: bundle)
  }

  /// The shown candles' figures in the top line.
  public static var high: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.high", defaultValue: "High", bundle: bundle)
  }
  public static var low: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.low", defaultValue: "Low", bundle: bundle)
  }
  public static var opening: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.opening", defaultValue: "Open", bundle: bundle)
  }
  public static var previousClose: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.previousClose", defaultValue: "Prev close", bundle: bundle)
  }
  public static var volume: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.volume", defaultValue: "Volume", bundle: bundle)
  }
  public static var spread: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.spread", defaultValue: "Spread", bundle: bundle)
  }

  /// The side column's sections and rows.
  public static var bidAsk: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.bidAsk", defaultValue: "Bid and ask", bundle: bundle)
  }
  public static var bid: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.bid", defaultValue: "Bid", bundle: bundle)
  }
  public static var ask: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.ask", defaultValue: "Ask", bundle: bundle)
  }
  public static var position: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.position", defaultValue: "Position", bundle: bundle)
  }
  public static var shares: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.shares", defaultValue: "Shares", bundle: bundle)
  }
  public static var now: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.now", defaultValue: "Now", bundle: bundle)
  }
  public static var stop: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.stop", defaultValue: "Stop", bundle: bundle)
  }

  /// The bot's trades of today, and of a past day.
  public static var botToday: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.botToday", defaultValue: "Bot today", bundle: bundle)
  }
  public static var botThatDay: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.botThatDay", defaultValue: "Bot that day", bundle: bundle)
  }
  public static var noTrades: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.noTrades", defaultValue: "No trades", bundle: bundle)
  }

  /// A closed trade's result in dollars.
  public static var tradeResult: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.tradeResult", defaultValue: "Trade result", bundle: bundle)
  }

  /// The side column's handle (VoiceOver).
  public static var showSide: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.showSide", defaultValue: "Show quote and position", bundle: bundle)
  }
  public static var hideSide: LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.hideSide", defaultValue: "Hide quote and position", bundle: bundle)
  }

  /// A fill's row: "10:31 Bought".
  public static func bought(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.bought", defaultValue: "\(time) Bought", bundle: bundle)
  }
  public static func sold(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.sold", defaultValue: "\(time) Sold", bundle: bundle)
  }

  /// The chart follows the market, with New York's time.
  public static func liveAt(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.liveAt", defaultValue: "Live · \(time)\u{00A0}ET", bundle: bundle)
  }

  /// A fill or a position: "370 @ 0.5243".
  public static func sharesAt(_ quantity: String, _ price: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.fullChart.sharesAt", defaultValue: "\(quantity) @ \(price)", bundle: bundle)
  }
}
