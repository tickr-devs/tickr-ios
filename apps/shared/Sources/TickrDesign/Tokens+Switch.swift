import SwiftUI

public extension Tokens {
  /// The on/off switch (`DesignSwitchStyle`), as the boards' `.sw`, in points. On iPhone and iPad
  /// the native switch's size (51 × 31) with a touch target of at least 44 × 44 (Apple HIG); on
  /// the Mac the compact size, close to AppKit's switch, where a pointer needs no larger target.
  enum Switch {
    #if os(iOS)
    /// Track width and height.
    public static let width: CGFloat = 51
    public static let height: CGFloat = 31
    /// The knob's diameter, and its gap to the track's edge.
    public static let knob: CGFloat = 27
    public static let inset: CGFloat = 2
    /// The least width and height that answers a touch, around the track.
    public static let target: CGFloat = 44
    /// The gap between rows of switches: none, since each row is already a full touch target tall.
    public static let rowGap: CGFloat = 0
    #else
    /// Track width and height.
    public static let width: CGFloat = 34
    public static let height: CGFloat = 20
    /// The knob's diameter, and its gap to the track's edge.
    public static let knob: CGFloat = 16
    public static let inset: CGFloat = 2
    /// The least width and height that answers a click: the track itself.
    public static let target: CGFloat = 20
    /// The gap between rows of switches.
    public static let rowGap: CGFloat = Tokens.Space.s
    #endif
  }
}
