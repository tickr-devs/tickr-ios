import Foundation

// The words of a position close under way (`PositionCloseV1`), shared by both apps, in English with
// their Spanish translation in Resources/Localizable.xcstrings.

/// What a position's Protection says while its close works or is stuck.
public enum CloseStepText {
  /// The heading while the close works.
  public static var closing: LocalizedStringResource {
    LocalizedStringResource("kit.close.closing", defaultValue: "Closing", bundle: L10n.bundle)
  }
  /// The first step: the broker stop is cancelled before the sale.
  public static var stopOff: LocalizedStringResource {
    LocalizedStringResource("kit.close.stopOff", defaultValue: "Stop off", bundle: L10n.bundle)
  }
  /// The second step; argument: the shares the close sells.
  public static func selling(_ quantity: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.close.selling", defaultValue: "Selling \(quantity)", bundle: L10n.bundle)
  }
  /// The second step once part has filled; arguments: shares sold, shares in all.
  public static func soldOf(_ sold: String, _ quantity: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.close.soldOf", defaultValue: "Sold \(sold) of \(quantity)", bundle: L10n.bundle)
  }
  /// The last step.
  public static var sold: LocalizedStringResource {
    LocalizedStringResource("kit.close.sold", defaultValue: "Sold", bundle: L10n.bundle)
  }
  /// The heading once the broker refused the sale.
  public static var refused: LocalizedStringResource {
    LocalizedStringResource("kit.close.refused", defaultValue: "The broker refused the sell", bundle: L10n.bundle)
  }
  public static var refusedLine: LocalizedStringResource {
    LocalizedStringResource("kit.close.refusedLine",
      defaultValue: "The stop is back. Nothing more is sold until you look in the broker app.", bundle: L10n.bundle)
  }
  /// The heading when the sale did not fill in time.
  public static var notFilled: LocalizedStringResource {
    LocalizedStringResource("kit.close.notFilled", defaultValue: "The sell did not fill", bundle: L10n.bundle)
  }
  public static var notFilledLine: LocalizedStringResource {
    LocalizedStringResource("kit.close.notFilledLine",
      defaultValue: "The stop protects what is left. Look in the broker app.", bundle: L10n.bundle)
  }
  /// The heading when the close was asked outside the regular session.
  public static var held: LocalizedStringResource {
    LocalizedStringResource("kit.close.held", defaultValue: "Not sold: market closed", bundle: L10n.bundle)
  }
  public static var heldLine: LocalizedStringResource {
    LocalizedStringResource("kit.close.heldLine",
      defaultValue: "The stop stays. Close it in the broker app.", bundle: L10n.bundle)
  }
  /// The second step when the broker refused the sale.
  public static var refusedStep: LocalizedStringResource {
    LocalizedStringResource("kit.close.refusedStep", defaultValue: "Refused", bundle: L10n.bundle)
  }
  /// The second step when the sale did not fill.
  public static var notFilledStep: LocalizedStringResource {
    LocalizedStringResource("kit.close.notFilledStep", defaultValue: "Not filled", bundle: L10n.bundle)
  }
  /// The second step when the close waits for the regular session.
  public static var heldStep: LocalizedStringResource {
    LocalizedStringResource("kit.close.heldStep", defaultValue: "Not sold", bundle: L10n.bundle)
  }
  /// The first step once a refused or unfilled sale put the broker stop back.
  public static var stopBack: LocalizedStringResource {
    LocalizedStringResource("kit.close.stopBack", defaultValue: "Stop back on", bundle: L10n.bundle)
  }
  /// The first step when the close waits for the regular session and the stop was never taken off.
  public static var stopKept: LocalizedStringResource {
    LocalizedStringResource("kit.close.stopKept", defaultValue: "Stop stays", bundle: L10n.bundle)
  }
  /// The notice of `count` sales that belong together, two or more; `result`: their sum.
  public static func soldTogether(_ count: Int, _ result: String, pastDay: Bool) -> LocalizedStringResource {
    if pastDay {
      return LocalizedStringResource("kit.close.soldTogetherToday",
        defaultValue: "Today: \(count) positions closed · \(result)", bundle: L10n.bundle)
    }
    return LocalizedStringResource("kit.close.soldTogether", defaultValue: "\(count) positions closed · \(result)",
      bundle: L10n.bundle)
  }
  /// The heading while the broker has not confirmed that the stop is off.
  public static var waits: LocalizedStringResource {
    LocalizedStringResource("kit.close.waits", defaultValue: "The close is waiting", bundle: L10n.bundle)
  }
  /// Under it; `partSold`: the close sold a part before it had to wait.
  public static func waitsLine(partSold: Bool) -> LocalizedStringResource { partSold ? waitsPartLine : waitsAllLine }
  private static var waitsAllLine: LocalizedStringResource {
    LocalizedStringResource("kit.close.waitsLine",
      defaultValue: "The broker has not confirmed that the stop is off, so nothing is sold. Look in the broker app.",
      bundle: L10n.bundle)
  }
  private static var waitsPartLine: LocalizedStringResource {
    LocalizedStringResource("kit.close.waitsPartLine",
      defaultValue: "The broker has not confirmed that the stop is off, so nothing more is sold. Look in the broker app.",
      bundle: L10n.bundle)
  }
  /// The first step while the broker has not confirmed that the stop is off.
  public static var stopUnconfirmed: LocalizedStringResource {
    LocalizedStringResource("kit.close.stopUnconfirmed", defaultValue: "Stop not confirmed off", bundle: L10n.bundle)
  }
  /// The second step then.
  public static var waitsStep: LocalizedStringResource {
    LocalizedStringResource("kit.close.waitsStep", defaultValue: "Not sold yet", bundle: L10n.bundle)
  }
  /// The notice once a close sold everything; arguments: symbol, the exit price, the result. With a
  /// past day on screen (`pastDay`) it says the sale is today's.
  public static func soldNotice(
    _ symbol: String, _ price: String, _ result: String, pastDay: Bool
  ) -> LocalizedStringResource {
    if pastDay {
      return LocalizedStringResource("kit.close.soldNoticeToday",
        defaultValue: "Today: \(symbol) sold at \(price) · \(result)", bundle: L10n.bundle)
    }
    return LocalizedStringResource("kit.close.soldNotice", defaultValue: "\(symbol) sold at \(price) · \(result)",
      bundle: L10n.bundle)
  }
}
