import SwiftUI

public extension Tokens {
  /// The "Trading rules" screens (mockup PRules), in points.
  enum Rules {
    /// Width of a rule's sheet and of the put-back sheet on the Mac; on the iPhone and the iPad the
    /// system sets a sheet's width.
    public static let macSheet: CGFloat = 400
    /// The rule's figure between − and +.
    public static let figure = Typography.hero
    /// A row's present value at its trailing end.
    public static let value = Typography.bodyMono.weight(.semibold)
  }
}
