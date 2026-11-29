import SwiftUI

public extension Tokens {
  /// The notification settings screen (mockup p-notif: IOSNotif, MacNotif, IPadNotif) and its
  /// Channel chip (ButtonLib "Channel chip"), in points unless named otherwise.
  enum Notifications {
    // MARK: cards

    /// A card's corner radius and inner padding.
    public static let cardRadius: CGFloat = 28
    public static let cardPadding: CGFloat = 18
    /// The gap between cards, and between the two cards side by side on a wide screen.
    public static let cardGap: CGFloat = 14
    /// A card's tile: side, corner radius, symbol size, and its coloured shadow's blur and drop.
    public static let tile: CGFloat = 44
    public static let tileRadius: CGFloat = 14
    public static let tileSymbol: CGFloat = 22
    public static let tileShadowRadius: CGFloat = 12
    public static let tileShadowDrop: CGFloat = 8
    /// A card's title.
    public static let titleFont = Font.system(.title3, weight: .bold)
    /// The tile's shadow, the share of its colour.
    public static let tileShadowOpacity = 0.5
    /// The soft glow in a card's top right corner: its diameter, blur, strength, and how far its
    /// centre sits right of and above the corner.
    public static let glow: CGFloat = 260
    public static let glowBlur: CGFloat = 70
    public static let glowOpacity = 0.35
    public static let glowRight: CGFloat = 90
    public static let glowUp: CGFloat = 150

    // MARK: the Urgent card

    /// A theme's tile in the full list: side, corner radius, symbol size.
    public static let themeTile: CGFloat = 26
    public static let themeTileRadius: CGFloat = 7
    public static let themeSymbol: CGFloat = 14
    /// The bullet before each alert of a theme, and how far the alert is indented.
    public static let bullet: CGFloat = 5
    public static let itemIndent: CGFloat = 36
    /// The least width that takes the wide layout: an iPad's Settings sheet and up, never an iPhone.
    public static let wideWidth: CGFloat = 700
    /// Columns of the themes on a wide screen.
    public static let wideThemeColumns = 3
    /// Width of the sample notification on a wide screen, beside the card's words.
    public static let wideSample: CGFloat = 380
    /// The sample notification: corner radius, the red ring's strength, and the two banners
    /// peeking behind it (their height, how far each is drawn in from the sides, how far each
    /// sits above the stack's bottom, and how strongly each shows).
    public static let sampleRadius: CGFloat = 20
    /// The wordmark's height in the sample's header.
    public static let sampleWordmark: CGFloat = 14
    public static let sampleRing = 0.35
    public static let peekHeight: CGFloat = 40
    public static let peekInsetNear: CGFloat = 10
    public static let peekInsetFar: CGFloat = 22
    public static let peekLiftNear: CGFloat = 8
    public static let peekShadeNear = 0.8
    public static let peekShadeFar = 0.55
    /// Room under the sample for the peeking banners.
    public static let peekRoom: CGFloat = 16
    /// The disclosure chevron's turn when open, in degrees.
    public static let chevronTurn: Double = 90

    // MARK: Channel chip

    /// The small chip: width and height.
    public static let chipWidth: CGFloat = 42
    public static let chipHeight: CGFloat = 34
    /// The chip's corner radius.
    public static let chipRadius: CGFloat = 11
    /// The chip's symbol size.
    public static let chipSymbol: CGFloat = 17
    /// An on chip's fill and stroke, as shares of the channel's colour.
    public static let chipFill = 0.2
    public static let chipStroke = 0.75
    /// The on chip's check badge: diameter, check size, and how far it sticks out of the corner.
    public static let badge: CGFloat = 16
    public static let badgeCheck: CGFloat = 9
    public static let badgeOut: CGFloat = 5
    /// The chip's symbol and its badge's check.
    public static let chipFont = Font.system(size: chipSymbol, weight: .semibold)
    public static let badgeFont = Font.system(size: badgeCheck, weight: .heavy)
    /// A card's and a theme's tile symbols.
    public static let tileFont = Font.system(size: tileSymbol, weight: .semibold)
    public static let themeFont = Font.system(size: themeSymbol, weight: .semibold)
    /// How much a chip shrinks while pressed.
    public static let chipPressed: CGFloat = 0.94
    /// The big chip on a group card (all of the card's alerts on one channel): height, corner
    /// radius, and the inner padding beside its symbol and words.
    public static let bigChipHeight: CGFloat = 44
    public static let bigChipRadius: CGFloat = 14
    public static let bigChipPadding: CGFloat = 12
    /// A big chip with some of the card's alerts on: its outline, as a share of the channel's colour.
    public static let bigChipSome = 0.45
  }
}
