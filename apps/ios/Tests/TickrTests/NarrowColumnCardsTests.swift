import SwiftUI
import Testing
@testable import Tickr
import TickrDesign
import TickrKit
import UIKit

/// Answers the status and the settings with their fixtures, so the model knows how old a price may be.
private struct CurrentPriceStub: APITransport {
  static let okStatus = 200
  static let notFound = 404
  static let files = ["/status": "status-response-v1.json", "/settings": "settings-v1.json"]

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    let body = try Self.files[url.path()].map { try Data(contentsOf: fixturesDir.appending(path: $0)) }
    let response = try #require(HTTPURLResponse(url: url, statusCode: body == nil ? Self.notFound : Self.okStatus,
      httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]))
    return (body ?? Data(), response)
  }
}

/// Home's position cards and Activity's day card in the narrow column a folded Duo in landscape gives them.
@MainActor
@Suite(.container) struct NarrowColumnCardsTests {
  /// Width of a card in one of the two columns, in points.
  private static let column: CGFloat = 275
  /// Width of a card on an ordinary iPhone, in points.
  private static let phone: CGFloat = 370
  /// What rounding a size to the screen's pixels may add, in points.
  private static let rounding: CGFloat = 1

  init() {
    Container.shared.apiClient.register { APIClient(baseURL: $0.baseURL, token: $0.token, transport: CurrentPriceStub()) }
  }

  private func size(_ view: some View, width: CGFloat = column) -> CGSize {
    UIHostingController(rootView: view.environment(\.dynamicTypeSize, .large))
      .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
  }

  /// The card of a position with `result` at the live bid of the fixture's quote number `quote`.
  private func positionCard(_ result: Decimal, quote: Int = 0) async throws -> some View {
    let model = AppModel.pointed(at: try #require(URL(string: "http://cards.test")))
    await model.refresh()
    let status = try fixture(StatusV1.self, "status-v1.example.json")
    let position = try #require(status.positions.first)
    let quote = try fixture(QuotesResponseV1.self, "quotes-response-v1.json").quotes.quotes[quote]
    let price = try #require(LivePrice(quote: quote, now: quote.quotedAt.date, maxAgeSeconds: 60))
    let marks = PositionMarks(live: price, entry: price.bid - result, stop: nil, quantity: 1)
    try #require(model.isCurrent(marks), "an old result draws no tag, and is narrower")
    return HomePositionRow(position: position, status: status, marks: marks).environment(model)
  }

  @Test("A position's card is no wider than its column, whatever its result", arguments: [636, 10_924, 1_234_567] as [Decimal])
  func positionCardFits(result: Decimal) async throws {
    #expect(size(try await positionCard(result)).width <= Self.column + Self.rounding)
  }

  @Test("A result of five figures stands beside the symbol, as a smaller one does")
  func positionCardOneRow() async throws {
    let long = size(try await positionCard(10_924)).height
    #expect(long <= size(try await positionCard(636)).height + Self.rounding)
  }

  @Test("At large text sizes the card keeps the last price under the symbol", arguments: [DynamicTypeSize.large, .xxLarge])
  func largeTextKeepsThePrice(typeSize: DynamicTypeSize) async throws {
    func picture(quote: Int) async throws -> Data {
      let card = try await positionCard(636, quote: quote).environment(\.dynamicTypeSize, typeSize)
        .frame(width: Self.phone)
      return try #require(ImageRenderer(content: card).uiImage?.pngData())
    }
    // The two cards differ in nothing but the last price.
    let first = try await picture(quote: 0)
    #expect(try await picture(quote: 0) == first)
    #expect(try await picture(quote: 1) != first)
  }

  @Test("The funnel's nine rings fit the card in the column")
  func funnelRings() {
    let stages = PipelineStage.allCases.map { FunnelStage(stage: $0, color: $0.fill, text: $0.text, count: 1, value: "1") }
    let room = Self.column - Tokens.Space.l * 2
    #expect(size(FunnelRings(stages, moving: false), width: room).width <= room + Self.rounding)
  }

  @Test("The curve narrows beside a long result, then goes under it")
  func curveWidth() {
    let gap = DayCardLayout.gap
    let figures: CGFloat = 190
    #expect(DayCardLayout.curve(beside: figures, room: figures + gap + 120) == DayCardLayout.curveWidth)
    #expect(DayCardLayout.curve(beside: figures, room: figures + gap + 119) == DayCardLayout.curveNarrow)
    #expect(DayCardLayout.curve(beside: figures, room: figures + gap + 59) == nil)
  }

  @Test("The day's result stays on one line, beside its curve or over it", arguments: [14_444.25, -14_444.25] as [Decimal])
  func dayCard(result: Decimal) {
    let card = DayCard(label: "Today", live: true, figures: DayFigures(result: result,
      counts: L10n.Activity.pastCounts(3, 2, 1), tally: DayFigures.Tally(closed: 3, wins: 2, losses: 1),
      curve: [0, 12, -4, 42.5]))
    let figure = size(Text(verbatim: Money.signedUSD(result)).font(Tokens.Typography.titleMonoBold).fixedSize()).width
    let beside = figure + DayCardLayout.gap + DayCardLayout.curveNarrow + Tokens.Space.l * 2
    let whole = size(card, width: beside + DayCardLayout.curveWidth).height
    #expect(abs(size(card, width: beside + Self.rounding).height - whole) <= Self.rounding)
    // Taller by the curve and its gap alone: the result takes no second line.
    let under = size(card, width: beside - 2 * Self.rounding)
    #expect(abs(under.height - whole - DayCardLayout.gap - DayCard.curveHeight) <= Self.rounding)
    #expect(size(card).width <= Self.column + Self.rounding)
  }
}
