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
    var ignored = 0
  }

  private func count(_ log: Log, enabled: Bool = true, accepts: Bool = true) -> HoldCount {
    HoldCount(seconds: Tokens.Hold.stopSeconds, enabled: enabled,
      progress: Binding { log.progress } set: { log.progress = $0 },
      holding: Binding { log.holding } set: { log.holding = $0 },
      accepts: { accepts }, ignored: { log.ignored += 1 }, action: { log.acted += 1 })
  }

  @Test("A hold that is not accepted shows no progress; held to its end it is told as ignored and never acts")
  func refused() {
    let log = Log()
    count(log, accepts: false).start()
    #expect(!log.holding && log.progress == 0)
    count(log, accepts: false).finish()
    #expect(log.ignored == 1 && log.acted == 0)
  }

  @Test("An accepted hold acts once at its end")
  func accepted() {
    let log = Log()
    count(log).start()
    #expect(log.holding && log.progress == 1)
    count(log).finish()
    #expect(log.acted == 1 && log.ignored == 0 && !log.holding && log.progress == 0)
  }

  @Test("A hold let go early neither acts nor counts as ignored")
  func letGo() {
    let log = Log()
    count(log).start()
    count(log).release()
    #expect(!log.holding && log.progress == 0 && log.acted == 0 && log.ignored == 0)
  }

  @Test("A card that is off runs nothing, not even a hold begun while it was on")
  func off() {
    let log = Log()
    count(log).start()
    count(log, enabled: false).finish()
    count(log, enabled: false).start()
    #expect(log.acted == 0 && log.ignored == 0)
  }
}
