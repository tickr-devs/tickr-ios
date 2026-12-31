import SwiftUI
import Testing
@testable import TickrDesign

/// What one press and hold runs, with the guard's word on whether it counts.
@MainActor
@Suite struct HoldCountTests {
  /// What the count wrote and ran.
  @MainActor private final class Log {
    var progress: CGFloat = 0
    var holding = false
    var acted = 0
    var refused = false
    /// Each hold that did not count but ran to its end: whether the place had refused it.
    var ignored: [Bool] = []
  }

  private func count(_ log: Log, enabled: Bool = true, accepts: Bool = true) -> HoldCount {
    HoldCount(seconds: Tokens.Hold.stopSeconds, enabled: enabled,
      progress: Binding { log.progress } set: { log.progress = $0 },
      holding: Binding { log.holding } set: { log.holding = $0 },
      refused: Binding { log.refused } set: { log.refused = $0 },
      accepts: { accepts }, ignored: { log.ignored.append($0) }, action: { log.acted += 1 })
  }

  @Test("A hold that is not accepted shows no progress; held to its end it is told as ignored and never acts")
  func refused() {
    let log = Log()
    count(log, accepts: false).start()
    #expect(!log.holding && log.progress == 0)
    count(log, accepts: false).finish()
    #expect(log.ignored == [true] && log.acted == 0)
  }

  @Test("An accepted hold acts once at its end")
  func accepted() {
    let log = Log()
    count(log).start()
    #expect(log.holding && log.progress == 1)
    count(log).finish()
    #expect(log.acted == 1 && log.ignored.isEmpty && !log.holding && log.progress == 0)
  }

  @Test("A hold let go early neither acts nor counts as ignored")
  func letGo() {
    let log = Log()
    count(log).start()
    count(log).release()
    #expect(!log.holding && log.progress == 0 && log.acted == 0 && log.ignored.isEmpty)
  }

  @Test("A card that is off runs nothing, not even a hold begun while it was on")
  func off() {
    let log = Log()
    count(log).start()
    count(log, enabled: false).finish()
    count(log, enabled: false).start()
    #expect(log.acted == 0 && log.ignored.isEmpty)
  }

  @Test("A card switched off in the middle of a hold lets go of it; one that is on keeps it")
  func switchedOff() {
    let log = Log()
    count(log).start()
    count(log).switched()
    #expect(log.holding && log.progress == 1)
    count(log, enabled: false).switched()
    #expect(!log.holding && log.progress == 0)
    // On again under the same finger: the hold is over, and its end sends nothing.
    count(log).finish()
    #expect(log.ignored == [false] && log.acted == 0)
  }

  @Test("A hold let go by the app in the middle, or begun while the card was off, was not refused by its place")
  func ignoredForAnotherReason() {
    let log = Log()
    // A refused hold before them leaves nothing behind.
    count(log, accepts: false).start()
    count(log).start()
    // The commands now go elsewhere: the card lets go while the finger stays down.
    count(log).release()
    count(log).finish()
    #expect(log.ignored == [false] && log.acted == 0)
    count(log, accepts: false).start()
    count(log, enabled: false).start()
    count(log).finish()
    #expect(log.ignored == [false, false] && log.acted == 0)
  }
}
