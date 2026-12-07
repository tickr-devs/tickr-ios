import SwiftUI

extension Palette {
  /// The Live Activity's buttons, opaque: `textPrimary` at 16 % over the black card. A
  /// translucent white is drawn unevenly by the Lock Screen on a device (one button bare, the
  /// next faint), so the card uses the colour it would mix to.
  public static let liveButton = Color(light: 0x252527, dark: 0x252527)
  /// The Positions button's count chip, opaque: `textPrimary` at 24 % over `liveButton`.
  public static let liveChip = Color(light: 0x545459, dark: 0x545459)
}
