#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TickrDesign

@MainActor @Suite(.serialized) struct FootedProbeTests {
  @MainActor final class Frames { var foot = CGRect.zero; var last = CGRect.zero }

  struct Popover: View {
    let page: CGFloat
    let picked: Int
    let frames: Frames
    let still: Bool
    var body: some View {
      FootedPage(shows: picked) {
        VStack(spacing: 0) {
          Color.red.frame(height: page)
          Color.blue.frame(height: 44)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.last = $0 }
        }
      } foot: {
        Color.green.frame(height: 44)
          .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.foot = $0 }
      }
      .frame(width: 420)
      .transaction { if still { $0.animation = nil } }
    }
  }

  func scroll(_ v: NSView) -> NSScrollView? {
    if let s = v as? NSScrollView { return s }
    for c in v.subviews { if let s = scroll(c) { return s } }
    return nil
  }

  @Test(arguments: [0, 1, 2], [false, true]) func probe(window: Int, still: Bool) async throws {
    for before: CGFloat in [200, 700] {
      let frames = Frames()
      let view = NSHostingView(rootView: Popover(page: before, picked: 0, frames: frames, still: still))
      view.frame = CGRect(x: 0, y: 0, width: 420, height: 430)
      var win: NSWindow?
      if window > 0 {
        win = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: window == 1)
        win?.isReleasedWhenClosed = false
        win?.contentView = view
        if window == 2 { win?.orderFrontRegardless() }
      }
      for _ in 0..<20 { view.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(20)) }
      print("PROBE", window, still, before, "start", frames.foot, frames.last)
      view.rootView = Popover(page: 700, picked: 1, frames: frames, still: still)
      for step in 0..<100 {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(20))
        if step == 5 || step == 40 || step == 99 {
          let s = scroll(view)
          print("PROBE", window, still, before, step, "foot", frames.foot, "last", frames.last, "clip", s?.contentView.bounds ?? .zero,
            "doc", s?.documentView?.frame ?? .zero, "insets", s?.contentInsets.bottom ?? -1)
        }
      }
      win?.close()
    }
  }
}
#endif
