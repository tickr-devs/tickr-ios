import Foundation

/// Words of the funnel's stop line (board PFunnelStops, variant A), shared by both apps, in
/// English with their Spanish translation in Resources/Localizable.xcstrings
/// (docs/design-system.md, rule 2).
public enum FunnelStopText {
  /// The trades bought alone, where nothing is said of the open ones: "8 bought".
  public static func bought(_ bought: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.funnelStops.bought", defaultValue: "\(bought) bought", bundle: L10n.bundle)
  }
  /// Every trade is closed: "8 bought · none open now".
  public static func noneOpen(_ bought: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.funnelStops.noneOpen", defaultValue: "\(bought) bought · none open now",
      bundle: L10n.bundle)
  }
  /// Every open position's stop protects it: "11 bought · 1 open, protected".
  public static func openProtected(_ bought: Int, open: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.funnelStops.openProtected", defaultValue: "\(bought) bought · \(open) open, protected",
      bundle: L10n.bundle)
  }
  /// Under the chips: "from 1,695 found today".
  public static func fromFoundToday(_ found: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.funnelStops.fromFoundToday", defaultValue: "from \(found) found today", bundle: L10n.bundle)
  }
  /// The same on a recorded day: "from 1,695 found".
  public static func fromFound(_ found: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.funnelStops.fromFound", defaultValue: "from \(found) found", bundle: L10n.bundle)
  }
  /// "1 of 9 stops refused by the broker".
  public static func refused(_ count: Int, of total: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.funnelStops.refused", defaultValue: "\(count) of \(total) stops refused by the broker",
      bundle: L10n.bundle)
  }
  /// "1 of 9 stops waiting for the broker".
  public static func waiting(_ count: Int, of total: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.funnelStops.waiting", defaultValue: "\(count) of \(total) stops waiting for the broker",
      bundle: L10n.bundle)
  }
  /// Missing stops, and stop records the bot could not read: "1 of 9 positions has no
  /// stop", or "2 of 9 positions have no stop".
  public static func unknown(_ count: Int, of total: Int) -> LocalizedStringResource {
    count == 1
      ? LocalizedStringResource("kit.funnelStops.unknownOne", defaultValue: "1 of \(total) positions has no stop",
        bundle: L10n.bundle)
      : LocalizedStringResource("kit.funnelStops.unknownMany",
        defaultValue: "\(count) of \(total) positions have no stop", bundle: L10n.bundle)
  }

  /// A trade's stop the broker refused, in words: "refused".
  public static var refusedState: LocalizedStringResource {
    LocalizedStringResource("kit.funnelStops.refusedState", defaultValue: "refused", bundle: L10n.bundle)
  }

  /// A chip: its count in bold, then its words ("**9** at broker", "**1** refused"); Markdown, read
  /// with `AttributedString(localized:)`.
  public static func chip(_ kind: FunnelStops.Kind, count: Int) -> LocalizedStringResource {
    switch kind {
    case .broker:
      LocalizedStringResource("kit.funnelStops.chip.broker", defaultValue: "**\(count)** at broker", bundle: L10n.bundle)
    case .bot:
      LocalizedStringResource("kit.funnelStops.chip.bot", defaultValue: "**\(count)** by bot", bundle: L10n.bundle)
    case .refused:
      LocalizedStringResource("kit.funnelStops.chip.refused", defaultValue: "**\(count)** refused", bundle: L10n.bundle)
    case .missing:
      LocalizedStringResource("kit.funnelStops.chip.missing", defaultValue: "**\(count)** missing", bundle: L10n.bundle)
    case .waiting:
      LocalizedStringResource("kit.funnelStops.chip.waiting", defaultValue: "**\(count)** waiting", bundle: L10n.bundle)
    case .unknown:
      LocalizedStringResource("kit.funnelStops.chip.unknown", defaultValue: "**\(count)** unknown", bundle: L10n.bundle)
    }
  }
}
