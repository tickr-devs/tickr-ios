import CoreGraphics
import Testing
@testable import TickrDesign

@Suite struct MarqueeStepTests {
  /// A first show already held (a finger down as the picture arrives) stands still: no loop yet.
  @Test func firstShowHeldHolds() {
    #expect(MarqueeStep(paused: true, held: false, changed: true, running: false) == .hold)
  }

  /// Held again while held: still holding, the clock is not read again.
  @Test func heldStaysHeld() {
    #expect(MarqueeStep(paused: true, held: true, changed: false, running: true) == .hold)
  }

  /// Let go: on from where it stood, also when the row's width changed while held.
  @Test func letGoResumes() {
    #expect(MarqueeStep(paused: false, held: true, changed: false, running: true) == .resume)
    #expect(MarqueeStep(paused: false, held: true, changed: true, running: true) == .resume)
  }

  /// A new width or speed, or no loop on the layer, starts the loop again; else nothing.
  @Test func restartOnlyWhenNeeded() {
    #expect(MarqueeStep(paused: false, held: false, changed: true, running: true) == .restart)
    #expect(MarqueeStep(paused: false, held: false, changed: false, running: false) == .restart)
    #expect(MarqueeStep(paused: false, held: false, changed: false, running: true) == .keep)
  }

  /// The loop starts where the row is drawn: 44 points along at 22 pt/s is 2 s into the loop,
  /// never past the end of a narrower row.
  @Test func timeOffsetStartsAtTheShift() {
    #expect(MarqueeStep.timeOffset(shift: -44, width: 200, speed: 22) == 2)
    #expect(MarqueeStep.timeOffset(shift: 0, width: 200, speed: 22) == 0)
    #expect(MarqueeStep.timeOffset(shift: -300, width: 110, speed: 22) == 5)
    #expect(MarqueeStep.timeOffset(shift: -10, width: 100, speed: 0) == 0)
  }
}
