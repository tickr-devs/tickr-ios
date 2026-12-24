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
        SizedToFit { whole }
      }
    }
  }

  private var whole: some View {
    Text(verbatim: text).font(Tokens.Typography.metric).hidden()
      .overlay(alignment: .leading) { figure.fixedSize() }
      .fixedSize()
  }
}
