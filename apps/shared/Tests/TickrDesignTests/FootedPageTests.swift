#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TickrDesign

/// A popover's page over its button, hosted in less height than both need: the button stays inside the
/// popover, and a pick brings the page's end into view over it.
@MainActor @Suite struct FootedPageTests {
  static let width: CGFloat = 420
  static let height: CGFloat = 430
  /// Heights of a page that fits with the button and of one that does not, in points.
  nonisolated static let short: CGFloat = 200
  nonisolated static let long: CGFloat = 700
  /// Height of the button and of the page's last row, in points.
  static let row: CGFloat = 44
  /// How often, and how many times at most, a test looks whether the page stands where it should.
  static let poll = Duration.milliseconds(10)
  static let polls = 500

  /// Where the button and the page's last row stand.
  @MainActor private final class Frames {
    var foot = CGRect.zero
    var last = CGRect.zero
  }

  private struct Popover: View {
    let page: CGFloat
    let picked: Int
    let frames: Frames

    var body: some View {
      FootedPage(shows: picked) {
        VStack(spacing: .zero) {
          Color.clear.frame(height: page)
          Color.clear.frame(height: FootedPageTests.row)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.last = $0 }
        }
      } foot: {
        Color.clear.frame(height: FootedPageTests.row)
          .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.foot = $0 }
      }
      .frame(width: FootedPageTests.width)
    }
  }

  /// The popover in a window that is never shown: outside a window a scroll view does not scroll.
  private func host(_ popover: Popover) -> (NSWindow, NSHostingView<Popover>) {
    let frame = CGRect(x: 0, y: 0, width: Self.width, height: Self.height)
    let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: true)
    // ARC owns the window.
    window.isReleasedWhenClosed = false
    let view = NSHostingView(rootView: popover)
    // The window keeps its height, whatever the page needs.
    view.sizingOptions = []
    window.contentView = view
    return (window, view)
  }

  /// Lays `view` out until `done`, or gives up after `polls`.
  private func wait(_ view: NSView, until done: () -> Bool) async throws {
    for _ in 0..<Self.polls where !done() {
      view.layoutSubtreeIfNeeded()
      try await Task.sleep(for: Self.poll)
    }
  }

  private func footIsInside(_ frames: Frames) -> Bool {
    frames.foot.height > 0 && frames.foot.minY >= 0 && frames.foot.maxY <= Self.height
  }

  @Test("In a low popover the button stays in view, and the page starts at its top")
  func buttonStays() async throws {
    let frames = Frames()
    let (window, view) = host(Popover(page: Self.long, picked: 0, frames: frames))
    try await wait(view) { frames.foot != .zero && frames.last != .zero }
    #expect(footIsInside(frames))
    #expect(frames.last.minY > frames.foot.maxY, "the page's end is further down")
    window.close()
  }

  @Test("A pick brings the page's end into view, also when the pick made the page too tall",
    arguments: [FootedPageTests.short, FootedPageTests.long])
  func pickShowsTheEnd(before: CGFloat) async throws {
    let frames = Frames()
    let (window, view) = host(Popover(page: before, picked: 0, frames: frames))
    try await wait(view) { frames.foot != .zero }
    frames.last = .zero
    view.rootView = Popover(page: Self.long, picked: 1, frames: frames)
    try await wait(view) { frames.last != .zero && frames.last.maxY <= frames.foot.minY }
    #expect(frames.last != .zero && frames.last.maxY <= frames.foot.minY)
    #expect(footIsInside(frames))
    window.close()
  }
}
#endif
