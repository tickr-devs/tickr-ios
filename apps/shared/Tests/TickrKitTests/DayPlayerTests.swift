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
    var late = DayPlayer(day, at: day.at(600))
    #expect(late.moment == day.end && late.atEnd && late.share == 1)
    #expect(!late.playing && late.pace == 0)
    late.toggle()
    #expect(late.playing && late.moment == day.at(1))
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

  @Test("It plays to the end of the day and stops there")
  func playing() {
    var player = DayPlayer(day, at: day.at(4))
    player.advance(1)
    #expect(player.moment == day.at(6) && player.playing)
    player.advance(60)
    #expect(player.moment == day.end && player.atEnd && !player.playing)
  }

  @Test("A step moves by minutes, pauses and stays within the day")
  func stepping() {
    var player = DayPlayer(day, at: day.at(4))
    player.step(1)
    #expect(player.moment == day.at(5) && !player.playing)
    player.step(-2)
    #expect(player.moment == day.at(3))
    player.step(-30)
    #expect(player.moment == day.at(1))
    player.step(30)
    #expect(player.moment == day.end)
  }

  @Test("The bar shows its share of the day, pauses and stays within it", arguments: [
    (0.52, 5), (-1, 1), (2, 10),
  ])
  func seeking(share: Double, minute: Int) {
    var player = DayPlayer(day, at: day.at(4))
    player.seek(share)
    #expect(player.moment == day.at(minute) && !player.playing)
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
