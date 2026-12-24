import Foundation

extension ReasonParam {
  /// Around a value's name in a reason sentence: {name}.
  static let tokenStart: Character = "{"
  static let tokenEnd: Character = "}"

  /// Between a counted value's name and its word forms: {name#one|other}.
  static let formsStart: Character = "#"
  static let formsSeparator: Character = "|"
  /// The value that takes the `one` form.
  static let one = "1"
  /// Right before a value's {name}: the value is an amount in dollars.
  static let dollar: Character = "$"

  /// `template` with each {name} of `names` replaced by its value, in one pass, so a value that
  /// itself holds braces stays as sent, and each {name#one|other} by the form that agrees with
  /// the value ("1 share", "2 shares"). A `$` before {name} makes the value an amount ("$1,240").
  /// Nil when the bot did not send one of the values, or sent an amount that is not a number;
  /// a brace pair that is not one of `names` stays as written.
  static func fill(_ template: String, names: [ReasonParam], params: [String: String]) -> String? {
    guard names.allSatisfy({ params[$0.rawValue] != nil }) else { return nil }
    let wanted = Set(names.map(\.rawValue))
    var result = ""
    var rest = template[...]
    while let start = rest.firstIndex(of: tokenStart), let end = rest[start...].firstIndex(of: tokenEnd) {
      result += rest[..<start]
      let token = rest[rest.index(after: start)..<end]
      let name = String(token.prefix { $0 != formsStart })
      if wanted.contains(name), let value = params[name] {
        let forms = token.drop { $0 != formsStart }.dropFirst()
        let filled: String = forms.isEmpty && token.count == name.count ? value : form(of: forms, for: value)
        if result.last == dollar {
          guard let amount = amount(filled) else { return nil }
          result.removeLast()
          result += amount
        } else {
          result += filled
        }
      } else {
        result += rest[start...end]
      }
      rest = rest[rest.index(after: end)...]
    }
    return result + rest
  }

  /// "$1,240", "$8.20", "−$12": an amount as the bot sent it ("1240"), its cents only where it has
  /// any and every decimal it was sent with ("$0.004"), never rounded; grouped with "," in every
  /// language. Nil for what is not a number.
  static func amount(_ value: String) -> String? {
    guard let number = Self.number(value) else { return nil }
    let decimals = Swift.max(cents, value.split(separator: point).dropFirst().first?.count ?? 0)
    let digits = number.formatted(.number.precision(.fractionLength(cents...decimals)).locale(Wire.numberLocale))
    let body = (digits.hasSuffix(wholeTail) ? String(digits.dropLast(wholeTail.count)) : digits).replacing("-", with: "")
    return (number < 0 ? minus : "") + String(dollar) + body
  }

  /// `value` as a number when all of it is one: digits, with a minus and decimals where it has them.
  static func number(_ value: String) -> Decimal? {
    let digits = value.hasPrefix("-") ? value.dropFirst() : value[...]
    let parts = digits.split(separator: point, maxSplits: 1, omittingEmptySubsequences: false)
    guard parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
    return Decimal(string: value, locale: Wire.numberLocale)
  }

  /// Between a number's whole part and its decimals, on the wire.
  private static let point: Character = "."
  /// The form of an amount: the decimals of its cents, the tail of a whole one, the minus of one
  /// below zero.
  private static let cents = 2
  private static let wholeTail = ".00"
  private static let minus = "\u{2212}"

  /// The `one` form of "one|other" for the value 1, else the `other` form.
  private static func form(of forms: Substring, for value: String) -> String {
    let both = forms.split(separator: formsSeparator, maxSplits: 1, omittingEmptySubsequences: false)
    guard value != one, let other = both.dropFirst().first else { return String(both[0]) }
    return String(other)
  }
}

/// One way the bot words a reason code (api/reasons.py shapes): the sentence, naming each value
/// of `names` as {name}.
public struct ReasonSentence: Sendable {
  public let template: LocalizedStringResource
  public let names: [ReasonParam]

  public init(_ template: LocalizedStringResource, _ names: [ReasonParam]) {
    self.template = template
    self.names = names
  }

  /// The sentence with the values the bot sent; nil when one of them is missing. A date the bot
  /// sends ("2026-11-28") reads as the apps write a day ("Sat Nov 28"), never as the wire's.
  public func text(_ params: [String: String]) -> String? {
    ReasonParam.fill(String(localized: template), names: names, params: params.mapValues(Self.readable))
  }

  static func readable(_ value: String) -> String {
    (try? WireDate(value)).map { $0.dayText() } ?? value
  }
}
