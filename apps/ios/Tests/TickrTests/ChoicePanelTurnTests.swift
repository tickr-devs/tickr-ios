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

  private struct OldForm: ViewModifier {
    @Binding var open: Bool
    @Environment(\.verticalSizeClass) private var height
    private var sheet: Bool { height != .compact }
    func body(content: Content) -> some View {
      content
        .sheet(isPresented: sheet ? $open : .constant(false)) { Color.clear }
        .popover(isPresented: sheet ? .constant(false) : $open) {
          Color.clear.frame(width: 100, height: 100).presentationCompactAdaptation(.popover)
        }
        .onChange(of: sheet) { open = false }
    }
  }

  private struct OldPage: View {
    @Bindable var shown: Shown
    var body: some View { Color.clear.frame(width: 44, height: 44).modifier(OldForm(open: $shown.open)) }
  }

  @Test func oldStays() async throws {
    let scene = try #require(UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene), shown = Shown()
    let page = UIHostingController(rootView: OldPage(shown: shown))
    window.traitOverrides.horizontalSizeClass = .compact
    window.traitOverrides.verticalSizeClass = .regular
    window.rootViewController = page
    window.isHidden = false
    defer { window.isHidden = true }
    shown.open = true
    try #require(try await Self.comes { page.presentedViewController != nil })
    window.traitOverrides.verticalSizeClass = .compact
    let closed = try await Self.comes { page.presentedViewController == nil }
    withKnownIssue { #expect(closed) }
  }
}
