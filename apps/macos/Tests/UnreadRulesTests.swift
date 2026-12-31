import AppKit
import FactoryTesting
import SwiftUI
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

/// Trading rules that were never read while the link is down, as on a device without a sign-in: the
/// page and its history show the outline of their rows, never an empty page.
@MainActor
@Suite(.container) struct UnreadRulesTests {
  /// Width the pages are laid out at, in points.
  static let width: CGFloat = 600
  static let words = LocalizedStringResource(stringLiteral: "")

  /// No request leaves the device.
  private struct NoLink: APITransport {
    func response(to request: URLRequest) async throws -> (Data, URLResponse) { throw URLError(.notConnectedToInternet) }
  }

  private var actions: TradingRulesActions {
    TradingRulesActions(set: { _, _ in false }, cancelWaiting: { _ in false }, putBack: { _ in false })
  }

  private func height(_ page: some View) -> CGFloat {
    let context = ReadFailureContext(connectionDown: true, noData: true, detailsLabel: Self.words, waiting: Self.words)
    let view = NSHostingView(rootView: page.environment(\.readFailureContext, context).frame(width: Self.width))
    view.layoutSubtreeIfNeeded()
    return view.fittingSize.height
  }

  @Test("Rules never read leave no empty page")
  func outline() async throws {
    let store = TradingRulesStore()
    await store.refresh(APIClient(baseURL: APIClient.defaultBaseURL, transport: NoLink()))
    try #require(store.rules == nil && store.readError != nil)
    let owner = OwnerCheckLook(name: "")
    // What a card shows while the link is down in place of its data; an empty page is lower.
    let outline = height(ReadFailureNote(Self.words, detail: nil, standsAlone: true))
    try #require(outline > height(ReadFailureNote(Self.words, detail: nil)))
    #expect(height(TradingRulesView(store, hours: nil, account: nil, reachable: false, owner: owner,
      actions: actions) {}) >= outline)
    #expect(height(TradingRulesHistoryView(store, reachable: false, owner: owner, actions: actions)) >= outline)
  }
}
