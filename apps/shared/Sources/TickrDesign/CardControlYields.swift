import SwiftUI

/// Marks a card header's control that goes under the title rather than squeeze it
/// (`CardHeaderLayout`).
public struct CardControlYields: LayoutValueKey {
  public static let defaultValue = false
}

extension View {
  /// This view, as a card header's control, goes under the title whenever it does not fit whole
  /// beside it (`CardHeaderLayout`).
  public func cardControlYields() -> some View {
    layoutValue(key: CardControlYields.self, value: true)
  }
}
