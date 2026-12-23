import SwiftUI

public extension Tokens {
  /// Sizes of the chart on the whole screen, in points at the default text size.
  enum FullChart {
    /// Width of the side column (quote, position, trades).
    public static let side: CGFloat = 196
    /// The handle that folds the side column: its width, which the chart gives up, and its height.
    public static let handleWidth: CGFloat = 18
    public static let handleHeight: CGFloat = 44
    /// How far the handle's touch target reaches past it on every side.
    public static let handleReach: CGFloat = 12
    /// Least width of a symbol's chip in the day's symbols.
    public static let symbol: CGFloat = 76
  }
}
