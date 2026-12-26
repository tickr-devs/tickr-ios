import SwiftUI
import TickrKit

/// The controls of the drawing tool, in the place of the chart's period row: the kinds of drawing,
/// or the selected drawing's colours and Delete, then Undo and Done. A wide screen shows every kind,
/// a narrow one the chosen one, which opens the list.
public struct DrawingBar: View {
  @Binding var board: DrawingBoard
  let wide: Bool
  let done: @MainActor () -> Void
  @State private var choosing = false
  @Environment(\.dynamicTypeSize) private var typeSize

  public init(board: Binding<DrawingBoard>, wide: Bool, done: @escaping @MainActor () -> Void) {
    _board = board
    self.wide = wide
    self.done = done
  }

  public var body: some View {
    // One line while everything fits whole; at large text the end buttons take a line of their own.
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.xs) {
        leading(wraps: false)
        Spacer(minLength: .zero)
        HStack(spacing: Tokens.Space.xs) { endButtons }
          .fixedSize()
      }
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        leading(wraps: true)
        ChipFlow(spacing: Tokens.Space.xs) { endButtons }
      }
    }
    .sensoryFeedback(.selection, trigger: board.selection)
  }

  /// The kinds or the colours; on a line of their own a long kind's name `wraps` at large text.
  @ViewBuilder private func leading(wraps: Bool) -> some View {
    if let selected = board.selected {
      HStack(spacing: Tokens.Drawing.inkGap) {
        ForEach(ChartDrawing.Ink.allCases, id: \.self) { ink in inkButton(ink, chosen: ink == selected.ink) }
      }
      .fixedSize()
    } else if wide {
      HStack(spacing: Tokens.Space.xs) {
        ForEach(ChartDrawing.Kind.allCases, id: \.self) { kind in
          icon(kind.symbol, kind.title, tone: board.tool == kind ? .info : .neutral) { board.choose(kind) }
            .accessibilityAddTraits(board.tool == kind ? .isSelected : [])
        }
      }
      .fixedSize()
    } else {
      kindChip.fixedSize(horizontal: !wraps, vertical: true)
    }
  }

  private var kindChip: some View {
    Button { choosing = true } label: {
      if let tool = board.tool {
        Label { Text(tool.title) } icon: { Image(systemName: tool.symbol) }
          .labelStyle(ControlLabelStyle())
      } else {
        Text(DrawingWords.choose)
      }
    }
    .buttonStyle(.chip(selected: board.tool != nil))
    .choicePanel(isPresented: $choosing) { popover in
      ChoicePanel(title: DrawingWords.choose, popover: popover) { choosing = false } content: {
        LazyVGrid(columns: columns, spacing: Tokens.Space.s) {
          ForEach(ChartDrawing.Kind.allCases, id: \.self) { kind in
            ChoiceCell(kind.title, chosen: board.tool == kind) {
              choosing = false
              board.choose(kind)
            } drawing: {
              ChoiceSymbol(Image(systemName: kind.symbol))
            }
          }
        }
      }
    }
  }

  /// The kinds' grid, or one per row at accessibility text sizes, where the names need the width.
  private var columns: [GridItem] {
    Array(repeating: GridItem(.flexible(), spacing: Tokens.Space.s),
      count: typeSize.isAccessibilitySize ? 1 : Tokens.Drawing.kindColumns)
  }

  @ViewBuilder private var endButtons: some View {
    if board.selected != nil {
      icon(DrawingSymbols.delete, DrawingWords.delete) { board.deleteSelected() }
        .keyboardShortcut(.delete, modifiers: [])
    } else {
      icon(board.hidden ? DrawingSymbols.hidden : DrawingSymbols.shown,
        board.hidden ? DrawingWords.show : DrawingWords.hide) { board.toggleHidden() }
        .disabled(board.isEmpty)
      icon(DrawingSymbols.delete, DrawingWords.deleteAll) { board.deleteAll() }
        .disabled(board.isEmpty)
    }
    icon(DrawingSymbols.undo, DrawingWords.undo) { board.undo() }
      .keyboardShortcut(Self.undoKey, modifiers: .command)
      .disabled(!board.canUndo)
    Button(action: done) { Text(ReplayWords.done) }
      .buttonStyle(.action(.primary, size: .compact))
      .accessibilityIdentifier(Self.doneID)
  }

  private func inkButton(_ ink: ChartDrawing.Ink, chosen: Bool) -> some View {
    Button { board.recolor(ink) } label: {
      Circle()
        .fill(ink.color)
        .frame(width: Tokens.Drawing.ink, height: Tokens.Drawing.ink)
        .padding(Tokens.Space.xs)
        .overlay(Circle().strokeBorder(chosen ? Palette.textPrimary : .clear, lineWidth: Tokens.Stroke.bold))
    }
    .buttonStyle(.glyph)
    .accessibilityLabel(Text(ink.title))
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }

  private func icon(
    _ symbol: String, _ name: LocalizedStringResource, tone: Tone = .neutral, action: @escaping @MainActor () -> Void
  ) -> some View {
    Button(action: action) { Image(systemName: symbol) }
      .buttonStyle(.icon(tone, compact: true))
      .accessibilityLabel(Text(name))
      .help(Text(name))
  }

  /// Key equivalent of Undo (with ⌘).
  static let undoKey: KeyEquivalent = "z"
  /// Accessibility id of Done, for the UI tests.
  static let doneID = "chart.drawing.done"
  /// Accessibility id of the tool that opens it.
  public static let openID = "chart.drawing.open"
}

/// Why the tools have no Draw: the symbol's drawings on this device could not be read. Nothing otherwise.
public struct DrawingsUnreadable: View {
  let session: DrawingSession

  public init(_ session: DrawingSession) { self.session = session }

  public var body: some View {
    if let symbol = session.unreadable?.symbol {
      Text(DrawingWords.unreadable(symbol))
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

/// SF Symbols of the drawing tool.
public enum DrawingSymbols {
  /// The tool that opens it.
  public static let open = "pencil.and.outline"
  static let delete = "trash"
  static let undo = "arrow.uturn.backward"
  static let shown = "eye"
  static let hidden = "eye.slash"
}

public extension ChartDrawing.Kind {
  var title: LocalizedStringResource {
    switch self {
    case .trend: DrawingWords.trend
    case .level: DrawingWords.level
    case .ray: DrawingWords.ray
    case .channel: DrawingWords.channel
    case .area: DrawingWords.area
    case .fibonacci: DrawingWords.fibonacci
    }
  }

  var symbol: String {
    switch self {
    case .trend: Self.trendSymbol
    case .level: Self.levelSymbol
    case .ray: Self.raySymbol
    case .channel: Self.channelSymbol
    case .area: Self.areaSymbol
    case .fibonacci: Self.fibonacciSymbol
    }
  }

  /// SF Symbols of the kinds of drawing.
  private static let trendSymbol = "line.diagonal"
  private static let levelSymbol = "minus"
  private static let raySymbol = "line.diagonal.arrow"
  private static let channelSymbol = "equal"
  private static let areaSymbol = "rectangle"
  private static let fibonacciSymbol = "line.3.horizontal"
}

extension ChartDrawing.Ink {
  var title: LocalizedStringResource {
    switch self {
    case .cyan: DrawingWords.cyan
    case .amber: DrawingWords.amber
    case .violet: DrawingWords.violet
    case .orange: DrawingWords.orange
    case .blue: DrawingWords.blue
    }
  }
}
