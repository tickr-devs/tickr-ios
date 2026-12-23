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
    #expect(!edges(above: false, below: false).showsStrip(pages: true, strip: true, fits: false))
  }

  @Test("At the top with more below, the chevron stands in its strip")
  func stripAtTheTop() {
    #expect(edges(above: false, below: true).showsStrip(pages: true, strip: true, fits: false))
  }

  @Test("At the end the strip stays, so the end does not move and bring it back")
  func stripStaysAtTheEnd() {
    #expect(edges(above: true, below: false).showsStrip(pages: true, strip: true, fits: false))
  }

  @Test("Fades without a chevron (a form or list) have no strip")
  func noStripWithoutTheChevron() {
    #expect(!edges(above: true, below: true).showsStrip(pages: false, strip: true, fits: false))
  }

  @Test("A screen that keeps the chevron on its edge has no strip")
  func noStripWhenAskedNot() {
    #expect(!edges(above: true, below: true).showsStrip(pages: true, strip: false, fits: false))
  }

  @Test("A sheet with its content's whole height has no strip, whatever its opening measured")
  func noStripInASheetThatFits() {
    #expect(!edges(above: false, below: true).showsStrip(pages: true, strip: true, fits: true))
  }
}
