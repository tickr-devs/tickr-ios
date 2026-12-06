#if os(macOS)
import AppKit
import SwiftUI
import TickrDesign
import TickrKit

/// Builds each Settings pane once, out of sight, so that the Settings window and each tab open as
/// quickly the first time as later. The first time SwiftUI builds a view it looks up the protocols
/// of each of its view types, scanning every conformance record of the app; those lookups are kept
/// for the process, so one build ahead of time takes them off ⌘, and the tour's Settings tips.
/// Each pane is laid out in a borderless window that is never shown, one pane per turn of the main
/// run loop, then the window is closed. The copies tell the tour nothing and start no reads
/// (`prewarming`).
@MainActor
enum SettingsPrewarm {
  static func run(model: AppModel) async {
    for tab in SettingsTab.allCases {
      guard !Task.isCancelled else { return }
      let view = SettingsView(tab: tab)
        .environment(model)
        .environment(\.prewarming, true)
      let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
      window.isReleasedWhenClosed = false
      let host = NSHostingView(rootView: view)
      window.contentView = host
      window.alphaValue = 0
      window.ignoresMouseEvents = true
      window.setContentSize(host.fittingSize)
      window.setFrameOrigin(NSPoint(x: -window.frame.width * 4, y: -window.frame.height * 4))
      window.orderFrontRegardless()
      host.layoutSubtreeIfNeeded()
      host.display()
      window.orderOut(nil)
      window.contentView = nil
      window.close()
      await Task.yield()
    }
  }
}
#endif
