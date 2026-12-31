import Testing
@testable import TickrKit

@Suite("A turn lasts from its first frame until the chart has stood long enough")
struct ChartTurnTests {
  /// A chart on screen in its card.
  private var standing: ChartTurn {
    var turn = ChartTurn()
    turn.stand(framed: true)
    return turn
  }

  @Test("The first appearance is no turn", arguments: [true, false])
  func firstAppearance(framed: Bool) {
    var turn = ChartTurn()
    #expect(!turn.isUnderWay(framed: framed))
    turn.stand(framed: framed)
    #expect(!turn.isUnderWay(framed: framed))
  }

  @Test("The first frame in the other layout is within the turn, and so is the rest until its end")
  func oneTurn() {
    var turn = standing
    #expect(turn.isUnderWay(framed: false))
    turn.stand(framed: false)
    #expect(turn.isUnderWay(framed: false))
    turn.end(framed: false)
    #expect(!turn.isUnderWay(framed: false))
  }

  @Test("Turning back before the end is within the turn from its first frame")
  func turnedBackEarly() {
    var turn = standing
    turn.stand(framed: false)
    #expect(turn.isUnderWay(framed: true))
    turn.stand(framed: true)
    #expect(turn.isUnderWay(framed: true))
    turn.end(framed: true)
    #expect(!turn.isUnderWay(framed: true))
  }

  @Test("After its end the next turn is one again")
  func nextTurn() {
    var turn = standing
    turn.stand(framed: false)
    turn.end(framed: false)
    #expect(turn.isUnderWay(framed: true))
  }
}
