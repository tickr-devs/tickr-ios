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
      sized(Tokens.Typography.headlineMonoBold)
      sized(Tokens.Typography.subheadlineMonoBold)
      sized(Tokens.Typography.footnoteMonoBold)
      sized(Tokens.Typography.annotationBold)
      // One text size down at a time, so a long amount at the largest text is no smaller than it must be.
      sized(Tokens.Typography.annotationBold).dynamicTypeSize(...DynamicTypeSize.accessibility4)
      sized(Tokens.Typography.annotationBold).dynamicTypeSize(...DynamicTypeSize.accessibility3)
      sized(Tokens.Typography.annotationBold).dynamicTypeSize(...DynamicTypeSize.accessibility2)
      sized(Tokens.Typography.annotationBold).dynamicTypeSize(...RingFigureLimit.smallest)
    }
  }

  private func sized(_ font: Font) -> some View {
    // Over the hidden end value, never beside it: a longer amount still counting down to it would
    // hold the smaller size until it got there.
    Text(verbatim: text).font(font).hidden()
      .overlay { figure(font).fixedSize() }
      .fixedSize()
  }
}

/// Kept outside the generic type, which cannot hold statics.
public enum RingFigureLimit {
  /// The figure's room as a share of the ring's opening, so the ring keeps clear space on both
  /// sides of it: the opening is narrower above and below its middle, where the figure's corners are.
  static let clearShare: CGFloat = 0.86

  /// The widest figure in a ring of `side` points whose line is `line` points wide.
  public static func width(side: CGFloat, line: CGFloat) -> CGFloat {
    max(side - line - line, 0) * clearShare
  }

  /// The largest text size of a figure that fits at no font of its own size.
  static let smallest = DynamicTypeSize.accessibility1
}
