import SwiftUI
import Testing
import TickrDesign
import UIKit

/// A chart's panel that is open while the iPhone turns.
@MainActor
@Suite("A choice panel open while the phone turns", .serialized)
struct ChoicePanelTurnTests {
  @MainActor @Observable final class Shown {
    var open = false
  }

  private struct Page: View {
    @Bindable var shown: Shown

    var body: some View {
      Color.clear.frame(width: ChoicePanelTurnTests.button, height: ChoicePanelTurnTests.button)
        .choicePanel(isPresented: $shown.open) { _ in Color.clear.frame(height: ChoicePanelTurnTests.button) }
    }
  }

  private static let button: CGFloat = 44
  private static let poll = Duration.milliseconds(100)
  /// Looks until a state is given up, about ten seconds.
  private static let polls = 100

  private static func comes(_ state: () -> Bool) async throws -> Bool {
    for _ in 0..<polls where !state() { try await Task.sleep(for: poll) }
    return state()
  }

  @Test("It closes, and opens again on the turned screen", arguments: [UIUserInterfaceSizeClass.regular, .compact])
  func turn(from height: UIUserInterfaceSizeClass) async throws {
    let scene = try #require(UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene), shown = Shown()
    let page = UIHostingController(rootView: Page(shown: shown))
    window.traitOverrides.horizontalSizeClass = .compact
    window.traitOverrides.verticalSizeClass = height
    window.rootViewController = page
    window.isHidden = false
    defer { window.isHidden = true }

    shown.open = true
    try #require(try await Self.comes { page.presentedViewController != nil })
    window.traitOverrides.verticalSizeClass = height == .regular ? .compact : .regular
    #expect(try await Self.comes { page.presentedViewController == nil })
    #expect(!shown.open)

    shown.open = true
    #expect(try await Self.comes { page.presentedViewController != nil })
  }
}
