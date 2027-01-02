import Foundation
import Testing
@testable import TickrKit

/// The contract's backtest stock with parts of it changed in memory.
enum BacktestSamples {
  /// The day of the contract's fixture, in New York winter time: 09:30 is 14:30 UTC.
  static func at(_ utc: String) throws -> Date { try WireTime("2024-01-04T\(utc):00.000Z").date }

  static func stock(
    _ name: String = "backtest-stock-v1.json", _ change: (inout [String: Any]) -> Void = { _ in }
  ) throws -> BacktestStock {
    var object = try #require(JSONSerialization.jsonObject(with: fixture(name)) as? [String: Any])
    change(&object)
    let data = try JSONSerialization.data(withJSONObject: object)
    let read = try Wire.decoder().decode(BacktestStockV1.self, from: data)
    let catalog = try Wire.decoder().decode(BacktestV1.self, from: fixture("backtest-v1.json"))
    return try #require(BacktestStock(read, rules: BacktestRules(catalog.sets.first?.rules ?? [])))
  }

  /// A whole day, 04:00 to 20:00 New York, flat at 10 USD with a candle every minute of `minutes`
  /// (counted from midnight), bought at 10:00 and sold at 10:30, and bought again from 12:00 to 12:20.
  static func wholeDay(
    minutes: [Int] = Array(240..<1200), vwap: String = "10.0000", stops: [(Int, String)] = [(600, "9.5000")]
  ) throws -> BacktestStock {
    try stock { object in
      object["bars"] = minutes.map { minute in
        ["start": utc(minute), "open": "10.0000", "high": "10.0200", "low": "9.9800", "close": "10.0000", "volume": "1000",
          "extended": minute < 570 || minute >= 960,
          "session": minute < 570 ? "pre" : minute < 960 ? "regular" : "after"] as [String: Any]
      }
      object["vwap"] = minutes.map { _ in vwap }
      object["fast_average"] = minutes.map { _ in "10.0000" }
      object["slow_average"] = minutes.map { _ in "8.0000" }
      guard let trade = (object["trades"] as? [[String: Any]])?.first,
        let moment = (object["moments"] as? [[String: Any]])?.first else { return }
      object["trades"] = [(600, 630), (720, 740)].map { bought, sold in
        trade.merging(["signal_at": utc(bought - 1), "bought_at": utc(bought), "sold_at": utc(sold), "buy_price": "10.0100",
          "sell_price": "9.9000", "stops": (bought == 600 ? stops : [(bought, "9.5000")]).map {
            ["since": utc($0.0), "price": $0.1]
          }]) { $1 }
      }
      object["moments"] = [moment.merging(["at": utc(599)]) { $1 },
        moment.merging(["at": utc(719), "checks": [["rule": "price_usd", "holds": false, "value": "1", "limit": "2"]]]) { $1 }]
      object["signals"] = [["rule": "rise_percent", "used": true, "value": "10",
        "spans": [(300, 310), (595, 605), (700, 725), (1000, 1010)].map {
          ["since": utc($0), "until": utc($1)]
        }] as [String: Any]]
    }
  }

  /// `minute` of the New York day as the bot writes a time.
  static func utc(_ minute: Int) -> String {
    let hours = minute / 60 + 5
    return String(format: "2024-01-%02dT%02d:%02d:00.000Z", 4 + hours / 24, hours % 24, minute % 60)
  }

  static func time(_ minute: Int) throws -> Date { try WireTime(utc(minute)).date }
}
