import Foundation
import Testing
@testable import TickrDesign
import TickrKit

/// Every text and its fill on a tinted button keeps WCAG AA (4.5:1 for normal text) in both
/// appearances, computed from the palette's own values. A tint is blended over its surface first, as
/// the screen shows it.
@Suite struct PaletteContrastTests {
  /// WCAG AA, normal text.
  static let minimum = 4.5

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

  /// The words of every tinted button (`ButtonFace`) on its fill: at rest, then under the pointer,
  /// pressed and under a running hold, where the words move towards the primary text.
  static func pairs(_ appearance: Appearance) -> [(String, text: RGB, fill: RGB)] {
    let surface = RGB(Swatch.surface, appearance)
    let primary = RGB(Swatch.textPrimary, appearance)
    let buttons = Tokens.Buttons.self
    let tones: [(Tone, Swatch)] = [(.accent, .accent), (.warning, .warning), (.loss, .loss), (.highlight, .highlight)]
    return tones.flatMap { tone, fill in
      let color = RGB(fill, appearance)
      let text = RGB(tone.textSwatch, appearance)
      let deep = primary.over(text, opacity: buttons.deepInk)
      let rest = color.over(surface, opacity: buttons.tint)
      let pressed = color.over(surface, opacity: buttons.tintPressed)
      return [
        ("\(tone) at rest", text, rest),
        ("\(tone) under the pointer", deep, color.over(surface, opacity: buttons.tintHover)),
        ("\(tone) pressed", deep, pressed),
        ("\(tone) held", deep, color.over(pressed, opacity: buttons.holdFill)),
        ("\(tone) not reached by the hold", deep, pressed),
      ]
    }
  }

  @Test(arguments: Appearance.allCases)
  func buttonWordsPassAA(_ appearance: Appearance) {
    for (name, text, fill) in Self.pairs(appearance) {
      let ratio = Self.ratio(text, fill)
      #expect(ratio >= Self.minimum, "\(appearance.rawValue) \(name): \(ratio)")
    }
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
