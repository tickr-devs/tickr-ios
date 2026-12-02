import Synchronization

/// Counts the times the app left the foreground. iOS closes the app's connections when it
/// suspends it, so a read on its way at that moment fails although the bot answered (it sees the
/// app hang up): such a failure says nothing about the bot. `APIClient` takes the count before it
/// sends and reports a read whose count moved meanwhile as cancelled, so no screen shows it as a
/// failed read. One per app run (`Container.appForeground`); the apps call `left()` whenever their
/// scene stops being active.
public final class AppForeground: Sendable {
  private let leaves = Mutex<UInt64>(.zero)

  public init() {}

  /// How many times the app has left the foreground so far.
  public var count: UInt64 { leaves.withLock { $0 } }

  /// The app stopped being active: every request on its way may now be cut.
  public func left() {
    leaves.withLock { $0 += 1 }
  }

  /// Whether the app left the foreground since `count` was taken.
  public func leftSince(_ count: UInt64) -> Bool { self.count != count }
}
