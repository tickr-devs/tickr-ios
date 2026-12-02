import Foundation
import Testing
@testable import TickrKit

/// The rows' keys behind `RowMotion`: a row coming or going changes them, a read of the same rows
/// does not, and a missing status lists no rows.
struct ListedRowsTests {
  func decode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
    try Wire.decoder().decode(T.self, from: try fixture(name))
  }

  @Test func watchedSymbolsKeyTheRows() throws {
    let full = try decode(WatchingV1.self, "watching-v1.json")
    let empty = try decode(WatchingV1.self, "watching-v1.empty.json")
    #expect(full.rowKeys == [full.rows.map(\.symbol)])
    #expect(!full.rows.isEmpty)
    #expect(full.rowKeys != empty.rowKeys)
    #expect(full.rowKeys == (try decode(WatchingV1.self, "watching-v1.json")).rowKeys)
  }

  @Test func statusKeysEachList() throws {
    let response = try decode(StatusResponseV1.self, "status-response-v1.working-entry.json")
    let status = try #require(response.status)
    #expect(response.rowKeys == status.rowKeys)
    #expect(status.rowKeys.count == 4)
    #expect(status.rowKeys[1] == status.workingEntries.map(\.symbol))
    #expect(try decode(StatusResponseV1.self, "status-response-v1.unavailable.json").rowKeys.isEmpty)
  }

  @Test func identifiableListsKeyByID() throws {
    let events = try decode(DayEventsV1.self, "day-events-v1.json")
    let lines = Board.journal(events, price: { $0.description })
    #expect(lines.rowKeys == [lines.map(\.id)])
    #expect(events.rowKeys == [events.events.map { String($0.seq) }])
  }
}
