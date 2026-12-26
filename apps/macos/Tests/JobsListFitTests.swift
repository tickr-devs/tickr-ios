import AppKit
import FactoryTesting
import SwiftUI
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

/// The scheduled jobs in a sheet too narrow for their columns: the state and time go under the name,
/// and a long text wraps between its words, never in a column one letter wide.
@MainActor
@Suite(.container) struct JobsListFitTests {
  /// Width of the Settings sheet of an unfolded iPhone, in points.
  static let narrowSheet: CGFloat = 545
  /// A width every language's columns fit in, in points.
  static let roomy: CGFloat = 900
  /// How many times its height in columns the list may take: two lines a job and a few wrapped names. With
  /// a letter a line it grows far past that.
  static let growth: CGFloat = 2.5
  nonisolated static let languages = ["en", "es-US"]

  /// Width of the card in a Settings window or sheet `width` points wide: beside the list of pages, inside
  /// the page's padding.
  private func card(in width: CGFloat) -> CGFloat {
    width - SettingsList.width - Tokens.Space.l * CardArrangement.paddedEdges
  }

  /// The height the list takes on the contract's jobs, in a card `width` points wide.
  private func height(width: CGFloat, language: String) async throws -> CGFloat {
    Container.shared.urlSession.register { FixtureProtocol.session() }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshJobs()
    try #require(model.jobs != nil)
    let list = JobsSection().environment(model).environment(\.locale, Locale(identifier: language))
    let view = NSHostingView(rootView: list.frame(width: width))
    view.frame = CGRect(origin: .zero, size: view.fittingSize)
    view.layoutSubtreeIfNeeded()
    return view.fittingSize.height
  }

  @Test("In a narrow sheet the list stacks and no text stands a letter a line", arguments: languages)
  func narrowSheet(language: String) async throws {
    let columns = try await height(width: Self.roomy, language: language)
    let stacked = try await height(width: card(in: Self.narrowSheet), language: language)
    #expect(stacked > columns)
    #expect(stacked < columns * Self.growth)
  }

  @Test("The Mac's window keeps one line a job")
  func macWindow() async throws {
    let mac = try await height(width: card(in: SettingsView.width), language: "en")
    #expect(try await height(width: Self.roomy, language: "en") == mac)
  }
}
