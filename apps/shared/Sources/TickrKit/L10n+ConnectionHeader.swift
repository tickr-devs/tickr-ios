import Foundation

/// Texts of the link's state in the header and the status line (board PSockConn, variant D).
extension L10n {
  /// The header's title while the app reconnects by itself.
  static var connectionHeaderConnecting: LocalizedStringResource {
    LocalizedStringResource("kit.connection.header.connecting", defaultValue: "Connecting…", bundle: bundle)
  }
  /// The header's title once the bot stops answering.
  static var connectionHeaderNone: LocalizedStringResource {
    LocalizedStringResource("kit.connection.header.none", defaultValue: "No connection", bundle: bundle)
  }
  /// Under the header's title while it reconnects; argument: the last answer's time ("10:42").
  static func connectionHeaderShowing(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.header.showing", defaultValue: "showing \(time)", bundle: bundle)
  }
  /// Under the header's title once the bot stops answering; argument: the last answer's time.
  static func connectionHeaderSince(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.header.since", defaultValue: "since \(time) · Try now ›", bundle: bundle)
  }
  /// Under the header's title with no answer since the app opened.
  static var connectionHeaderTryNow: LocalizedStringResource {
    LocalizedStringResource("kit.connection.header.tryNow", defaultValue: "Try now ›", bundle: bundle)
  }
  /// The Mac's and the iPad's status line while the app reconnects by itself.
  static var connectionStatusReconnecting: LocalizedStringResource {
    LocalizedStringResource("kit.connection.status.reconnecting", defaultValue: "Reconnecting…", bundle: bundle)
  }
  /// The same once the bot stops answering; argument: the last answer's time.
  static func connectionStatusNoneSince(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.status.noneSince", defaultValue: "No connection since \(time)", bundle: bundle)
  }
}

/// The Mac's and the iPad's status line until the bot's first status.
public enum LinkStatusText {
  /// Before the first answer.
  public static var connecting: LocalizedStringResource { L10n.connectionHeaderConnecting }
  /// The bot answered without a status of its own.
  public static var noStatus: LocalizedStringResource { L10n.connectionWordNoBotStatus }
  /// Once a first read failed.
  public static var noAnswer: LocalizedStringResource {
    LocalizedStringResource("kit.connection.status.noAnswer", defaultValue: "No answer from the bot", bundle: L10n.bundle)
  }
}
