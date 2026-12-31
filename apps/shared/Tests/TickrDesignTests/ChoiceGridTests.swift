import SwiftUI
import Testing
@testable import TickrDesign

/// Choice cells side by side are as tall as the tallest of their row.
@Suite struct ChoiceGridTests {
  @Test("A row takes the height of its tallest cell, the last one also when it is not full")
  func rowsAreAsTallAsTheirTallest() {
    #expect(EqualRows.rowHeights([44, 44, 44, 60, 58, 44], across: 4) == [60, 58])
    #expect(EqualRows.rowHeights([44, 60], across: 1) == [44, 60])
    #expect(EqualRows.cell(400, across: 4, spacing: 8) == 94)
  }
}
