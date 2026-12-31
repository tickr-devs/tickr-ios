import Foundation

/// A share count as the apps show it, on every card and chart: thousands grouped with "," in every
/// region and every decimal of the count kept ("120", "12,500", "1.2345"), never rounded or padded.
public enum ShareCount {
  public static func text(_ count: Decimal) -> String {
    count.formatted(Decimal.FormatStyle(locale: Wire.numberLocale).precision(.fractionLength(0...max(0, -count.exponent))))
  }
}

extension DecimalString {
  /// A share count as the apps show it ("1,250"); `text` is the bot's own writing of it ("1250").
  public var grouped: String { ShareCount.text(value) }
}
