import Testing

@testable import TickrScreens

/// A toast leaves by itself, and never from under a finger.
@MainActor
struct ToastTimersTests {
  /// How long the tests' toasts stay, and a wait well past it.
  static let time: Duration = .milliseconds(50)
  static let past: Duration = .milliseconds(400)

  @Test("A toast leaves once its time is up")
  func leaves() async throws {
    let timers = ToastTimers(time: Self.time)
    await withCheckedContinuation { done in timers.start("a") { done.resume() } }
  }

  @Test("A toast under a finger stays past its time, and leaves after the finger lifted")
  func waitsForTheFinger() async throws {
    let timers = ToastTimers(time: Self.time)
    var left: [String] = []
    timers.start("held") { left.append("held") }
    timers.hold("held")
    await withCheckedContinuation { done in timers.start("other") { left.append("other"); done.resume() } }
    try await Task.sleep(for: Self.past)
    #expect(left == ["other"])
    await withCheckedContinuation { done in
      timers.start("held") { left.append("held"); done.resume() }
      timers.hold(nil)
    }
    #expect(left == ["other", "held"])
  }

  @Test("A toast dismissed by the finger is not said to leave a second time")
  func dismissed() async throws {
    let timers = ToastTimers(time: Self.time)
    var left = 0
    timers.start("a") { left += 1 }
    timers.hold("a")
    timers.stop("a")
    timers.hold(nil)
    try await Task.sleep(for: Self.past)
    #expect(left == 0)
  }
}
