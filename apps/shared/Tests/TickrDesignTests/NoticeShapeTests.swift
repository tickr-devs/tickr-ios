import Foundation
import Testing
@testable import TickrDesign

@Suite("The glass of a floating notice holds a text of any height")
struct NoticeShapeTests {
  /// How far the round corner reaches in at the top of the first line, against the text's own inset.
  @Test func theCornersStayOutsideTheText() {
    let radius = Tokens.Radius.notice
    let above = radius - Tokens.Space.m
    let cornerReach = radius - (radius * radius - above * above).squareRoot()
    #expect(cornerReach < Tokens.Space.l)
  }
}
