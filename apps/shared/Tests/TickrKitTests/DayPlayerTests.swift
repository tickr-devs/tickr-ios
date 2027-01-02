import Foundation
import Testing
@testable import TickrKit

/// Ten minutes that are not the bot's own day: bought in the third minute, sold in the seventh.
private struct TestDay: ReplayedDay {
  let start = Date(timeIntervalSince1970: 1_704_378_600)
  var end: Date { at(10) }
  var fills: [ChartReplay.Fill] {
    [.init(at: at(2).addingTimeInterval(20), bought: true, quantity: 5, price: 10),
      .init(at: at(6).addingTimeInterval(40), bought: false, quantity: 5, price: 11)]
  }

  /// `minutes` after the first candle began.
  func at(_ minutes: Int) -> Date { start.addingTimeInterval(Double(minutes) * Self.minute) }
}

@Suite("Player of any finished day")
struct DayPlayerTests {
  private let day = TestDay()

  @Test("It opens where asked, kept within the day with one candle shown")
  func opening() {
    #expect(DayPlayer(day, at: day.at(4)).moment == day.at(4))
    #expect(DayPlayer(day, at: day.at(-30)).moment == day.at(1))
    let late = DayPlayer(day, at: day.at(600))
    #expect(late.moment == day.end && late.atEnd && late.share == 1)
  }

  @Test("It opens playing, or paused when asked")
  func openingPaused() {
    #expect(DayPlayer(day, at: day.at(4)).pace == DayPlayer<TestDay>.openingSpeed)
    var player = DayPlayer(day, at: day.at(4), playing: false)
    #expect(!player.playing && player.pace == 0)
    player.advance(5)
    #expect(player.moment == day.at(4))
    player.toggle()
    player.advance(1)
    #expect(player.moment == day.at(6))
  }

  @Test("A pause keeps the moment and drops the part of a minute played since")
  func pausing() {
    var player = DayPlayer(day, at: day.at(4))
    player.advance(0.4)
    player.pause()
    #expect(!player.playing && player.pace == 0 && player.moment == day.at(4))
    player.toggle()
    player.advance(0.4)
    #expect(player.moment == day.at(4))
    player.advance(0.1)
    #expect(player.moment == day.at(5))
  }

  @Test("The next fill is the day's own, and after the last one comes the end")
  func nextFill() {
    var player = DayPlayer(day, at: day.at(1))
    player.skipToNextFill()
    #expect(player.moment == day.at(3) && player.playing)
    player.skipToNextFill()
    #expect(player.moment == day.at(7) && player.playing)
    player.skipToNextFill()
    #expect(player.moment == day.end && !player.playing)
  }
}
