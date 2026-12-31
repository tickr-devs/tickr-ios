import SwiftUI
import TickrKit

/// One cell of a grid of choices (the chart types, the chart tools): its drawing over its name, on
/// the selection fill with an info edge while chosen. At accessibility text sizes a row, the
/// drawing beside the name, which wraps whole.
public struct ChoiceCell<Drawing: View>: View {
  let title: LocalizedStringResource
  let chosen: Bool
  let action: @MainActor () -> Void
  let drawing: Drawing
  @Environment(\.dynamicTypeSize) private var typeSize

  public init(
    _ title: LocalizedStringResource, chosen: Bool = false, action: @escaping @MainActor () -> Void,
    @ViewBuilder drawing: () -> Drawing
  ) {
    self.title = title
    self.chosen = chosen
    self.action = action
    self.drawing = drawing()
  }

  public var body: some View {
    let row = typeSize.isAccessibilitySize
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
    let layout = row
      ? AnyLayout(HStackLayout(spacing: Tokens.Space.s))
      : AnyLayout(VStackLayout(spacing: Tokens.Space.xs))
    return Button(action: action) {
      layout {
        drawing
          .foregroundStyle(Palette.textSecondary)
        Text(title)
          .font(Tokens.Typography.caption.weight(.semibold))
          .foregroundStyle(chosen ? Palette.textPrimary : Palette.textTertiary)
          .multilineTextAlignment(row ? .leading : .center)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: row ? .infinity : nil, alignment: .leading)
      }
      .padding(.vertical, Tokens.Space.s)
      .padding(.horizontal, row ? Tokens.Space.s : Tokens.Space.xxs)
      // As tall as its row (`ChoiceGrid`).
      .frame(maxWidth: .infinity, minHeight: Tokens.Size.touchTarget, maxHeight: .infinity)
      .background(chosen ? Palette.selection : .clear, in: shape)
      .overlay(shape.strokeBorder(chosen ? Palette.info : Palette.separator, lineWidth: Tokens.Stroke.thin))
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }
}

/// An SF Symbol as a cell's drawing: every symbol takes the same height, so cells side by side are
/// equally tall.
public struct ChoiceSymbol: View {
  let image: Image
  @ScaledMetric(relativeTo: .title3) private var height = Tokens.Size.choiceSymbol

  public init(_ image: Image) { self.image = image }

  public var body: some View {
    image
      .font(Tokens.Typography.headerSymbol)
      .frame(height: height)
  }
}
