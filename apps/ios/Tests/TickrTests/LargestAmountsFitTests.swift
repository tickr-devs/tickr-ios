import SwiftUI
import Testing
@testable import Tickr
import TickrDesign
import TickrKit
import UIKit

/// Home's, Risk's, Activity's and the Lab's amounts at the largest text size inside a card of the narrowest iPhone: an
/// amount wider than its room is cut at the screen's edge, or breaks before its cents.
@MainActor
@Suite struct LargestAmountsFitTests {
  /// The narrowest iPhone's width less the page's and the card's insets on both sides.
  private static let room: CGFloat = 375 - 4 * Tokens.Space.l
  private static let amounts: [Decimal] = [636, 69_600, 1_234_567, -1_234_567]

  private func size(_ view: some View, text: DynamicTypeSize, width: CGFloat = room) -> CGSize {
    UIHostingController(rootView: view.environment(\.dynamicTypeSize, text))
      .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
  }

  @Test("A position's result stays inside its card", arguments: [DynamicTypeSize.large, .accessibility5])
  func positionResult(text: DynamicTypeSize) {
    for amount in Self.amounts {
      let tag = SizedToFit { DeltaTag(amount, text: Money.signedUSD(amount)) }
      #expect(size(tag, text: text).width <= Self.room, "\(Money.signedUSD(amount))")
    }
  }

  @Test("At the reader's own size where it fits")
  func ownSize() {
    let tag = DeltaTag(636, text: Money.signedUSD(636))
    #expect(size(SizedToFit { tag }, text: .large) == size(tag, text: .large))
  }

  @Test("One text size down where the reader's own does not fit, not more")
  func oneStepDown() {
    let tag = DeltaTag(1_234_567, text: Money.signedUSD(1_234_567))
    let next = size(tag, text: .accessibility4, width: .greatestFiniteMagnitude).width
    let room = next + 1
    #expect(size(tag, text: .accessibility5, width: .greatestFiniteMagnitude).width > room)
    #expect(abs(size(SizedToFit { tag }, text: .accessibility5, width: room).width - next) < 1)
  }

  @Test("The day's result without its ring stays whole beside or under its label", arguments: [
    DynamicTypeSize.large, .accessibility5,
  ])
  func dayResult(text: DynamicTypeSize) {
    for amount in Self.amounts {
      let written = Money.signedUSD(amount)
      let figure = Text(verbatim: written).font(Tokens.Typography.metric).fixedSize()
      let line = size(DayResultLine(L10n.Home.today, text: written) { figure }, text: text)
      #expect(line.width <= Self.room, "\(written)")
      // At most the label, their spacing and the figure on one line at the reader's own size.
      let stacked = size(CardLabel(L10n.Home.today), text: text).height + Tokens.Space.xxs
        + size(figure, text: text, width: .greatestFiniteMagnitude).height
      #expect(line.height <= stacked + 1, "\(written)")
    }
  }

  @Test("Activity's and the Lab's result of the day stay on one line inside their card", arguments: [
    DynamicTypeSize.accessibility1, .accessibility5,
  ], [Tokens.Typography.titleMonoBold, Tokens.Typography.metric])
  func dayResultInCard(text: DynamicTypeSize, font: Font) {
    for amount in Self.amounts {
      let written = Money.signedUSD(amount)
      let figure = size(WholeFigure(written, font: font) { Text(verbatim: written).font(font) }, text: text)
      let oneLine = size(Text(verbatim: written).font(font), text: text, width: .greatestFiniteMagnitude).height
      #expect(figure.width <= Self.room, "\(written)")
      #expect(figure.height <= oneLine + 1, "\(written)")
    }
  }

  @Test("The day's result without its ring takes its size from the end value alone, not from an amount still counting",
    arguments: [DynamicTypeSize.large, .accessibility5])
  func dayResultWhileCounting(text: DynamicTypeSize) {
    let end = Money.signedUSD(3536)
    func line(drawn: String) -> CGSize {
      size(DayResultLine(L10n.Home.today, text: end) {
        Text(verbatim: drawn).font(Tokens.Typography.metric)
      }, text: text)
    }
    for amount in [Decimal(1_234_567), 0] {
      #expect(line(drawn: Money.signedUSD(amount)) == line(drawn: end), "\(Money.signedUSD(amount))")
    }
  }

  @Test("A legend line breaks after its word, never inside the amount", arguments: [
    DynamicTypeSize.large, .accessibility2, .accessibility5,
  ])
  func legendLine(text: DynamicTypeSize) {
    let font = Tokens.Typography.subheadlineMono.weight(.semibold)
    for amount in Self.amounts {
      let legend = DayPartsLegend(Board.DayParts(closed: amount, open: 0), font: font, amount: Money.signedUSD)
      let whole = size(legend, text: text)
      // At most two lines: the word, then the amount; three lines at the size drawn would be a cut amount.
      let oneLine = size(Text(verbatim: "Closed").font(font), text: text).height
      #expect(whole.width <= Self.room, "\(Money.signedUSD(amount))")
      #expect(whole.height < 2.5 * oneLine, "\(Money.signedUSD(amount))")
    }
  }

  @Test("The room left stands over its limit, which keeps the card's whole width", arguments: [
    DynamicTypeSize.accessibility1, .accessibility5,
  ])
  func roomLeft(text: DynamicTypeSize) {
    let figure = size(Text(verbatim: Money.usd(4_979.54)).font(Tokens.Typography.metric), text: text,
      width: .greatestFiniteMagnitude)
    let limit = size(Text(RiskRoomText.left(Money.usd(5000))).font(Tokens.Typography.caption), text: text)
    let panel = size(roomPanel([]), text: text)
    #expect(panel.width <= Self.room)
    #expect(panel.height <= figure.height + limit.height + Tokens.Size.bar + 3 * Tokens.Space.s + 1)
  }

  @Test("An amount among the room's facts stays on one line", arguments: [
    DynamicTypeSize.accessibility1, .accessibility5,
  ])
  func roomFacts(text: DynamicTypeSize) {
    let amount = Money.signedUSD(1_234_567)
    let label = RiskRoomText.netResult
    let one = size(Text(label).font(Tokens.Typography.caption), text: text).height + Tokens.Space.xxs
      + size(Text(verbatim: amount).font(Tokens.Typography.calloutMono), text: text, width: .greatestFiniteMagnitude).height
    let facts = [RiskFact(.netResult, label, value: amount), RiskFact(.reservations, label, value: amount)]
    let grid = size(roomPanel(facts), text: text).height - size(roomPanel([]), text: text).height
    #expect(grid <= 2 * (one + Tokens.Space.s) + 1)
  }

  @Test("The last calculated size stays inside its card with a share count of eight digits", arguments: [
    DynamicTypeSize.accessibility1, .accessibility5,
  ])
  func calculatedSize(text: DynamicTypeSize) throws {
    let latest = try #require(try fixture(WatchingV1.self, "watching-v1.notional-cap.json").latestSize)
    // Longer than any count the app writes in full, so it covers the longer word for shares in Spanish too.
    let words = SizeText(usd: Money.usd, price: Money.usdPrice, shares: { _ in "12,345,678" })
    let sizing = EntrySizing(size: latest, configured: nil, text: words)
    #expect(!sizing.limits.isEmpty)
    #expect(size(EntrySizingSection(sizing: sizing), text: text).width <= Self.room)
  }

  @Test("A recorded day's result and its limit stay inside their card", arguments: [
    DynamicTypeSize.accessibility1, .accessibility5,
  ])
  func recordedDay(text: DynamicTypeSize) {
    for amount in Self.amounts {
      let panel = RecordedRiskPanel(result: amount, limit: 5000, day: "Dec 16")
      #expect(size(panel, text: text).width <= Self.room, "\(Money.signedUSD(amount))")
    }
  }

  @Test("The account's equity and the amounts of its lines stay on one line inside their card", arguments: [
    DynamicTypeSize.accessibility1, .accessibility5,
  ])
  func account(text: DynamicTypeSize) {
    for amount in Self.amounts {
      let written = Money.signedUSD(amount)
      let equity = Text(verbatim: written).font(Tokens.Typography.metric)
      let line = Text(verbatim: written).font(Tokens.Typography.calloutMono)
      for (drawn, whole) in [
        (size(equity.wholeAtLargestText(), text: text), size(equity, text: text, width: .greatestFiniteMagnitude)),
        (size(WholeValue(written).font(Tokens.Typography.calloutMono), text: text),
          size(line, text: text, width: .greatestFiniteMagnitude)),
      ] {
        #expect(drawn.width <= Self.room, "\(written)")
        #expect(drawn.height <= whole.height + 1, "\(written)")
      }
    }
  }

  private func roomPanel(_ facts: [RiskFact]) -> some View {
    RiskRoomPanel(room: 4_979.54, current: true, limit: 5000, reserved: nil, facts: facts, sizing: nil)
  }

  @Test("The Chart header's price, change and its period stay inside the narrowest page", arguments: [
    DynamicTypeSize.accessibility1, .accessibility5,
  ])
  func chartHeader(text: DynamicTypeSize) throws {
    // The page's inset and the header card's own, on both sides.
    let room = 375 - 2 * (Tokens.Space.l + Tokens.Space.m)
    for (price, change) in [(2.58, -0.8924), (1_234.56, 12.3456)] {
      let figures = ChartFigures {
        Text(verbatim: Money.price(price)).font(Tokens.Typography.figure)
        Text(verbatim: Percent.signed(fraction: Decimal(change))).font(Tokens.Typography.captionMono)
      }
      #expect(size(figures, text: text, width: room).width <= room, "\(price)")
    }
    // Last year's day in Spanish has the longest words.
    let spanish = Locale(identifier: "es_US")
    let start = try #require(ISO8601DateFormatter().date(from: "2025-12-01T15:00:00Z"))
    let first = Candle(start: start, end: start.addingTimeInterval(60), open: 2, high: 2, low: 2, close: 2, volume: 0)
    let year = try #require(ISO8601DateFormatter().date(from: "2026-12-01T15:00:00Z"))
    let change = try #require(ChartChange(price: 3, first: first, day: nil, oneDay: false))
    let words = ChartPeriodWords(words: change.words(now: year, locale: spanish)).environment(\.locale, spanish)
    #expect(size(words, text: text, width: room).width <= room)
  }
}
