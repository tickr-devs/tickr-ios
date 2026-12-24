import Foundation
import Observation

/// The drawings of the chart's symbol: which ones are shown, whether the tool is open, and their
/// place on this device. The chart hands it on without reading the board, so a finger moving a line
/// redraws the drawings alone and never the candles.
@MainActor @Observable
public final class DrawingSession {
  /// The shown symbol's drawings. A change is kept on the device once no finger holds it.
  public var board = DrawingBoard() {
    didSet { keep() }
  }
  /// The tool is open: its bar shows, and touches draw.
  public private(set) var isOpen = false
  public private(set) var symbol: String?

  @ObservationIgnored private let store: DrawingStore
  /// Where the candles stand in the plot, and the plot's corner on the screen, as drawn last.
  @ObservationIgnored public var plane: ChartPlane?
  @ObservationIgnored public var corner = CGPoint.zero
  /// The drawings as the device has them.
  @ObservationIgnored private var kept = DrawingBoard.Sheet()

  public init(store: DrawingStore = DrawingStore()) { self.store = store }

  /// Shows `symbol`'s drawings that belong to candles of `timeframe`; none without a symbol.
  public func show(_ symbol: String?, _ timeframe: Timeframe) {
    let scale: DrawingBoard.Scale = timeframe.isIntraday ? .minutes : .days
    guard symbol != self.symbol else {
      if board.scale != scale { board.show(scale) }
      return
    }
    self.symbol = symbol
    kept = symbol.map(store.sheet(of:)) ?? DrawingBoard.Sheet()
    board = DrawingBoard(kept, scale: scale)
  }

  /// Opens the tool, with the drawings in sight.
  public func open() {
    guard symbol != nil else { return }
    if board.hidden { board.toggleHidden() }
    isOpen = true
  }

  /// Closes the tool; the drawings stay on the chart.
  public func close() {
    guard isOpen else { return }
    board.finish()
    isOpen = false
  }

  /// A tap on the chart at `point` of the screen while the tool is open.
  public func tap(_ point: CGPoint) {
    guard isOpen, let plane else { return }
    board.tap(CGPoint(x: point.x - corner.x, y: point.y - corner.y), on: plane)
  }

  private func keep() {
    guard let symbol, !board.isHeld, board.sheet != kept else { return }
    do {
      try store.save(board.sheet, of: symbol)
      kept = board.sheet
    } catch {
      // What the device cannot keep is not shown as kept.
      board = DrawingBoard(kept, scale: board.scale)
    }
  }
}
