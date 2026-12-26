import Foundation
import Testing
@testable import TickrScreens

@Suite("Chart zoom")
struct ViewportTests {
  @Test("Zooming in from the whole day shows fewer candles, never below the minimum")
  func zoomIn() {
    var viewport = Viewport()
    viewport.zoomIn(total: 100)
    #expect(viewport.visible == 67)
    for _ in 0..<20 { viewport.zoomIn(total: 100) }
    #expect(viewport.visible == Double(Viewport.minimumVisible))
  }

  @Test("Zooming out reaches the whole day and stays there")
  func zoomOut() {
    var viewport = Viewport(visible: 60)
    viewport.zoomOut(total: 100)
    #expect(viewport.visible == 90)
    viewport.zoomOut(total: 100)
    #expect(viewport.visible == nil)
    viewport.zoomOut(total: 100)
    #expect(viewport.visible == nil)
  }

  @Test("A day shorter than the minimum is always shown whole")
  func shortDay() {
    var viewport = Viewport()
    viewport.zoomIn(total: Viewport.minimumVisible - 2)
    #expect(viewport.visible == nil)
  }

  @Test("A pinch is clamped to the minimum and to the whole day")
  func pinch() {
    var viewport = Viewport()
    viewport.show(3, total: 100)
    #expect(viewport.visible == Double(Viewport.minimumVisible))
    viewport.show(150, total: 100)
    #expect(viewport.visible == nil)
    // A pinch keeps a fraction of a candle, so the window follows the fingers without steps.
    viewport.show(20.5, total: 100)
    #expect(viewport.visible == 20.5)
  }

  @Test("Zoom in is offered only while more than the minimum is on screen")
  func canZoomIn() {
    #expect(Viewport().canZoomIn(total: 100))
    #expect(Viewport(visible: Double(Viewport.minimumVisible + 1)).canZoomIn(total: 100))
    #expect(!Viewport(visible: Double(Viewport.minimumVisible)).canZoomIn(total: 100))
    // A range no longer than the minimum is shown whole and cannot be zoomed into.
    #expect(!Viewport().canZoomIn(total: Viewport.minimumVisible))
    var viewport = Viewport()
    for _ in 0..<20 { viewport.zoomIn(total: 100) }
    #expect(!viewport.canZoomIn(total: 100))
  }

  @Test("Fit is offered only while the window is zoomed in or scrolled back")
  func canFit() {
    #expect(!Viewport().canFit(total: 100))
    #expect(Viewport(visible: 30).canFit(total: 100))
    #expect(Viewport(visible: nil, position: .now).canFit(total: 100))
    // A window wider than the range already shows it whole.
    #expect(!Viewport(visible: 150).canFit(total: 100))
    var viewport = Viewport(visible: 30, position: .now)
    viewport.fit()
    #expect(!viewport.canFit(total: 100))
  }

  @Test("A window scrolled back stays put; one that shows the newest candle follows the next")
  func follows() {
    let end = Date(timeIntervalSinceReferenceDate: 0)
    let length: TimeInterval = 600
    let back = Viewport(visible: 10, position: end.addingTimeInterval(-length - 60))
    var viewport = back
    viewport.follow(end: end, length: length)
    #expect(viewport == back)
    viewport.position = end.addingTimeInterval(-length)
    viewport.follow(end: end, length: length)
    #expect(viewport == Viewport(visible: 10))
  }

  @Test("Older candles in front move a scrolled window, not one that follows the newest candle")
  func moves() {
    let start = Date(timeIntervalSinceReferenceDate: 0)
    var viewport = Viewport(visible: 10, position: start)
    viewport.move(by: 300)
    #expect(viewport.position == start.addingTimeInterval(300))
    var following = Viewport(visible: 10)
    following.move(by: 300)
    #expect(following == Viewport(visible: 10))
  }

  @Test("Show whole day forgets the zoom and the scroll")
  func fit() {
    var viewport = Viewport(visible: 30, position: .now)
    viewport.fit()
    #expect(viewport == Viewport())
  }

  @Test("A chart opens on its whole range; zooming in starts from it")
  func opening() {
    let viewport = Viewport.opening
    #expect(viewport.shown(total: Viewport.minimumVisible * 40) == nil)
    let total = Viewport.minimumVisible * 2
    var zooming = Viewport.opening
    zooming.zoomIn(total: total)
    #expect((zooming.visible ?? Double(total)) < Double(total))
  }
}
