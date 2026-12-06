import SwiftUI

// The first-run tour's colours (TourHost.swift, TourControls.swift).

public extension Palette {
  /// The tour's tip and its arrow: the card in light mode; in dark mode raised well above the
  /// cards, which the dim around the lit target leaves nearly as dark as the tip would be.
  static let tourTip = Color(light: 0xFFFFFF, dark: 0x222B52)
  /// The tour tip's border: the strong line in light mode, a brighter one in dark mode.
  static let tourTipBorder = Color(light: 0xCFD7E8, dark: 0x45528A)
  /// The tour's dim around the lit target: deep navy in light mode; black in dark mode, where
  /// navy over the dark screens hardly darkens them.
  static let tourScrim = Color(light: 0x080C1E, dark: 0x000000)
}
