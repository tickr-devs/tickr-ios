import SwiftUI
import TickrDesign

/// Home's day result without its ring: the label and the figure on one line where both fit, else
/// the figure under its label, whole.
struct DayResultLine<Figure: View>: View {
  let label: LocalizedStringResource
  /// The figure as it ends: hidden, it holds the width while the drawn one counts up to it.
  let text: String
  let figure: Figure

  init(_ label: LocalizedStringResource, text: String, @ViewBuilder figure: () -> Figure) {
    self.label = label
    self.text = text
    self.figure = figure()
  }

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        CardLabel(label)
        whole
      }
      // Too long beside the label (the largest text sizes): under it.
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        CardLabel(label)
        WholeFigure(text, font: Tokens.Typography.metric) { figure }
      }
    }
  }

  private var whole: some View {
    EndSizedFigure(text: text, font: Tokens.Typography.metric, figure: figure)
  }
}

/// A figure that ends at `text`, whole on one line at every text size: at the reader's own
/// size where it fits, else at the largest smaller one that does. A count stands around it
/// (`CountingFigure`).
struct WholeFigure<Figure: View>: View {
  let text: String
  let font: Font
  let figure: Figure

  init(_ text: String, font: Font, @ViewBuilder figure: () -> Figure) {
    self.text = text
    self.font = font
    self.figure = figure()
  }

  var body: some View {
    SizedToFit { EndSizedFigure(text: text, font: font, figure: figure) }
  }
}

/// The figure over its end value, hidden: the width stands still while the drawn one counts.
private struct EndSizedFigure<Figure: View>: View {
  let text: String
  let font: Font
  let figure: Figure

  var body: some View {
    Text(verbatim: text).font(font).hidden()
      .overlay(alignment: .leading) { figure.fixedSize() }
      .fixedSize()
  }
}
