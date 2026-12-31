import SwiftUI

extension Shape where Self == RoundedRectangle {
  /// The glass of a floating notice or toast (`Tokens.Radius.notice`).
  public static var notice: RoundedRectangle { RoundedRectangle(cornerRadius: Tokens.Radius.notice, style: .continuous) }
}
