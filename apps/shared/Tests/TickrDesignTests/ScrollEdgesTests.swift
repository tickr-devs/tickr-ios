import CoreGraphics
import Testing
@testable import TickrDesign

@Suite struct ScrollEdgesTests {
  private func edges(above: Bool, below: Bool) -> ScrollEdges {
    var edges = ScrollEdges()
    edges.above = above
    edges.below = below
    return edges
  }

  @Test("At the end, content growing under it keeps the scroll at the end")
  func followsGrowthAtTheEnd() {
    #expect(ScrollEdges.keepsEnd(old: edges(above: true, below: false), new: edges(above: true, below: true), idle: true))
  }

  @Test("A person scrolling up from the end is not pulled back")
  func notWhileScrolling() {
    #expect(!ScrollEdges.keepsEnd(old: edges(above: true, below: false), new: edges(above: true, below: true), idle: false))
  }

  @Test("At the top (never scrolled), growth leaves the top in view and shows the chevron")
  func notAtTheTop() {
    #expect(!ScrollEdges.keepsEnd(old: edges(above: false, below: false), new: edges(above: false, below: true), idle: true))
  }

  @Test("Content shorter than the frame (no scroll yet) grows past it: the top stays in view")
  func notWhenItFitted() {
    #expect(!ScrollEdges.keepsEnd(old: edges(above: false, below: false), new: edges(above: false, below: true), idle: true))
  }

  @Test("Away from the end nothing moves")
  func notInTheMiddle() {
    #expect(!ScrollEdges.keepsEnd(old: edges(above: true, below: true), new: edges(above: true, below: true), idle: true))
  }

  @Test("Content that fits shows no strip")
  func noStripWhenItFits() {
    #expect(!edges(above: false, below: false).showsStrip(pages: true, strip: true))
  }

  @Test("At the top with more below, the chevron stands in its strip")
  func stripAtTheTop() {
    #expect(edges(above: false, below: true).showsStrip(pages: true, strip: true))
  }

  @Test("At the end the strip stays, so the end does not move and bring it back")
  func stripStaysAtTheEnd() {
    #expect(edges(above: true, below: false).showsStrip(pages: true, strip: true))
  }

  @Test("Fades without a chevron (a form or list) have no strip")
  func noStripWithoutTheChevron() {
    #expect(!edges(above: true, below: true).showsStrip(pages: false, strip: true))
  }

  @Test("A screen that keeps the chevron on its edge has no strip")
  func noStripWhenAskedNot() {
    #expect(!edges(above: true, below: true).showsStrip(pages: true, strip: false))
  }

  @Test("In a sheet as tall as its content no strip stands, whatever the edges say while it moves")
  func noStripInFittedSheet() {
    #expect(!edges(above: false, below: true).showsStrip(pages: true, strip: true, fits: true))
    #expect(!edges(above: true, below: false).showsStrip(pages: true, strip: true, fits: true))
  }

  @Test("Whether the content fits does not answer to the strip: only its whole height and the room count")
  @MainActor func fitsWhateverTheStrip() {
    let page = ScrollPage()
    page.room = 500
    // The same content with the strip (a shorter visible height) and without it.
    for visible: CGFloat in [456, 500] {
      page.follow(offset: 0, insetTop: 0, content: 500, container: visible)
      #expect(page.fits(inSheet: true))
    }
    page.follow(offset: 0, insetTop: 0, content: 560, container: 500)
    #expect(!page.fits(inSheet: true))
  }

  @Test("A content that runs under the end by less than the bar over its top does not fit")
  @MainActor func countsTheTopInset() {
    let page = ScrollPage()
    page.room = 500
    page.follow(offset: -70, insetTop: 70, content: 430, container: 430)
    #expect(page.fits(inSheet: true))
    page.follow(offset: -70, insetTop: 70, content: 470, container: 430)
    #expect(!page.fits(inSheet: true))
  }

  @Test("A strip never keeps itself: content that fits without it gets its height back")
  @MainActor func stripLetsGo() {
    let page = ScrollPage()
    let strip: CGFloat = 44
    // A bar of 20 pt under the scroll view, 700 pt left for the content.
    page.outer = 20
    for (content, fits) in [(CGFloat(698), true), (720, false), (900, false)] {
      // The same answer with the strip standing (it takes its height into the inset) and without it.
      page.follow(offset: 0, insetTop: 0, content: content, container: 700, insetBottom: 20)
      #expect(page.fits(inSheet: false, stripHeight: strip) == fits, "\(content) without the strip")
      page.follow(offset: 0, insetTop: 0, content: content, container: 700 - strip, insetBottom: 20 + strip)
      #expect(page.fits(inSheet: false, stripHeight: strip) == fits, "\(content) with the strip")
    }
  }

  @Test("A fitted list is built whole up to its limit")
  func fittedRowsLimit() {
    #expect(FittedRowsLimit.buildsWhole(FittedRowsLimit.whole))
    #expect(!FittedRowsLimit.buildsWhole(FittedRowsLimit.whole + 1))
  }
}
