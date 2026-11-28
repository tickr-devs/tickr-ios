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
    public static let target: CGFloat = Tokens.Size.touchTarget
    /// The gap between rows of switches: none, since each row is already a full touch target tall.
    public static let rowGap: CGFloat = 0
    /// Above and below a row's label, so two-line labels in neighbouring rows keep a gap.
    public static let labelPad: CGFloat = Tokens.Space.xs
    /// Above a group's heading in a grid of switches (with no row gap to add to it).
    public static let groupGap: CGFloat = Tokens.Space.m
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
    /// Above and below a row's label: the row gap already parts the rows.
    public static let labelPad: CGFloat = 0
    /// Above a group's heading in a grid of switches, on top of the row gap.
    public static let groupGap: CGFloat = Tokens.Space.xs
    #endif
  }
}
