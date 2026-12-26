import AppKit
import FactoryTesting
import SwiftUI
import Testing
import TickrKit
@testable import TickrScreens

/// The scheduled jobs in a sheet too narrow for their columns: two lines a job, never a column one
/// letter wide.
@MainActor
@Suite(.container) struct JobsListFitTests {
  /// Width of the card in the Settings sheet of an unfolded iPhone, in points.
  static let narrow: CGFloat = 365
  /// Width of the card in the Mac's Settings window, in points.
  static let mac: CGFloat = 450
  /// A width every language's columns fit in, in points.
  static let roomy: CGFloat = 900
  /// Lines a job takes at most.
  static let lines: CGFloat = 2
  nonisolated static let languages = ["en", "es-US"]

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

  @Test("In a narrow sheet a job takes two lines at most", arguments: languages)
  func narrowSheet(language: String) async throws {
    let columns = try await height(width: Self.roomy, language: language)
    let stacked = try await height(width: Self.narrow, language: language)
    #expect(stacked > columns)
    #expect(stacked < columns * Self.lines)
  }

  @Test("The Mac's window keeps one line a job")
  func macWindow() async throws {
    let mac = try await height(width: Self.mac, language: "en")
    #expect(try await height(width: Self.roomy, language: "en") == mac)
  }
}
