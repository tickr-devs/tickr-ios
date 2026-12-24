import SwiftUI

/// The account's first letter in a round tinted tile: at the sidebar's foot, in the Settings list
/// or menu and on the account's page. An amber dot on it says the account needs a decision.
public struct AccountAvatar: View {
  /// SF Symbol shown when the account's email is not known.
  private static let personSymbol = "person.fill"
  /// Side of the amber dot and the width of the ring that parts it from the tile, in points.
  private static let dot: CGFloat = 9
  private static let dotRing: CGFloat = 2

  /// The signed-in email; nil when it is not known or nobody is signed in.
  let email: String?
  let side: CGFloat
  let needsYou: Bool

  public init(email: String?, side: CGFloat, needsYou: Bool = false) {
    self.email = email
    self.side = side
    self.needsYou = needsYou
  }

  public var body: some View {
    Group {
      if let letter = email?.first {
        Text(verbatim: String(letter).uppercased())
      } else {
        Image(systemName: Self.personSymbol)
      }
    }
    .font(Tokens.Typography.avatar(side: side))
    .foregroundStyle(Palette.accentText)
    .frame(width: side, height: side)
    .background(Palette.accent.opacity(Tokens.Opacity.glow), in: Circle())
    .overlay(Circle().strokeBorder(Palette.accent.opacity(Tokens.Opacity.faint), lineWidth: Tokens.Stroke.thin))
    .overlay(alignment: .topTrailing) {
      if needsYou {
        Circle().fill(Palette.warning)
          .frame(width: Self.dot, height: Self.dot)
          .padding(Self.dotRing)
          .background(Palette.surface, in: Circle())
          .offset(x: Self.dotRing, y: -Self.dotRing)
      }
    }
    .accessibilityHidden(true)
  }
}
