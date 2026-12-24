import CoreGraphics
import SwiftUI
import Testing
@testable import TickrDesign
import TickrKit

/// What the tour's light shows from one tip to the next (`TourLayer.light`).
@MainActor
@Suite struct TourLitTests {
  private let spot = CGRect(x: 20, y: 400, width: 360, height: 120)
  private let held = CGRect(x: 20, y: 100, width: 360, height: 200)

  private func light(settling: Bool, drawn: TourStep?, screen: TourLight.Screen = .same) -> TourLight {
    TourLayer.light(spot: spot, held: held, settling: settling, drawn: drawn, screen: screen)
  }

  @Test("Once settled the light is open on the target")
  func settledLightsTheTarget() {
    #expect(light(settling: false, drawn: .chart) == TourLight(area: spot, covered: false))
    #expect(light(settling: false, drawn: nil) == TourLight(area: spot, covered: false))
  }

  @Test("On the same screen the light stays on the last target until the new one settles")
  func sameScreenHolds() {
    #expect(light(settling: true, drawn: .chart) == TourLight(area: held, covered: false))
    // The same tip shown again (Show the Tour on its first tip) keeps its lit area too.
    #expect(light(settling: true, drawn: .paper) == TourLight(area: held, covered: false))
  }

  @Test("For a new screen the light shuts where it stood, then waits shut at the new target")
  func newScreenShutsInPlace() {
    #expect(light(settling: true, drawn: .days, screen: .leaving) == TourLight(area: held, covered: true))
    #expect(light(settling: true, drawn: .days, screen: .left) == TourLight(area: spot, covered: true))
  }

  @Test("A layer that has drawn no tip yet keeps the light shut at its target until it settles")
  func newLayerWaitsShut() {
    #expect(light(settling: true, drawn: nil) == TourLight(area: spot, covered: true))
  }

  @Test("The screens' host dims under Settings' own; Settings' own stays until Settings has closed")
  func hostsCoverEachOther() {
    #expect(TourPlace.screens.covers(.settings))
    #expect(TourPlace.screens.covers(.home))
    #expect(!TourPlace.screens.draws(.settings))
    #expect(TourPlace.settings.covers(.settings))
    #expect(!TourPlace.settings.covers(.home))
    #expect(!TourPlace.settings.draws(.problems))
    #expect(TourPlace.everywhere.covers(.settings) && TourPlace.everywhere.draws(.settings))
  }

  @Test("A settling target holds still once it moves by less than a point")
  func wholePoints() {
    #expect(TourLayer.whole(CGRect(x: 20.4, y: 300.2, width: 360, height: 119.8))
      == TourLayer.whole(CGRect(x: 20.1, y: 299.9, width: 360, height: 120.1)))
  }

  @Test("With nothing lit the light closes to a point at the target, or the layer's middle")
  func lightClosesToAPoint() {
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

  @Test("A tab's room is as wide as its frame where that already ends at the side safe area")
  func sideSafeAreaCountsOnce() {
    // The folded Duo: the frame ends at the clock's column, which its insets still name.
    let folded = TourBarRoom.Measured(frame: CGRect(x: 0, y: 0, width: 366, height: 570),
      insets: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 79))
    #expect(TourBarRoom.room(folded, whole: false, bottom: 570).width == 366)
    // A Mac screen under the sidebar has no bar of its own and leaves the sidebar's room.
    let beside = TourBarRoom.Measured(frame: CGRect(x: 0, y: 0, width: 1200, height: 800),
      insets: EdgeInsets(top: 52, leading: 220, bottom: 0, trailing: 0))
    #expect(TourBarRoom.room(beside, whole: false, bottom: nil).minX == 220)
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
