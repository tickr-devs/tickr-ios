import SwiftUI
import TickrKit

public extension ChartKind {
  /// Its drawing in the chart-type choice and on the button that opens it.
  var glyph: DesignGlyph {
    switch self {
    case .line: .line
    case .area: .area
    case .baseline: .baseline
    case .candles: .candles
    case .hollowCandles: .hollowCandles
    case .heikinAshi: .heikinAshi
    case .bars: .ohlcBars
    case .coloredBars: .coloredBars
    }
  }
}

/// The chart-type choice (the design's sheet "Chart type"): a title with a round X, then the
/// eight types in a grid of `ChartKindLook.columns` cells, each its drawing over its name, the
/// chosen one on the selection fill with an info edge. A tap chooses a type and closes. Presented
/// with `chartKindSheet(isPresented:selection:)`: a bottom sheet on the iPhone, a popover from
/// its button on the iPad and the Mac, never a system menu (p-nomenus).
public struct ChartKindSheet: View {
  let selected: ChartKind
  let popover: Bool
  let close: @MainActor () -> Void
  let choose: @MainActor (ChartKind) -> Void
  @Environment(\.dynamicTypeSize) private var typeSize
  /// A type's drawing grows with the text of its name.
  @ScaledMetric(relativeTo: .caption) private var glyphSide = ChartKindLook.glyphSide

  public init(
    selected: ChartKind, popover: Bool, close: @escaping @MainActor () -> Void,
    choose: @escaping @MainActor (ChartKind) -> Void
  ) {
    self.selected = selected
    self.popover = popover
    self.close = close
    self.choose = choose
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      ChoiceHeader(title: ChartKindWords.title, close: close)
      ScrollView {
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), spacing: Tokens.Space.s), count: columns),
          spacing: Tokens.Space.s
        ) {
          ForEach(ChartKind.allCases, id: \.self) { kind in
            cell(kind)
          }
        }
        .padding(.bottom, Tokens.Space.l)
      }
      .scrollBounceBehavior(.basedOnSize)
      // Tells the fitted sheet its content's height (`sheetFitsContent`).
      .scrollEdgeHints()
      // The chevron's strip on the panel's surface.
      .scrollStripFill(Palette.surface)
    }
    .padding([.horizontal, .top], Tokens.Space.l)
    .frame(width: popover ? Tokens.Size.popover : nil)
    .frame(maxHeight: popover ? ChoiceLook.popoverHeight : nil)
    .background(Palette.surface)
    .accessibilityElement(children: .contain)
  }

  /// Cells across: the design's grid, or one per row at accessibility text sizes, where four
  /// across would break the names inside words.
  private var columns: Int {
    typeSize.isAccessibilitySize ? 1 : ChartKindLook.columns
  }

  /// One type: its drawing over its name; at accessibility text sizes a row, the drawing
  /// beside the name, which wraps whole.
  private func cell(_ kind: ChartKind) -> some View {
    let chosen = kind == selected
    let row = typeSize.isAccessibilitySize
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
    let layout = row
      ? AnyLayout(HStackLayout(spacing: Tokens.Space.s))
      : AnyLayout(VStackLayout(spacing: Tokens.Space.xs))
    return Button {
      choose(kind)
    } label: {
      layout {
        DesignGlyphView(kind.glyph, side: glyphSide)
          .foregroundStyle(Palette.textSecondary)
        Text(kind.title)
          .font(Tokens.Typography.caption.weight(.semibold))
          .foregroundStyle(chosen ? Palette.textPrimary : Palette.textTertiary)
          .multilineTextAlignment(row ? .leading : .center)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: row ? .infinity : nil, alignment: .leading)
      }
      .padding(.vertical, Tokens.Space.s)
      .padding(.horizontal, row ? Tokens.Space.s : Tokens.Space.xxs)
      .frame(maxWidth: .infinity, minHeight: Tokens.Size.touchTarget)
      .background(chosen ? Palette.selection : .clear, in: shape)
      .overlay(shape.strokeBorder(chosen ? Palette.info : Palette.separator, lineWidth: Tokens.Stroke.thin))
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }
}

/// Sizes of the chart-type choice.
enum ChartKindLook {
  /// Cells across, as the design's grid.
  static let columns = 4
  /// Side of a type's drawing, in points.
  static let glyphSide: CGFloat = 24
}

public extension View {
  /// Opens the chart-type choice from this view (its button) while `isPresented`: a bottom sheet
  /// on the iPhone, a popover on the iPad and the Mac (`ChartKindSheet`).
  func chartKindSheet(isPresented: Binding<Bool>, selection: Binding<ChartKind>) -> some View {
    modifier(ChoicePresentation(isPresented: isPresented, height: .fitted) { popover in
      ChartKindSheet(selected: selection.wrappedValue, popover: popover) {
        isPresented.wrappedValue = false
      } choose: { kind in
        isPresented.wrappedValue = false
        selection.wrappedValue = kind
      }
    })
  }
}
