import Foundation

extension StatusResponseV1 {
  /// The response as the apps show it. A stop the bot watches itself protects its position only
  /// while the bot runs and writes its status: on a stale status, or when the bot is starting,
  /// stopping or stopped, each `watched` stop reads as `missing`, so no screen shows it as
  /// protected. Otherwise the response is returned as read.
  public var shown: StatusResponseV1 {
    guard var status, stale || status.botState != .running else { return self }
    status.position = status.position.map(Self.unwatched)
    status.positions = status.positions.map(Self.unwatched)
    var shown = self
    shown.status = status
    return shown
  }

  /// `position` with a `watched` stop written as `missing`, which it keeps in `stopWasWatched`.
  static func unwatched(_ position: Position) -> Position {
    guard position.stop.state == .watched else { return position }
    var position = position
    position.stop.state = .missing
    position.stopWasWatched = true
    return position
  }
}
