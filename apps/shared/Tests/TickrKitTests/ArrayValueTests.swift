import Testing
@testable import TickrKit

@Suite("A line's value at a candle's index")
struct ArrayValueTests {
  @Test func readsOnlyIndicesTheArrayHolds() {
    let line: [Double?] = [nil, 2]
    #expect(line.value(at: 1) == .some(2))
    #expect(line.value(at: 0) == .some(nil))
    #expect(line.value(at: 2) == nil)
    #expect(line.value(at: -1) == nil)
    #expect([Double?]().value(at: 0) == nil)
  }
}
