import SwiftUI

public extension Tokens {
  /// The notification settings screen (mockup p-notif: IOSNotif, MacNotif, IPadNotif) and its
  /// Channel chip (ButtonLib "Channel chip"), in points unless named otherwise.
  enum Notifications {
    // MARK: cards

    #if os(iOS)
    /// A card's corner radius (a standard card's, as on every screen) and inner padding.
    public static let cardRadius = Radius.card
    public static let cardPadding: CGFloat = 18
    /// The gap between cards, and between the two cards side by side on a wide screen.
    public static let cardGap: CGFloat = 14
    /// A card's tile: side, corner radius, symbol size.
    public static let tile: CGFloat = 44
    public static let tileRadius: CGFloat = 14
    public static let tileSymbol: CGFloat = 22
    /// A card's title.
    public static let titleFont = Font.system(.title3, weight: .bold)
    /// The tile's shadow, the share of its colour.
    public static let tileShadowOpacity = 0.5
    /// A card's count ("12 alerts") and its line under the title.
    public static let countFont = Font.caption
    public static let noteFont = Font.callout
    /// The channels' health line at the top and the footnote at the bottom of the screen.
    public static let healthFont = Font.caption
    public static let footerFont = Font.caption
    /// Least height of a "Choose for each alert ›" row: a touch target.
    public static let disclosureHeight: CGFloat = 44
    #else
    /// The Mac's grouped-pane scale (mockup p-maccards): a standard card's radius, tighter padding.
    public static let cardRadius = Radius.card
    public static let cardPadding: CGFloat = 14
    public static let cardGap: CGFloat = 10
    /// A 28 pt tile with an 8 pt radius and a 14 pt symbol, without a glow under it.
    public static let tile: CGFloat = 28
    public static let tileRadius: CGFloat = 8
    public static let tileSymbol: CGFloat = 14
    /// A card's title: the Mac's title 3, 15 pt semibold.
    public static let titleFont = Font.system(.title3, weight: .semibold)
    public static let tileShadowOpacity = 0.0
    /// The count, 12 pt (callout), and the line under the title, 13 pt (body).
    public static let countFont = Font.callout
    public static let noteFont = Font.body
    /// The health line, 13 pt, and the footnote, 11 pt (subheadline).
    public static let healthFont = Font.body
    public static let footerFont = Font.subheadline
    /// A link row as tall as the Mac's 28 pt controls.
    public static let disclosureHeight: CGFloat = 28
    #endif
    /// The tile's coloured shadow: its blur and drop.
    public static let tileShadowRadius: CGFloat = 12
    public static let tileShadowDrop: CGFloat = 8
    /// The soft glow in a card's top right corner: its diameter, blur, strength, and how far its
    /// centre sits right of and above the corner.
    public static let glow: CGFloat = 260
    public static let glowBlur: CGFloat = 70
    public static let glowOpacity = 0.35
    public static let glowRight: CGFloat = 90
    public static let glowUp: CGFloat = 150

    // MARK: the Urgent card

    #if os(iOS)
    /// A theme's tile in the full list: side, corner radius, symbol size.
    public static let themeTile: CGFloat = 26
    public static let themeTileRadius: CGFloat = 7
    public static let themeSymbol: CGFloat = 14
    /// How far each alert of a theme is indented (under the theme's name).
    public static let itemIndent: CGFloat = 36
    /// The sample notification's corner radius.
    public static let sampleRadius: CGFloat = 20
    #else
    /// The Mac's smaller theme tile, its alerts indented to match, and a 10 pt sample radius.
    public static let themeTile: CGFloat = 20
    public static let themeTileRadius: CGFloat = 6
    public static let themeSymbol: CGFloat = 11
    public static let itemIndent: CGFloat = 28
    public static let sampleRadius: CGFloat = 10
    #endif
    /// The bullet before each alert of a theme.
    public static let bullet: CGFloat = 5
    /// The least width that takes the wide layout: an iPad's Settings sheet and up, never an iPhone.
    public static let wideWidth: CGFloat = 700
    /// Columns of the themes on a wide screen.
    public static let wideThemeColumns = 3
    /// Width of the sample notification on a wide screen, beside the card's words.
    public static let wideSample: CGFloat = 380
    /// The sample notification: corner radius, the red ring's strength, and the two banners
    /// peeking behind it (their height, how far each is drawn in from the sides, how far each
    /// sits above the stack's bottom, and how strongly each shows).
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

    #if os(iOS)
    /// The small chip: width and height.
    public static let chipWidth: CGFloat = 42
    public static let chipHeight: CGFloat = 34
    /// The chip's corner radius.
    public static let chipRadius: CGFloat = 11
    /// The chip's symbol size.
    public static let chipSymbol: CGFloat = 17
    /// The big chip on a group card (all of the card's alerts on one channel): height, corner
    /// radius, and the inner padding beside its symbol and words.
    public static let bigChipHeight: CGFloat = 44
    public static let bigChipRadius: CGFloat = 14
    public static let bigChipPadding: CGFloat = 12
    #else
    /// The Mac's chips: 28 pt tall like its other controls, a 14 pt symbol, an 8 pt radius.
    public static let chipWidth: CGFloat = 36
    public static let chipHeight: CGFloat = 28
    public static let chipRadius: CGFloat = 8
    public static let chipSymbol: CGFloat = 14
    public static let bigChipHeight: CGFloat = 28
    public static let bigChipRadius: CGFloat = 8
    public static let bigChipPadding: CGFloat = 10
    #endif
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
    /// A big chip with some of the card's alerts on: its outline, as a share of the channel's colour.
    public static let bigChipSome = 0.45
  }
}
