import Foundation
import SwiftUI
import Testing
@testable import Tickr
import TickrDesign
import TickrKit

/// The Home entries glyph follows the bot's entry block and its precedence (#317), and the
/// connection dot follows the answer's freshness.
@MainActor
@Suite struct HomeLogicTests {
  @Test("Fast movers stand under the shorter column, on the right where both are as tall; the others where written")
  func fastMoversFillTheShorterColumn() {
    func column(_ wanted: BoardColumn, leading: CGFloat, trailing: CGFloat) -> BoardColumn {
      BoardColumns.column(wanted, tops: [.leading: leading, .trailing: trailing])
    }
    #expect(column(.shorter, leading: 300, trailing: 200) == .trailing)
    #expect(column(.shorter, leading: 300, trailing: 300) == .trailing)
    #expect(column(.shorter, leading: 200, trailing: 300) == .leading)
    #expect(column(.leading, leading: 300, trailing: 200) == .leading)
    #expect(column(.trailing, leading: 200, trailing: 300) == .trailing)
  }

  /// The example status with its entry block, operator pause and gate replaced.
  private func status(
    block cause: String?, attention: Bool = true, entryStop: Bool = false, gateOpen: Bool = true, fence: String? = nil
  ) throws -> StatusV1 {
    var object = try fixtureObject("status-v1.example.json")
    object["entry_block"] = cause.map {
      ["cause": $0, "text": "held", "attention": attention, "params": [String: String]()] as [String: Any]
    } ?? NSNull()
    object["entry_stop"] = entryStop
    if let fence {
      let sample = try #require((object["fences"] as? [[String: Any]])?.first)
      object["fences"] = [sample.merging(["kind": fence]) { _, new in new }]
    }
    var gate = try #require(object["trading_gate"] as? [String: Any])
    gate["open"] = gateOpen
    object["trading_gate"] = gate
    return try decode(StatusV1.self, object)
  }

  @Test("A tab without a status waits for the first read, says why, or leaves it to the connection")
  func tabWithoutAStatus() {
    #expect(NoStatusContent.of(answered: false, failed: false) == .skeleton)
    #expect(NoStatusContent.of(answered: true, failed: false) == .cause)
    #expect(NoStatusContent.of(answered: false, failed: true) == .outline)
    #expect(NoStatusContent.of(answered: true, failed: true) == .outline)
  }

  @Test("After a failed read Home's row gives its stop with the last check's time, never as verified")
  func stopAfterAFailedRead() throws {
    let status = try fixture(StatusV1.self, "status-v1.example.json")
    let position = try #require(status.positions.first { $0.stop.state == .verified })
    let price = Money.price(try #require(position.stop.price?.value))
    #expect(String(localized: HomeView.stopLine(position, in: status, current: true))
      == String(localized: L10n.Home.stopVerified(price)))
    let said = status.stopSaid(position, current: false)
    #expect(said.state.tone == .warning)
    #expect(String(localized: HomeView.stopLine(position, in: status, current: false))
      == String(localized: L10n.Positions.stopState(price, said.title)))
  }

  @Test func noBlockMeansAllowed() throws {
    let glyph = EntriesGlyph.make(try status(block: nil))
    #expect(glyph.symbol == EntriesGlyph.entriesAllowedSymbol)
    #expect(glyph.tone == .profit)
  }

  @Test func ownersPauseIsPaused() throws {
    let glyph = EntriesGlyph.make(try status(block: BlockCode.entryStop.rawValue, entryStop: true))
    #expect(glyph.symbol == Symbols.pause)
    #expect(glyph.tone == .warning)
  }

  /// The bot's block outranks the owner's pause: a stopped bot with the pause on reads blocked.
  @Test func botsBlockOutranksThePause() throws {
    let glyph = EntriesGlyph.make(try status(block: "bot_not_running", entryStop: true))
    #expect(glyph.symbol == EntriesGlyph.entriesBlockedSymbol)
    #expect(glyph.tone == .warning)
  }

  @Test func ordinaryStateIsACalmNotNow() throws {
    let glyph = EntriesGlyph.make(try status(block: "own_trade_open", attention: false))
    #expect(glyph.symbol == EntriesGlyph.entriesNotNowSymbol)
    #expect(glyph.tone == .neutral)
  }

  @Test func blockNeedingAttentionIsBlocked() throws {
    let glyph = EntriesGlyph.make(try status(block: "daily_loss_limit", attention: true))
    #expect(glyph.symbol == EntriesGlyph.entriesBlockedSymbol)
    #expect(glyph.tone == .warning)
  }

  @Test("The risk stage is red only for a block that is an alarm, amber while a close or a pause holds up buying")
  func riskStageTone() throws {
    #expect(try status(block: nil).riskTone == nil)
    #expect(try status(block: "own_trade_open", attention: false).riskTone == .neutral)
    #expect(try status(block: "closing", fence: "closing:t1").riskTone == .warning)
    #expect(try status(block: "entry_stop", entryStop: true, fence: "entry-stop").riskTone == .warning)
    #expect(try status(block: "daily_ceiling", fence: "closing:t1").riskTone == .loss)
    #expect(try status(block: "closing", gateOpen: false, fence: "closing:t1").riskTone == .loss)
  }

  @Test("Of a status that is not current only a stopped bot's Risk is lit, in red")
  func riskOfAnOldStatus() throws {
    let lit = { (name: String) in
      let answer = try decode(StatusResponseV1.self, fixtureObject("status-response-v1.\(name).json"))
      return FunnelCard.notCurrent(risk: Tone.risk(answer, readFailed: false, run: nil)).filter { $0.value != nil }
    }
    let stopped = try lit("operator-stopped")
    #expect(stopped.map(\.stage) == [.risk])
    #expect(stopped.first?.color == Tone.loss.fill && stopped.first?.text == Tone.loss.text)
    #expect(try lit("stale").isEmpty)
  }

  /// The bot's own stop after refused broker stops offers Resume, whatever cause the entry block
  /// names, and so does the operator's pause; Pause otherwise.
  @Test func refusedStopsOfferResume() throws {
    let refused = "stops-refused"
    for cause in ["stops_refused", "closing"] {
      let held = try status(block: cause, fence: refused)
      #expect(held.entriesHold == .stopsRefused)
      #expect(AppModel.entriesCommand(held) == .entryStop(on: false))
    }
    let paused = try status(block: "stops_refused", entryStop: true, fence: refused)
    #expect(paused.entriesHold == .paused)
    #expect(AppModel.entriesCommand(paused) == .entryStop(on: false))
    let capped = try status(block: "daily_ceiling")
    #expect(capped.entriesHold == nil)
    #expect(AppModel.entriesCommand(capped) == .entryStop(on: true))
    #expect(AppModel.entriesCommand(nil) == .entryStop(on: true))
    #expect(EntriesGlyph.make(try status(block: "stops_refused", fence: refused)).tone == .warning)
  }

  /// A cause that is a sentence already loses its full stop inside "Entries blocked: …." (it read
  /// "…..").
  @Test func causeInsideTheSentenceHasOneFullStop() {
    #expect(EntriesGlyph.clause("The bot is stopped.") == "The bot is stopped")
    #expect(EntriesGlyph.clause("Pause after a loss") == "Pause after a loss")
  }

  /// The bot sheet says that broker stops stay only while no card in it says so or may sell them.
  @Test func stopsStayUnlessACardMaySell() {
    for cards in [CommandDesk.Cards.stop, .entriesAndStop] { #expect(!cards.keepsStops) }
    for cards in [CommandDesk.Cards.start, .none] { #expect(cards.keepsStops) }
  }

  @Test func connectionDot() throws {
    let current = try fixture(StatusResponseV1.self, "status-response-v1.json")
    let stale = try fixture(StatusResponseV1.self, "status-response-v1.stale.json")
    #expect(ConnectionFreshness.color(response: current, fetchError: nil) == Palette.profit)
    #expect(ConnectionFreshness.color(response: stale, fetchError: nil) == Palette.warning)
    #expect(ConnectionFreshness.color(response: current, fetchError: "offline") == Palette.textQuaternary)
    #expect(ConnectionFreshness.color(response: nil, fetchError: "offline") == Palette.textQuaternary)
    #expect(ConnectionFreshness.color(response: nil, fetchError: nil) == Palette.loss)
  }

  /// Beside "quotes off" the dot is the stream's; an old status, a failed read or a resting bot
  /// outranks it.
  @Test func connectionDotFollowsTheStream() throws {
    let current = try fixture(StatusResponseV1.self, "status-response-v1.json")
    let stale = try fixture(StatusResponseV1.self, "status-response-v1.stale.json")
    func dot(_ stream: StreamHealth?) -> Color {
      ConnectionFreshness.color(response: current, fetchError: nil, stream: stream)
    }
    #expect(dot(.fresh) == Palette.profit)
    #expect(dot(.off) == Palette.textQuaternary)
    #expect(dot(.quiet) == Palette.warning)
    #expect(dot(.lost) == Palette.warning)
    #expect(dot(nil) == Palette.profit)
    #expect(ConnectionFreshness.color(response: stale, fetchError: nil, stream: .off) == Palette.warning)
    #expect(ConnectionFreshness.color(response: current, fetchError: "offline", stream: .lost) == Palette.textQuaternary)
    #expect(ConnectionFreshness.color(response: current, fetchError: nil, rests: true, stream: .lost)
      == Palette.textQuaternary)
  }

  /// While the bot rests by its schedule (a weekend), its last session's status is old by design:
  /// a quiet grey dot and "updated 2 d ago", never an amber "· stale".
  @Test func restingBotsOldStatusIsNotStale() throws {
    let stale = try fixture(StatusResponseV1.self, "status-response-v1.stale.json")
    #expect(ConnectionFreshness.color(response: stale, fetchError: nil, rests: true) == Palette.textQuaternary)
    let read = Date(timeIntervalSince1970: 1_800_000_000)
    #expect(Format.age(stale, readAt: read, now: read).key == "age.stale")
    #expect(Format.age(stale, readAt: read, now: read, stale: false).key == "age.updated")
  }

  /// The age counts on from the last answer while no read answers, and says stale once reads fail:
  /// never "updated 2 s ago" forty minutes after the last answer.
  @Test func ageCountsOnWithoutAnswers() throws {
    let current = try fixture(StatusResponseV1.self, "status-response-v1.json")
    let age = try #require(current.ageSeconds).value
    let read = Date(timeIntervalSince1970: 1_800_000_000)
    let later = read.addingTimeInterval(2_400)
    let counted = Elapsed.text(seconds: NSDecimalNumber(decimal: age).intValue + 2_400)
    #expect(String(localized: Format.age(current, readAt: read, now: later)) == String(localized: L10n.Age.updated(counted)))
    #expect(Format.age(current, readAt: read, now: later, failed: true).key == "age.stale")
    #expect(Format.age(current, readAt: nil, now: later).key == "age.none")
  }

  /// Close all on Positions is the existing emergency command, confirmed by its hold, and its
  /// card counts what the positions are worth at their entry price until a mark is current.
  @Test func closeAllIsTheEmergencyConfirmedByItsHold() throws {
    #expect(PositionsCloseAll.command == .emergency)
    #expect(PositionsCloseAll.command.path == "/commands/emergency")
    #expect(!BotControl.needsOwner(PositionsCloseAll.command, live: true))
    let status = try #require(try fixture(StatusResponseV1.self, "status-response-v1.json").status)
    let worth = PositionsCloseAll.worth(status.positions, marks: [:])
    let expected = status.positions.reduce(Decimal(0)) { $0 + $1.quantity.value * $1.entryPrice.value }
    #expect(worth == expected && worth > 0)
  }

  /// A press decided in paper that meets a live status at the send needs the owner it never
  /// asked, and is refused; one that asked, or that the live status does not guard, goes on.
  @Test func pressDecidedInPaperIsRefusedOnceLive() {
    #expect(BotControl.unasked(.entryStop(on: false), asked: false, live: true))
    #expect(BotControl.unasked(nil, asked: false, live: true))
    #expect(!BotControl.unasked(.entryStop(on: false), asked: true, live: true))
    #expect(!BotControl.unasked(nil, asked: true, live: true))
    #expect(!BotControl.unasked(.entryStop(on: false), asked: false, live: false))
    #expect(!BotControl.unasked(nil, asked: false, live: false))
    #expect(!BotControl.unasked(.flatten, asked: false, live: true))
  }

  /// Face ID follows a hold only where the bot may trade real money again: resuming entries or
  /// starting the bot while live. Stopping, closing, cancelling and pausing need only their hold
  /// or tap, in paper and live alike.
  @Test func faceIDOnlyGuardsLiveResumeAndStart() {
    #expect(BotControl.needsOwner(.entryStop(on: false), live: true))
    #expect(!BotControl.needsOwner(.entryStop(on: false), live: false))
    #expect(BotControl.needsOwnerToStart(live: true))
    #expect(!BotControl.needsOwnerToStart(live: false))
    let lowerRisk: [OperatorCommand] = [
      .entryStop(on: true), .cancelOwnOrders, .cancelEntry("ABCD"), .flatten, .flattenSymbol("ABCD"), .stopBot,
      .stopBotMode(.leaveOpen), .stopBotMode(.closeAndStop), .emergency, .soldByHand("ABCD"), .chooseAccount("ab"),
    ]
    for command in lowerRisk {
      #expect(!BotControl.needsOwner(command, live: true))
      #expect(!BotControl.needsOwner(command, live: false))
    }
  }

  /// VoiceOver reads "no data yet" before the day is read, never a $0.00 day with 0 wins.
  @Test func dayResultBeforeTheDayIsReadSaysNoData() throws {
    let unread = String(localized: HomeView.dayResultLabel(stats: nil, result: 0))
    #expect(unread == String(localized: L10n.Home.dayResultUnavailable))
    let stats = Board.dayStats(try decode(StatusV1.self, try fixtureObject("status-v1.example.json")))
    let read = String(localized: HomeView.dayResultLabel(stats: stats, result: stats.resultUsd))
    #expect(read == String(localized: L10n.Home.dayResult(Money.signedUSD(stats.resultUsd), stats.wins, stats.losses)))
  }
}

/// The tab bar takes its own height whatever height it is offered, and fits the screen's width:
/// at large text sizes it once grew to the whole screen and pushed the first tab off the left
/// edge (layout sweep, 2026-11-19).
@MainActor
@Suite struct TabBarLayoutTests {
  /// A standard iPhone's width, in points.
  static let screenWidth: CGFloat = 402
  /// Two heights offered to the bar, in points: a phone screen's and far more.
  static let screenHeight: CGFloat = 874
  static let tallHeight: CGFloat = 4000

  private func size(offered height: CGFloat, text: DynamicTypeSize) -> CGSize {
    let bar = TickrTabBar(fromEdge: true).environment(AppModel()).environment(\.dynamicTypeSize, text)
    return UIHostingController(rootView: bar).sizeThatFits(in: CGSize(width: Self.screenWidth, height: height))
  }

  @Test(arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility5])
  func theBarKeepsItsHeightAndFitsTheWidth(text: DynamicTypeSize) {
    let onScreen = size(offered: Self.screenHeight, text: text)
    let offeredMore = size(offered: Self.tallHeight, text: text)
    #expect(onScreen.height == offeredMore.height)
    #expect(onScreen.height < Self.screenHeight)
    #expect(onScreen.width <= Self.screenWidth)
  }
}
