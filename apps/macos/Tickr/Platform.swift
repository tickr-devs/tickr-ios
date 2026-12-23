import SwiftUI
import TickrDesign

// The screens run on the Mac and, in regular width, on iPad and the unfolded iPhone (TickrScreens,
// Package.swift). The few modifiers only the Mac has are wrapped here, so a screen calls one name
// and does the right thing on both.

extension View {
  /// The pointing hand over a link on the Mac, while `on`; a touch screen has no pointer.
  @ViewBuilder
  func linkPointer(_ on: Bool = true) -> some View {
    #if os(macOS)
    pointerStyle(on ? .link : nil)
    #else
    self
    #endif
  }

  /// A short explanation of this view: the system tooltip under the Mac's pointer; on a touch
  /// screen, which has no pointer to rest, a long press shows it in the apps' hint bubble (`hint`),
  /// so nothing is said only on hover.
  @ViewBuilder
  func tip(_ text: Text) -> some View {
    #if os(macOS)
    help(text)
    #else
    hint(text)
    #endif
  }

  /// `tip` for a view that is not a control (a chip that opens nothing). On the Mac SwiftUI's
  /// `help` there showed only every other time the pointer came back (a control's help shows each
  /// time), so an AppKit view lies over it and carries the tooltip itself.
  @ViewBuilder
  func plainTip(_ text: String) -> some View {
    #if os(macOS)
    overlay { ToolTipArea(text: text) }
    #else
    hint(Text(verbatim: text))
    #endif
  }
}

#if os(macOS)
/// A transparent AppKit view whose tooltip is `text`, for `plainTip`.
private struct ToolTipArea: NSViewRepresentable {
  let text: String

  func makeNSView(context: Context) -> NSView {
    let view = NSView()
    view.toolTip = text.isEmpty ? nil : text
    return view
  }

  func updateNSView(_ view: NSView, context: Context) {
    let tip = text.isEmpty ? nil : text
    if view.toolTip != tip { view.toolTip = tip }
  }
}
#endif

/// The platform's font (`NSFont` on the Mac, `UIFont` on iPadOS), for text measured before it is
/// drawn (`TextMeasure`).
typealias PlatformFont = TextMeasure.PlatformFont
