import Foundation
import Testing
@testable import TickrDesign
import TickrKit

/// Every text and its fill on a glass button keeps WCAG AA (4.5:1 for normal text) in both
/// appearances, computed from the palette's own values. The layers are blended over the surface
/// first, as the screen shows them.
@Suite struct PaletteContrastTests {
  /// WCAG AA, normal text.
  static let minimum = 4.5
  /// WCAG 1.4.11, a graphic such as a symbol.
  static let graphicMinimum = 3.0

  enum Appearance: String, CaseIterable {
    case light, dark
  }

  /// A colour as sRGB components from 0 to 1.
  struct RGB {
    let red: Double
    let green: Double
    let blue: Double

    init(_ swatch: Swatch, _ appearance: Appearance) {
      let value = appearance == .light ? swatch.light : swatch.dark
      red = Double((value >> 16) & 0xFF) / 255
      green = Double((value >> 8) & 0xFF) / 255
      blue = Double(value & 0xFF) / 255
    }

    init(red: Double, green: Double, blue: Double) {
      self.red = red
      self.green = green
      self.blue = blue
    }

    /// This colour at `opacity` over `below`.
    func over(_ below: RGB, opacity: Double) -> RGB {
      RGB(red: red * opacity + below.red * (1 - opacity), green: green * opacity + below.green * (1 - opacity),
        blue: blue * opacity + below.blue * (1 - opacity))
    }

    /// WCAG relative luminance.
    var luminance: Double {
      func linear(_ channel: Double) -> Double {
        channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
      }
      return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
  }

  /// WCAG contrast ratio of two colours.
  static func ratio(_ first: RGB, _ second: RGB) -> Double {
    let lighter = max(first.luminance, second.luminance)
    let darker = min(first.luminance, second.luminance)
    return (lighter + 0.05) / (darker + 0.05)
  }

  /// The words of a glass button (`ButtonFace`) on its fill: the title, the second line (at rest,
  /// off, a refusal) and both under a running hold, where they take the primary text's colour.
  static func pairs(_ appearance: Appearance) -> [(String, text: RGB, fill: RGB)] {
    let buttons = Tokens.Buttons.self
    let primary = RGB(Swatch.textPrimary, appearance)
    let white = RGB(red: 1, green: 1, blue: 1)
    let rest = white.over(RGB(Swatch.surface, appearance), opacity: appearance == .dark ? buttons.glassDark : 0)
    let hovered = primary.over(rest, opacity: buttons.hoverShade)
    let pressed = primary.over(rest, opacity: buttons.pressedShade)
    let words = [("at rest", rest), ("under the pointer", hovered)].flatMap { name, fill in
      [
        ("title \(name)", primary, fill),
        ("second line \(name)", RGB(Swatch.textTertiary, appearance), fill),
        ("refusal \(name)", RGB(Swatch.warningText, appearance), fill),
      ]
    }
    let tones: [Tone] = [.neutral, .accent, .profit, .loss, .warning, .info, .highlight]
    return words + [("title pressed", primary, pressed)] + tones.map { tone in
      ("\(tone) held", primary, RGB(tone.tileSwatch, appearance).over(pressed, opacity: buttons.holdFill))
    }
  }

  @Test(arguments: Appearance.allCases)
  func buttonWordsPassAA(_ appearance: Appearance) {
    for (name, text, fill) in Self.pairs(appearance) {
      let ratio = Self.ratio(text, fill)
      #expect(ratio >= Self.minimum, "\(appearance.rawValue) \(name): \(ratio)")
    }
  }

  /// A button's symbol on its tile, whose top is lightened, in every tone, and on the grey tile of a
  /// switched-off one.
  @Test(arguments: Appearance.allCases)
  func tileSymbolsPassAsGraphics(_ appearance: Appearance) {
    let buttons = Tokens.Buttons.self
    let white = RGB(red: 1, green: 1, blue: 1)
    let surface = RGB(Swatch.surface, appearance)
    var pairs = Tone.allCases.flatMap { tone in
      let tile = RGB(tone.tileSwatch, appearance)
      let glyph = tone == .warning ? RGB(Swatch.onTileWarning, appearance) : white
      return [("\(tone) tile", glyph, tile), ("\(tone) tile's top", glyph, white.over(tile, opacity: buttons.tileLight))]
    }
    pairs.append(("switched-off tile", surface,
      RGB(Swatch.textTertiary, appearance).over(surface, opacity: buttons.tileOff)))
    for (name, glyph, fill) in pairs {
      let ratio = Self.ratio(glyph, fill)
      #expect(ratio >= Self.graphicMinimum, "\(appearance.rawValue) \(name): \(ratio)")
    }
  }

  /// The live activity's alarm: words and a symbol on the solid red.
  @Test(arguments: Appearance.allCases)
  func solidRedPassesAA(_ appearance: Appearance) {
    let ratio = Self.ratio(RGB(Swatch.onLoss, appearance), RGB(Swatch.lossFill, appearance))
    #expect(ratio >= Self.minimum, "\(appearance.rawValue): \(ratio)")
  }

  /// Every tone's text colour and every verdict's colour is a text role: 4.5:1 on `surface`.
  @Test(arguments: Appearance.allCases)
  func meaningTextsPassAA(_ appearance: Appearance) {
    let surface = RGB(Swatch.surface, appearance)
    let texts: [(String, Swatch)] = Tone.allCases.map { ("tone \($0)", $0.textSwatch) }
      + [("cyan", Swatch.cyanText), ("orange", .orangeText), ("lime", .limeText)]
      + [Verdict.enter, .hold, .watch, .ignore, .exit].map { ("verdict \($0.rawValue)", $0.textSwatch) }
    for (name, swatch) in texts {
      let ratio = Self.ratio(RGB(swatch, appearance), surface)
      #expect(ratio >= Self.minimum, "\(appearance.rawValue) \(name): \(ratio)")
    }
  }

  /// A selected row reads as one beside a row under the pointer, and its plain text stays readable.
  @Test(arguments: Appearance.allCases)
  func selectedRowStandsOut(_ appearance: Appearance) {
    #expect(Tokens.Opacity.selectedRow >= Tokens.Opacity.wash * 2)
    let surface = RGB(Swatch.surface, appearance)
    let selected = RGB(Swatch.info, appearance).over(surface, opacity: Tokens.Opacity.selectedRow)
    #expect(Self.ratio(RGB(Swatch.textPrimary, appearance), selected) >= Self.minimum)
  }

  /// Why a fill is never text: `info` itself is below 4.5:1 on `surface` in light mode.
  @Test func infoFillIsNotText() {
    #expect(Self.ratio(RGB(Swatch.info, .light), RGB(Swatch.surface, .light)) < Self.minimum)
  }

  /// The ratio itself: white on black is 21:1, and the old dark fill (#F87171) failed.
  @Test func ratioMatchesWCAG() {
    let white = RGB(red: 1, green: 1, blue: 1)
    let black = RGB(red: 0, green: 0, blue: 0)
    #expect(abs(Self.ratio(white, black) - 21) < 0.001)
    let oldDarkFill = RGB(Swatch(light: 0xF87171, dark: 0xF87171), .dark)
    #expect(Self.ratio(white, oldDarkFill) < Self.minimum)
  }
}
