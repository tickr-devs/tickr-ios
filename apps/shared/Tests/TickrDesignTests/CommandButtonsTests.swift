import CoreGraphics
import Testing
@testable import TickrDesign

@Suite struct CommandButtonsTests {
  /// Equal columns only while every title fits on one line in its column; one per row otherwise.
  @Test(arguments: [
    (columns: 2, widest: 140.0, count: 2, width: 300.0, fit: 2),
    (columns: 2, widest: 150.0, count: 2, width: 300.0, fit: 1),
    (columns: 3, widest: 100.0, count: 3, width: 300.0, fit: 2),
    (columns: 3, widest: 90.0, count: 3, width: 300.0, fit: 3),
    (columns: 2, widest: 90.0, count: 1, width: 300.0, fit: 1),
    (columns: 2, widest: 900.0, count: 4, width: 300.0, fit: 1),
  ])
  func columnsFitTheirTitles(columns: Int, widest: Double, count: Int, width: Double, fit: Int) {
    #expect(CommandColumns.fitting(columns, widest: widest, count: count, in: width, spacing: 8) == fit)
  }
}
