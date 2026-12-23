import Foundation
import Testing
@testable import TickrKit

@Suite("The risk band's price scale")
struct RiskBandScaleTests {
  static let height: CGFloat = 112
  /// Rounding of a position, in points.
  static let rounding: CGFloat = 0.001

  private func y(_ price: Decimal, _ scale: RiskBandScale) -> CGFloat { scale.y(of: price, height: Self.height) }

  @Test("By itself the entry sits 1.15 R under the top and the stop 0.55 R over the bottom")
  func design() {
    let scale = RiskBandScale(entry: 10, stop: 9, high: nil, low: nil)
    #expect(scale.entryIsUpper)
    #expect(abs(y(10, scale) - Self.height * 1.15 / 2.7) < Self.rounding)
    #expect(abs(y(9, scale) - Self.height * 2.15 / 2.7) < Self.rounding)
  }

  @Test("A price many R above leaves the lower label its room at the bottom")
  func farAbove() {
    let scale = RiskBandScale(entry: 10, stop: 9, high: 60, low: 10)
    #expect(Self.height - y(9, scale) >= RiskBandScale.labelRoom - Self.rounding)
    #expect(y(60, scale) >= 0)
    #expect(y(10, scale) < y(9, scale))
  }

  @Test("A price many R below leaves the upper label its room at the top")
  func farBelow() {
    let scale = RiskBandScale(entry: 10, stop: 9, high: 10, low: -40)
    #expect(y(10, scale) >= RiskBandScale.labelRoom - Self.rounding)
    #expect(y(-40, scale) <= Self.height)
  }

  @Test("A stop above the entry is the upper level, inside the drawing with room for both labels")
  func stopAbove() {
    let scale = RiskBandScale(entry: 10, stop: 12, high: 11, low: 10)
    #expect(!scale.entryIsUpper)
    #expect(y(12, scale) >= RiskBandScale.labelRoom - Self.rounding)
    #expect(Self.height - y(10, scale) >= RiskBandScale.labelRoom - Self.rounding)
  }

  @Test("Whatever the price did, both labels have their room and every price stays in the drawing", arguments: [
    (Decimal(9), Decimal(10), Decimal(10)), (9, 60, 10), (9, 10, -40), (9, 60, -40), (12, 11, 10), (12, 60, 10),
    (12, 11, -40), (10, 30, 10), (10, 10, -20), (10, 30, -20),
  ])
  func rooms(stop: Decimal, high: Decimal, low: Decimal) {
    let scale = RiskBandScale(entry: 10, stop: stop, high: high, low: low)
    #expect(y(max(stop, 10), scale) >= RiskBandScale.labelRoom - Self.rounding)
    #expect(Self.height - y(min(stop, 10), scale) >= RiskBandScale.labelRoom - Self.rounding)
    #expect(y(high, scale) >= -Self.rounding)
    #expect(y(low, scale) <= Self.height + Self.rounding)
  }

  @Test("A stop at the entry shares its line: the entry's label above it, the stop's under it")
  func stopAtEntry() {
    let scale = RiskBandScale(entry: 10, stop: 10, high: 30, low: 10)
    #expect(scale.entryIsUpper)
    #expect(y(10, scale) >= RiskBandScale.labelRoom - Self.rounding)
    #expect(Self.height - y(10, scale) >= RiskBandScale.labelRoom - Self.rounding)
  }

  @Test("Without a stop only the entry's label needs room, above its line")
  func noStop() {
    let scale = RiskBandScale(entry: 10, stop: nil, high: 10, low: 2)
    #expect(scale.entryIsUpper)
    #expect(y(10, scale) >= RiskBandScale.labelRoom - Self.rounding)
    #expect(y(10, RiskBandScale(entry: 10, stop: nil, high: nil, low: nil)) == Self.height / 2)
  }
}
