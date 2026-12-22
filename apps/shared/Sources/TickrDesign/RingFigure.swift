import SwiftUI

/// A figure inside a ring at the largest size it is whole at: the ring's own font, and a smaller
/// one only where the figure is wider than the ring's opening. An amount that ran past the ring
/// lost its minus at the largest text sizes, and a loss read as a gain. The size is that of
/// `text`, the figure as it ends, so a figure that counts up never changes its size on the way.
public struct RingFigure<Figure: View>: View {
  let text: String
  let figure: (Font) -> Figure

  public init(_ text: String, @ViewBuilder figure: @escaping (Font) -> Figure) {
    self.text = text
    self.figure = figure
  }

  public var body: some View {
    ViewThatFits(in: .horizontal) {
      sized(Tokens.Typography.ringFigure)
      sized(Tokens.Typography.title3MonoBold)
      sized(Tokens.Typography.subheadlineMonoBold)
      sized(Tokens.Typography.annotationBold)
      sized(Tokens.Typography.annotationBold).dynamicTypeSize(...RingFigureLimit.smallest)
    }
  }

  private func sized(_ font: Font) -> some View {
    ZStack {
      Text(verbatim: text).font(font).hidden()
      figure(font)
    }
    .fixedSize()
  }
}

/// Kept outside the generic type, which cannot hold statics.
enum RingFigureLimit {
  /// The largest text size of a figure that fits at no font of its own size.
  static let smallest = DynamicTypeSize.accessibility1
}
