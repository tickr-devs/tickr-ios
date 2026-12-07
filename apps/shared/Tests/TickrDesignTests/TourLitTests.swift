import CoreGraphics
import SwiftUI
import Testing
@testable import TickrDesign
import TickrKit

/// What the tour's ring lights from one tip to the next (`TourLayer.lit`).
@MainActor
@Suite struct TourLitTests {
  private let spot = CGRect(x: 20, y: 400, width: 360, height: 120)
  private let held = CGRect(x: 20, y: 100, width: 360, height: 200)

  @Test("Once settled the ring is on the target")
  func settledLightsTheTarget() {
    #expect(TourLayer.lit(spot: spot, held: held, settling: false, drawn: .chart) == spot)
  }

  @Test("A layer that drew the last tip keeps its lit area while the new one settles, Back too")
  func drawnLayerHolds() {
    #expect(TourLayer.lit(spot: spot, held: held, settling: true, drawn: .chart) == held)
    #expect(TourLayer.lit(spot: spot, held: held, settling: true, drawn: .today) == held)
    #expect(TourLayer.lit(spot: spot, held: held, settling: true, drawn: .alerts) == held)
    // The same tip shown again (Show the Tour on its first tip) keeps its lit area too.
    #expect(TourLayer.lit(spot: spot, held: held, settling: true, drawn: .paper) == held)
  }

  @Test("A layer that has drawn no tip yet lights nothing until its target settles")
  func newLayerWaits() {
    #expect(TourLayer.lit(spot: spot, held: held, settling: true, drawn: nil) == nil)
  }

  @Test("While a new screen comes nothing is lit: the last target's place shows something else")
  func newScreenLightsNothing() {
    #expect(TourLayer.lit(spot: spot, held: held, settling: true, drawn: .days, elsewhere: true) == nil)
    #expect(TourLayer.lit(spot: spot, held: held, settling: false, drawn: .close, elsewhere: true) == spot)
  }

  @Test("While a scroll moves the target, the light waits where it will rest, never on what scrolls")
  func scrollLightsTheLanding() {
    let landing = CGRect(x: 20, y: 300, width: 360, height: 120)
    #expect(TourLayer.lit(spot: spot, landing: landing, held: held, settling: true, drawn: .today) == landing)
    #expect(TourLayer.lit(spot: spot, landing: landing, held: held, settling: false, drawn: .funnel) == landing)
    #expect(TourLayer.lit(spot: spot, landing: landing, held: held, settling: true, drawn: .today, elsewhere: true) == nil)
  }

  @Test("A scroll with no known landing closes the light; once it lands the light is on the target")
  func blindScrollLightsNothing() {
    #expect(TourLayer.lit(spot: spot, held: held, settling: true, drawn: .funnel, scrolled: true) == nil)
    #expect(TourLayer.lit(spot: spot, held: held, settling: true, drawn: .funnel, scrolled: true, landed: true) == spot)
    #expect(TourLayer.shut(spot: spot, held: held, settling: true, newScreenShown: true, scrolling: true) == held)
    #expect(TourLayer.shut(spot: spot, held: held, settling: true, newScreenShown: true, scrolling: false) == spot)
  }

  @Test("The light closes where it stood until the new screen shows, then waits on the new target")
  func lightClosesInPlace() {
    #expect(TourLayer.shut(spot: spot, held: held, settling: true, newScreenShown: false) == held)
    #expect(TourLayer.shut(spot: spot, held: held, settling: true, newScreenShown: true) == spot)
    #expect(TourLayer.shut(spot: nil, held: held, settling: true, newScreenShown: true) == held)
    let point = TourLayer.closed(held, in: CGSize(width: 400, height: 900))
    #expect(point == CGRect(x: held.midX, y: held.midY, width: 0, height: 0))
    #expect(TourLayer.closed(nil, in: CGSize(width: 400, height: 900)) == CGRect(x: 200, y: 450, width: 0, height: 0))
  }

  @Test("The ring waits for a tip's best target rather than stop on a fallback")
  func waitsForTheBestTarget() {
    #expect(!TourLayer.bestShown(.close, frames: [.position: spot]))
    #expect(TourLayer.bestShown(.close, frames: [.closePositions: spot, .position: held]))
  }
}

/// Where the tour's bar stands on a screen (`TourBarRoom.room`).
@MainActor
@Suite struct TourBarRoomTests {
  // A tab's screen laid out above its tab bar: the frame ends at the bar's top (876) and its
  // bottom safe area is still the bar's height.
  private let measured = TourBarRoom.Measured(frame: CGRect(x: 0, y: 0, width: 440, height: 876),
    insets: EdgeInsets(top: 62, leading: 0, bottom: 80, trailing: 0))

  @Test("On a tab's screen the room ends at the tab bar's top, not a bar's height above it")
  func endsAtTheTabBar() {
    let room = TourBarRoom.room(measured, whole: false, bottom: 876)
    #expect(room.maxY == 876)
    #expect(room.width == 440)
    // A frame that ends a bar's height above the bar still reaches the bar's top.
    let short = TourBarRoom.Measured(frame: CGRect(x: 0, y: 0, width: 440, height: 796), insets: EdgeInsets())
    #expect(TourBarRoom.room(short, whole: false, bottom: 876).maxY == 876)
  }

  @Test("With no bar reported the room is the frame less its bottom safe area; whole is the frame")
  func fallbacks() {
    #expect(TourBarRoom.room(measured, whole: false, bottom: nil).maxY == 796)
    #expect(TourBarRoom.room(measured, whole: true, bottom: nil) == measured.frame)
  }

  @Test("A pushed screen's whole room ends where the tab bar's top was: the bar keeps its height")
  func pushedKeepsTheTabBarsTop() {
    let room = TourBarRoom.room(measured, whole: true, bottom: 796)
    #expect(room.maxY == 796)
    #expect(room.width == measured.frame.width)
    // A top kept from a taller window never reaches past the frame.
    #expect(TourBarRoom.room(measured, whole: true, bottom: 2000).maxY == measured.frame.maxY)
  }
}
