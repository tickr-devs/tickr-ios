import Foundation

/// The words of a bot that is down (`Unattended`, `Headline.botDown`).
extension L10n {
  /// The headline of a bot whose state this app does not know.
  static var unattendedUnknown: LocalizedStringResource {
    LocalizedStringResource("kit.unattended.unknown", defaultValue: "Bot in an unknown state", bundle: bundle)
  }
  /// Since when the bot is down; argument: the New York time ("10:48").
  static func unattendedSince(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.unattended.since", defaultValue: "Since \(time) ET", bundle: bundle)
  }
  /// The same on an earlier day; arguments: the day ("Mon Dec 21") and the New York time.
  static func unattendedSinceDay(_ day: String, _ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.unattended.sinceDay", defaultValue: "Since \(day) at \(time) ET", bundle: bundle)
  }
  /// After the time: how many positions are open.
  static func unattendedOpen(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.unattended.open", defaultValue: "\(count) positions open", bundle: bundle)
  }
  static var unattendedNone: LocalizedStringResource {
    LocalizedStringResource("kit.unattended.none", defaultValue: "no open position", bundle: bundle)
  }
}

extension StopText {
  /// What nobody does for the one position of a stopped bot (`stoppedBody` for several).
  public static var stoppedBodyOne: LocalizedStringResource {
    LocalizedStringResource("kit.stop.stoppedBodyOne",
      // swiftlint:disable:next line_length
      defaultValue: "The bot no longer watches this position. It closes only at the broker, by its stop or your own order. Broker stops are day orders and expire at 4:00 PM ET, so a position can stay overnight without a stop.",
      bundle: L10n.bundle)
  }
  /// `lastKnown` over one position.
  public static func lastKnownOne(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.stop.lastKnownOne",
      defaultValue: "Last known from the broker at \(time) ET. On start the bot reads the broker again and takes it back.",
      bundle: L10n.bundle)
  }
  /// `lastKnownUnknown` over one position.
  public static var lastKnownUnknownOne: LocalizedStringResource {
    LocalizedStringResource("kit.stop.lastKnownUnknownOne",
      defaultValue: "The bot's last status has no broker read time. On start the bot reads the broker again and takes it back.",
      bundle: L10n.bundle)
  }
  /// What nobody may be doing for the position of a bot that stopped answering.
  public static var silentBodyOne: LocalizedStringResource {
    LocalizedStringResource("kit.stop.silentBodyOne",
      // swiftlint:disable:next line_length
      defaultValue: "The bot may have stopped, so nobody may be watching this position. It closes only at the broker, by its stop or your own order. Broker stops are day orders and expire at 4:00 PM ET, so a position can stay overnight without a stop.",
      bundle: L10n.bundle)
  }
  /// The same for several positions.
  public static var silentBody: LocalizedStringResource {
    LocalizedStringResource("kit.stop.silentBody",
      // swiftlint:disable:next line_length
      defaultValue: "The bot may have stopped, so nobody may be watching these positions. They close only at the broker, by their stop or your own orders. Broker stops are day orders and expire at 4:00 PM ET, so a position can stay overnight without a stop.",
      bundle: L10n.bundle)
  }
  /// The same for a bot whose state this app does not know.
  public static var unknownBody: LocalizedStringResource {
    LocalizedStringResource("kit.stop.unknownBody",
      // swiftlint:disable:next line_length
      defaultValue: "This app does not know the state the bot reports, so the bot may not be trading or watching stops. Check the stop in your broker’s app, then update this app.",
      bundle: L10n.bundle)
  }
  /// Under the table where no Start is offered: only the time of the bot's last broker read.
  public static func lastKnownTime(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.stop.lastKnownTime", defaultValue: "Last known from the broker at \(time) ET.",
      bundle: L10n.bundle)
  }
}
