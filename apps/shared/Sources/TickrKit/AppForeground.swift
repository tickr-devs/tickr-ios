import Foundation
import Synchronization

/// Whether the app is in front, and how many times it went to the background. iOS closes the
/// app's connections when it suspends it (only from the background), so a read on its way at that
/// moment fails although the bot answered it (the bot sees the app hang up): such a failure says
/// nothing about the bot. `APIClient` takes the count before it sends a read, and a read that
/// failed after the count moved is sent once more as soon as the app is in front again, so every
/// screen gets that read's real answer or its real failure. One per app run
/// (`Container.appForeground`); the iOS app calls `wentToBackground()` when its scene enters the
/// background and `cameToFront()` when it is active again. The Mac app never calls them: it is
/// never suspended, so it always counts as in front.
public final class AppForeground: Sendable {
  private struct State {
    var leaves: UInt64 = .zero
    var inFront = true
    /// Reads waiting for the app to come back, by their waiter's id.
    var waiting: [UUID: CheckedContinuation<Void, any Error>] = [:]
  }

  private let state = Mutex(State())

  public init() {}

  /// How many times the app has gone to the background so far.
  public var count: UInt64 { state.withLock { $0.leaves } }

  /// Reads waiting for the app to come back (tests wait for one before they bring it back).
  var waiters: Int { state.withLock { $0.waiting.count } }

  /// Whether the app went to the background since `count` was taken.
  public func leftSince(_ count: UInt64) -> Bool { self.count != count }

  /// The scene entered the background: iOS may suspend the app and cut every request on its way.
  public func wentToBackground() {
    state.withLock {
      $0.leaves += 1
      $0.inFront = false
    }
  }

  /// The scene is active again: the reads waiting for it go on.
  public func cameToFront() {
    let waiting = state.withLock { state in
      state.inFront = true
      defer { state.waiting = [:] }
      return Array(state.waiting.values)
    }
    for waiter in waiting { waiter.resume() }
  }

  /// Returns once the app is in front (at once when it is); throws `CancellationError` when the
  /// waiting task is cancelled first.
  public func inFront() async throws {
    let id = UUID()
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (waiter: CheckedContinuation<Void, any Error>) in
        let now = state.withLock { state -> Bool in
          if state.inFront || Task.isCancelled { return true }
          state.waiting[id] = waiter
          return false
        }
        if now { waiter.resume() }
      }
    } onCancel: {
      state.withLock { $0.waiting.removeValue(forKey: id) }?.resume(throwing: CancellationError())
    }
    try Task.checkCancellation()
  }
}
