#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TickrDesign

/// Where on a card the pointer is, in a window that is never shown.
@MainActor @Suite struct FingerWatchMacTests {
  static let window = CGRect(x: 100, y: 120, width: 400, height: 300)
  static let card = CGRect(x: 20, y: 50, width: 200, height: 80)
  /// The pointer on the card, from its top left corner.
  static let pointer = CGPoint(x: 10, y: 5)
  /// How often, and how many times at most, the test looks whether the card stands in the window.
  static let poll = Duration.milliseconds(10)
  static let polls = 200

  @Test("A point of the screen is found on the card from its top left corner, wherever the window stands")
  func pointerOnTheCard() async throws {
    let place = HoldPlace()
    let window = NSWindow(contentRect: Self.window, styleMask: .borderless, backing: .buffered, defer: true)
    let content = NSHostingView(rootView: Color.clear
      .frame(width: Self.card.width, height: Self.card.height)
      .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place.moved(to: $0) }
      .watchesFingers(for: place)
      .padding(.leading, Self.card.minX)
      .padding(.top, Self.card.minY)
      .frame(width: Self.window.width, height: Self.window.height, alignment: .topLeading))
    window.contentView = content
    for _ in 0..<Self.polls where place.local == nil || place.frame == .zero {
      content.layoutSubtreeIfNeeded()
      try await Task.sleep(for: Self.poll)
    }
    #expect(place.frame == Self.card)
    let screen = CGPoint(x: window.frame.minX + Self.card.minX + Self.pointer.x,
      y: window.frame.maxY - Self.card.minY - Self.pointer.y)
    let local = try #require(place.local)
    #expect(local(screen) == Self.pointer)
  }
}
#endif
