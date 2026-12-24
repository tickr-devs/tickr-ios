import Foundation

/// How Settings names the link to the bot, by the same rule in both apps: while the app reconnects
/// by itself it is connecting, as in the header and the status line, never lost.
public enum LinkAnswer: Equatable, Sendable {
  /// The last read answered.
  case connected
  /// No read has answered or failed yet.
  case connecting
  /// Reads fail, and the app reconnects by itself (`ConnectionMessage.reconnectsItself`).
  case reconnecting
  /// Reads fail, and what failed does not pass by itself soon.
  case unreachable

  /// `answered`: a read has answered since the app opened; `failed`: the last one failed;
  /// `message`: what the apps say about the link.
  public static func of(answered: Bool, failed: Bool, message: ConnectionMessage?) -> LinkAnswer {
    if failed { return message?.reconnectsItself == true ? .reconnecting : .unreachable }
    return answered ? .connected : .connecting
  }

  /// The words before the first answer and while the app reconnects by itself: those of the
  /// header and of the Mac's and the iPad's status line.
  public static var connectingWords: LocalizedStringResource { L10n.connectionHeaderConnecting }
  public static var reconnectingWords: LocalizedStringResource { L10n.connectionStatusReconnecting }
}
