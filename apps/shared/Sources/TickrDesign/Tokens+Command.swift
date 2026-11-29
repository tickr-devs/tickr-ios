import SwiftUI

public extension Tokens {
  /// The bot's command buttons on both apps (`CommandButtonStyle`): the tiers secondary,
  /// destructive and primary, as the design's `cmd` buttons.
  enum Command {
    #if os(iOS)
    /// Least height of a command, in points: a full-width row of a sheet, over a touch target.
    public static let height: CGFloat = 50
    /// Corner radius of a command.
    public static let radius: CGFloat = 14
    /// Command title (16 pt at the default size; follows Dynamic Type).
    public static let title = Font.system(.callout, weight: .semibold)
    /// Space between a command's glyph tile and its title, in points.
    public static let gap: CGFloat = 12
    #else
    /// Least height of a command, in points.
    public static let height: CGFloat = 36
    /// Corner radius of a command.
    public static let radius: CGFloat = 10
    /// Command title (13 pt semibold): the Mac's body text style.
    public static let title = Font.system(.body, weight: .semibold)
    /// Space between a command's glyph tile and its title, in points.
    public static let gap: CGFloat = 8
    #endif
    /// Least height of a compact command (the menu-bar panel), in points.
    public static let compactHeight: CGFloat = 32
    /// A small command in a card's header (the Safety card's Stop bot): least height and glyph
    /// tile side, in points.
    public static let smallHeight: CGFloat = 26
    /// Corner radius of a small command, in points.
    public static let smallRadius: CGFloat = 8
    public static let smallGlyph: CGFloat = 20
    /// The glyph tile before a command's title: side and corner radius, in points.
    public static let glyph: CGFloat = 24
    public static let glyphRadius: CGFloat = 7
    /// Opacity of the primary command's sheen, and of the shade a pressed command darkens by.
    public static let haloOpacity = 0.22
    public static let pressShade = 0.06
    /// Opacity of a disabled command (the design's `:disabled`).
    public static let disabledOpacity = 0.38
    /// The soft shadow under a command: radius and drop, in points, and its opacity.
    public static let shadowRadius: CGFloat = 2
    public static let shadowDrop: CGFloat = 1
    public static let shadowOpacity = 0.08
  }
}
