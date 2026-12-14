import Foundation
import Testing
@testable import TickrDesign
import TickrKit

@Suite struct LabChoicesTests {
  private func version(_ json: String) throws -> LabVersionV1 {
    try JSONDecoder().decode(LabVersionV1.self, from: Data(json.utf8))
  }

  @Test("A row names the strategy as Home does: its title over the generation and version")
  func readableRow() throws {
    let active = try version("""
      {"folder": "price-action-v3", "strategy": "price-action-v3", "version": "2", "role": "active", "cause": null}
      """)
    let unknown = try version("""
      {"folder": "lab-x", "strategy": null, "version": null, "role": "candidate", "cause": null}
      """)
    let rows = LabChoices.groups([active, unknown]).flatMap(\.options)
    #expect(rows[0].name == "Price action")
    #expect(rows[0].detail == "v3.2")
    #expect(rows[1].name == "lab-x")
    #expect(rows[1].detail == nil)
  }
}
