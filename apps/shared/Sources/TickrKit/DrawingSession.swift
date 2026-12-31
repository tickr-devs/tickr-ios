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
  /// Why the symbol's stored drawings are not shown; the tool stays closed then, so nothing is
  /// written over them.
  public private(set) var unreadable: DrawingStore.Unreadable?

  /// Where the levels' tags stand on the price scale, in prices: its plain labels give way to them.
  public var tagged: [Double] = []

  @ObservationIgnored @Injected(\.drawingStore) private var store
  /// Where the candles stand in the plot, and the plot's corner on the screen, as drawn last.
  @ObservationIgnored public var plane: ChartPlane?
  @ObservationIgnored public var corner = CGPoint.zero
  /// The drawings as the device has them.
  @ObservationIgnored private var kept = DrawingBoard.Sheet()

  public init() {}

  /// Shows `symbol`'s drawings that belong to candles of `timeframe`; none without a symbol.
  public func show(_ symbol: String?, _ timeframe: Timeframe) {
    let scale: DrawingBoard.Scale = timeframe.isIntraday ? .minutes : .days
    guard symbol != self.symbol else {
      if board.scale != scale { board.show(scale) }
      return
    }
    // Without a symbol there is nothing to draw on, and nowhere to keep it.
    self.symbol = symbol
    unreadable = nil
    kept = DrawingBoard.Sheet()
    if let symbol {
      do { kept = try store.sheet(of: symbol) } catch { unreadable = error }
    }
    if symbol == nil || unreadable != nil { isOpen = false }
    board = DrawingBoard(kept, scale: scale)
  }

  /// Opens the tool, with the drawings in sight.
  public func open() {
    guard symbol != nil, unreadable == nil else { return }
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
    guard let symbol, unreadable == nil, !board.isHeld, board.sheet != kept else { return }
    do {
      try store.save(board.sheet, of: symbol)
      kept = board.sheet
    } catch {
      // What the device cannot keep is not shown as kept.
      board.putBack(kept)
    }
  }
}
