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
  /// The least height an outline of rows takes, in points; an empty page takes none.
  static let leastOutline: CGFloat = 60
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
    #expect(height(TradingRulesView(store, hours: nil, account: nil, reachable: false, owner: owner,
      actions: actions) {}) > Self.leastOutline)
    #expect(height(TradingRulesHistoryView(store, reachable: false, owner: owner, actions: actions)) > Self.leastOutline)
  }
}
