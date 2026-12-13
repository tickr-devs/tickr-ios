import SwiftUI
import Testing
@testable import TickrDesign
import TickrKit

/// The funnel drawings: every stage has a glyph of its own, and a status update cascades along the
/// line only where stages changed.
@MainActor
@Suite struct FunnelTests {
  @Test("Each of the nine stages draws its own glyph")
  func glyphsAreDistinct() {
    let glyphs = PipelineStage.allCases.map { $0.glyph.pathData }
    #expect(Set(glyphs).count == PipelineStage.allCases.count)
  }

  @Test("Only a real change between two reads answers; a run of changed stages cascades")
  func cascadeSteps() {
    // Nothing changed, or a stage only now reported or no longer reported: no cascade.
    #expect(FunnelCascade(old: ["1", "2"], new: ["1", "2"]).isEmpty)
    #expect(FunnelCascade(old: [nil, "2"], new: ["1", "2"]).isEmpty)
    #expect(FunnelCascade(old: ["1", "2"], new: ["1", nil]).isEmpty)
    // Stages 0 and 1 changed: 1 starts as 0's dot arrives. Stage 3 starts its own run at once.
    let cascade = FunnelCascade(old: ["1", "2", "3", "4"], new: ["5", "6", "3", "7"])
    #expect(cascade.steps == [0: 0, 1: 1, 3: 0])
  }

  @Test("A cascade plays once per event and never on the first value")
  func cascadePlaysOncePerEvent() {
    let view = FunnelCascadeView(frame: CGRect(x: 0, y: 0, width: 300, height: 30))
    let environment = EnvironmentValues()
    let colors = PipelineStage.allCases.map(\.fill)
    let cascade = FunnelCascade(old: ["1", "2"], new: ["5", "2"])
    let player = { (event: Int) in
      FunnelCascadePlayer(colors: colors, ringSide: 26, line: .rings, cascade: cascade, event: event, reduceMotion: false)
    }
    view.show(player(0), environment: environment)
    #expect(view.playedLayers == 0)
    view.show(player(0), environment: environment)
    #expect(view.playedLayers == 0)
    // One wave and one hop to the next ring.
    view.show(player(1), environment: environment)
    #expect(view.playedLayers == 2)
  }

  @Test("Rings on a line run edge to edge; stage columns put each ring in its share's middle")
  func ringCentres() {
    let bounds = CGRect(x: 0, y: 0, width: 300, height: 20)
    #expect(FunnelCascadeView.centre(0, of: 3, line: .rings, ring: 20, in: bounds) == CGPoint(x: 10, y: 10))
    #expect(FunnelCascadeView.centre(2, of: 3, line: .rings, ring: 20, in: bounds) == CGPoint(x: 290, y: 10))
    #expect(FunnelCascadeView.centre(0, of: 3, line: .cells, ring: 20, in: bounds) == CGPoint(x: 50, y: 10))
    #expect(FunnelCascadeView.centre(2, of: 3, line: .cells, ring: 20, in: bounds) == CGPoint(x: 250, y: 10))
  }

  @Test("The dots fall down the middle of the bars' tracks, wherever the columns put them")
  func dotsFollowTheTracks() {
    // Rows whose name column is wider than their value column: the tracks sit right of centre.
    let tracks = [CGRect(x: 120, y: 0, width: 160, height: 24), CGRect(x: 120, y: 32, width: 160, height: 24)]
    let span = FunnelTracks.span(tracks)
    #expect(span?.midX == 200)
    #expect(span?.width == 160)
    // The stacked rows of a narrow sheet: the span covers every track.
    #expect(FunnelTracks.span([CGRect(x: 0, y: 0, width: 100, height: 24), CGRect(x: 10, y: 40, width: 120, height: 24)])
      == CGRect(x: 0, y: 0, width: 130, height: 0))
    #expect(FunnelTracks.span([]) == nil)
  }
}
