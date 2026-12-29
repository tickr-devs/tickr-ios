import Testing
@testable import TickrKit

@Suite("The price axis's labels give way to the level tags")
struct AxisLabelsTests {
  /// A 300-point axis showing 11.00 to 13.00, labels 13 points and tags 17 points tall: a label
  /// closer than 15 points (0.10) to a tag would overlap it.
  static let clearance = AxisLabels.clearance(labelHeight: 13, tagHeight: 17, span: 2, height: 300)

  @Test("Half a label and half a tag, in the axis's units")
  func clearanceInUnits() {
    #expect(abs(Self.clearance - 0.1) < 1e-9)
    #expect(AxisLabels.clearance(labelHeight: 13, tagHeight: 17, span: 2, height: 0) == 0)
  }

  @Test("A label a tag would overlap is hidden: 11.80 under L 11.78")
  func overlapHides() {
    #expect(!AxisLabels.shows(11.80, tags: [11.78], clearance: Self.clearance))
    #expect(!AxisLabels.shows(12.40, tags: [13.1, 12.45], clearance: Self.clearance))
  }

  @Test("A label near a tag but clear of it stays")
  func nearButClearShows() {
    #expect(AxisLabels.shows(12.00, tags: [11.78], clearance: Self.clearance))
    #expect(AxisLabels.shows(11.80, tags: [11.69], clearance: Self.clearance))
    #expect(AxisLabels.shows(11.80, tags: [], clearance: Self.clearance))
  }

  @Test("Plates keep apart top to bottom; a plain high or low near a plate is left out")
  func placement() {
    let tags = [
      AxisLabels.Tag(y: 100, plain: false), AxisLabels.Tag(y: 90, plain: false),
      AxisLabels.Tag(y: 104, plain: true), AxisLabels.Tag(y: 200, plain: true),
    ]
    #expect(AxisLabels.placed(tags, spacing: 18, height: 400) == [108, 90, nil, 200])
  }

  @Test("A tall plate keeps the plates below clear of its countdown and hides a plain tag beside it")
  func tallPlate() {
    let tags = [
      AxisLabels.Tag(y: 100, plain: false, tall: true), AxisLabels.Tag(y: 110, plain: false),
      AxisLabels.Tag(y: 118, plain: true), AxisLabels.Tag(y: 300, plain: true),
    ]
    #expect(AxisLabels.placed(tags, spacing: 18, height: 400) == [100, 136, nil, 300])
  }

  @Test("Plates pushed past the axis's bottom move back up, the countdown with its plate")
  func insideTheAxis() {
    let three = [174, 178, 181].map { AxisLabels.Tag(y: $0, plain: false) }
    #expect(AxisLabels.placed(three, spacing: 18, height: 200) == [155, 173, 191])
    let alone = [AxisLabels.Tag(y: 198, plain: false), AxisLabels.Tag(y: 50, plain: false)]
    #expect(AxisLabels.placed(alone, spacing: 18, height: 200) == [191, 50])
    let tall = [AxisLabels.Tag(y: 170, plain: false, tall: true), AxisLabels.Tag(y: 172, plain: false)]
    #expect(AxisLabels.placed(tall, spacing: 18, height: 200) == [155, 191])
  }

  @Test("More plates than the axis can hold keep their order and distance")
  func moreThanTheAxisHolds() {
    let tags = [10, 12, 14].map { AxisLabels.Tag(y: $0, plain: false) }
    #expect(AxisLabels.placed(tags, spacing: 18, height: 50) == [10, 28, 46])
  }

  @Test("A plate at the axis's top stays whole under the legend, and pushes the next one down")
  func plateAtTheTop() {
    let tags = [AxisLabels.Tag(y: 1, plain: false), AxisLabels.Tag(y: 12, plain: false), AxisLabels.Tag(y: 60, plain: true)]
    #expect(AxisLabels.placed(tags, spacing: 18, height: 200) == [9, 27, 60])
    let tall = [AxisLabels.Tag(y: 0, plain: false, tall: true)]
    #expect(AxisLabels.placed(tall, spacing: 18, height: 200) == [9])
  }

  @Test("A tag above or below the axis takes no place and moves no other, with its countdown or without")
  func offTheAxis() {
    let tags = [
      AxisLabels.Tag(y: -200, plain: false, tall: true), AxisLabels.Tag(y: 10, plain: false),
      AxisLabels.Tag(y: 60, plain: true), AxisLabels.Tag(y: 190, plain: false),
      AxisLabels.Tag(y: 260, plain: false), AxisLabels.Tag(y: 300, plain: true),
    ]
    #expect(AxisLabels.placed(tags, spacing: 18, height: 200) == [nil, 10, 60, 190, nil, nil])
  }

  @Test("A countdown fits under a plate only where its whole plate stays above the axis's bottom")
  func countdownFits() {
    #expect(AxisLabels.countdownFits(under: 100, spacing: 18, height: 200))
    #expect(AxisLabels.countdownFits(under: 173, spacing: 18, height: 200))
    #expect(!AxisLabels.countdownFits(under: 174, spacing: 18, height: 200))
    #expect(!AxisLabels.countdownFits(under: 195, spacing: 18, height: 200))
  }
}
