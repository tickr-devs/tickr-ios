import SwiftUI
import TickrKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// A row coming into a card or leaving it: the card's height, the row and the rows and cards
/// below move together on `Tokens.Motion.standard` (mockup p-cardmotion, variant A), instead of the
/// card jumping to its new height. Only a change of rows moves anything: a read that changes
/// values inside the same rows shows at once, as does a first read (loading) and a switch of day,
/// which replace the whole document. With Reduce Motion everything changes at once.
@MainActor
public enum RowMotion {
  /// Shows a new read of a listed document (`change` assigns it) with the rows' motion when it
  /// came or lost a row against `old`, the document shown until now.
  public static func show(_ new: (any ListedRows)?, over old: (any ListedRows)?, _ change: () -> Void) {
    guard let old, let new, old.rowKeys != new.rowKeys else {
      change()
      return
    }
    run(change)
  }

  /// Runs `change` under the rows' motion, or as is with Reduce Motion: a row's measured height
  /// arriving after the row (`CappedList`), so the card follows it instead of jumping.
  public static func run(_ change: () -> Void) {
    guard !reducesMotion else {
      change()
      return
    }
    withAnimation(Tokens.Motion.standard, change)
  }

  /// Keeps a row's measured `height` (lists that size themselves by their rows' heights): the
  /// first height of a row that came into a list already `settled` arrives with the rows'
  /// motion, so the card follows the row instead of jumping once it is measured; any other height
  /// (the list's first layout, a row re-wrapping its text) is kept at once.
  public static func measured<ID: Hashable>(
    _ height: CGFloat, of id: ID, in heights: Binding<[ID: CGFloat]>, settled: Bool
  ) {
    guard settled, heights.wrappedValue[id] == nil else {
      heights.wrappedValue[id] = height
      return
    }
    run { heights.wrappedValue[id] = height }
  }

  /// The system's Reduce Motion, read where no view environment is at hand (the app models).
  static var reducesMotion: Bool {
    #if os(macOS)
    NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    #else
    UIAccessibility.isReduceMotionEnabled
    #endif
  }
}
