import SwiftUI
import TickrKit

// The marks the screens put on what the first-run tour points at (TourHost.swift).

extension EnvironmentValues {
  /// A copy of a screen built out of sight before it is first shown, only so that its first real
  /// showing finds its types ready: its marks tell the tour nothing, and it starts no reads.
  @Entry public var prewarming = false
}

/// Reports where the marked view is on screen to the one `Tour`, until it leaves, and again each
/// time it comes back: a tab or section shown again keeps its views and their frames, so no
/// geometry change reports them, while the copy that leaves takes the target with it.
struct TourTargetMark: ViewModifier {
  let target: TourTarget
  /// One of several views drawing the target together (`tourTarget(_:part:)`).
  let part: Bool
  /// This view among others drawing the same target (each tab's own tab bar).
  @State private var mark = UUID()
  /// Where the view was last drawn, for its next appearance.
  @State private var frame: CGRect?
  /// The scroll view it is drawn in, which scrolls it into view (`tourScroll`).
  @Environment(\.tourScroller) private var scroller
  @Environment(\.prewarming) private var prewarming

  func body(content: Content) -> some View {
    content
      .onGeometryChange(for: CGRect.self) { proxy in
        proxy.frame(in: .global)
      } action: { frame in
        self.frame = frame
        report(frame)
      }
      .onAppear {
        guard let frame else { return }
        report(frame)
      }
      .onDisappear { Container.shared.tour().gone(target, mark: mark) }
      // The scroll's id on a mark behind the view: the view keeps its own identity and id. A part
      // carries none: its target's first row does (`tourScrollID`), the one id a scroll finds.
      .background { if !part { Color.clear.id(target) } }
  }

  private func report(_ frame: CGRect) {
    guard !prewarming else { return }
    Container.shared.tour().report(target, frame: frame, mark: mark, part: part, scroller: scroller)
  }
}

/// The scroll id of a target drawn in parts, on its first row, and where that row is: a screen
/// scrolling to the target moves this row (`tourScrollID(_:)`).
struct TourScrollID: ViewModifier {
  let target: TourTarget
  @State private var mark = UUID()
  @Environment(\.prewarming) private var prewarming

  func body(content: Content) -> some View {
    content
      .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
        guard !prewarming else { return }
        Container.shared.tour().reportAnchor(target, frame: frame, mark: mark)
      }
      .onDisappear { Container.shared.tour().anchorGone(target, mark: mark) }
      // Outermost on the row: a form scrolls to a row's own id, and knows it before it builds
      // the row.
      .id(target)
  }
}

/// Reports the marked screen's room, its frame less its safe area at the sides and bottom, to the
/// one `Tour` until the screen leaves. The top is the frame's own: a large title that folds as
/// the screen scrolls changes the top safe area, and the bar needs only the bottom.
struct TourBarRoom: ViewModifier {
  /// The whole frame, its safe area included (`tourBarRoom(whole:)`).
  let whole: Bool
  /// Where the screen's own bar starts, in the window's coordinates (`tourBarRoom(bottom:)`).
  let bottom: CGFloat?
  @State private var mark = UUID()
  @State private var measured: Measured?
  @Environment(\.prewarming) private var prewarming

  func body(content: Content) -> some View {
    content
      .onGeometryChange(for: Measured.self) { proxy in
        Measured(frame: proxy.frame(in: .global), insets: proxy.safeAreaInsets)
      } action: { measured in
        self.measured = measured
        report(moved: true)
      }
      .onChange(of: bottom) { report(moved: true) }
      .onAppear { report(moved: false) }
      .onDisappear { Container.shared.tour().roomGone(mark: mark) }
  }

  private func report(moved: Bool) {
    guard !prewarming, let measured else { return }
    Container.shared.tour().reportRoom(Self.room(measured, whole: whole, bottom: bottom), mark: mark, moved: moved)
  }

  /// The room in `measured`: the whole frame (`whole`); else the frame less its side safe area,
  /// down to `bottom` where the screen's bar reports it, or less its bottom safe area where not.
  /// A frame laid out above a bar already ends at its top, and its bottom safe area is still the
  /// bar's: the bar's own top is the only bottom that holds for both.
  static func room(_ measured: Measured, whole: Bool, bottom: CGFloat?) -> CGRect {
    let frame = measured.frame
    if whole { return frame }
    let insets = measured.insets
    let end = bottom.map { min($0, frame.maxY) } ?? frame.maxY - insets.bottom
    return CGRect(x: frame.minX + insets.leading, y: frame.minY,
      width: frame.width - insets.leading - insets.trailing, height: max(end - frame.minY, 0))
  }

  /// A screen's frame and its safe area, in the window's coordinates.
  struct Measured: Equatable {
    let frame: CGRect
    let insets: EdgeInsets
  }
}

/// `tourTarget(_:)` when there is a target.
struct TourMarkIf: ViewModifier {
  let target: TourTarget?

  func body(content: Content) -> some View {
    if let target { content.tourTarget(target) } else { content }
  }
}
