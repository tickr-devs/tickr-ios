import Foundation

/// One symbol's drawings and the drawing in progress. Minute candles and daily ones keep their own:
/// a line across ten minutes says nothing on a chart of months.
public struct DrawingBoard: Equatable, Sendable {
  /// Which candles a drawing belongs to.
  public enum Scale: String, CaseIterable, Codable, Sendable {
    case minutes, days
  }

  /// Everything drawn on one symbol.
  public struct Sheet: Equatable, Sendable {
    public var minutes: [ChartDrawing] = []
    public var days: [ChartDrawing] = []

    public init() {}

    subscript(scale: Scale) -> [ChartDrawing] {
      get { scale == .minutes ? minutes : days }
      set { if scale == .minutes { minutes = newValue } else { days = newValue } }
    }
  }

  /// Steps Undo goes back at most.
  static let undoDepth = 30
  /// A new channel's width, as a share of the prices on screen.
  static let channelShare = 0.12
  /// A new drawing shorter than this is a tap, not a drawing, in points.
  static let shortest = 8.0

  public private(set) var sheet: Sheet
  public private(set) var scale: Scale
  /// The kind the next touch draws; nil after a drawing is done, so a touch does not add another.
  public private(set) var tool: ChartDrawing.Kind? = .trend
  public private(set) var selection: ChartDrawing.ID?
  public private(set) var hidden = false
  private var past: [Sheet] = []
  private var held: Held?

  /// What the finger holds.
  private struct Held: Equatable, Sendable {
    let part: DrawingPart
    let from: CGPoint
    /// The drawing and the sheet as they were when it was taken.
    let original: ChartDrawing
    let before: Sheet
    let fresh: Bool
  }

  public init(_ sheet: Sheet = Sheet(), scale: Scale = .minutes) {
    self.sheet = sheet
    self.scale = scale
  }

  /// The drawings of the candles shown; none while hidden.
  public var shown: [ChartDrawing] { hidden ? [] : sheet[scale] }
  public var selected: ChartDrawing? { sheet[scale].first { $0.id == selection } }
  public var canUndo: Bool { !past.isEmpty }
  public var isEmpty: Bool { sheet[scale].isEmpty }
  /// A finger holds a drawing now.
  public var isHeld: Bool { held != nil }

  public mutating func show(_ scale: Scale) {
    guard scale != self.scale else { return }
    cancel()
    self.scale = scale
    selection = nil
  }

  /// The kind the next touch draws; choosing the chosen one again puts it away, so touches move the
  /// chart.
  public mutating func choose(_ tool: ChartDrawing.Kind) {
    self.tool = tool == self.tool ? nil : tool
    selection = nil
  }

  /// A tap the chart took: beside every drawing it lets the selected one go; on a drawing that
  /// drawing's own touch has chosen it.
  public mutating func tap(_ point: CGPoint, on plane: ChartPlane) {
    guard !shown.contains(where: { plane.part(of: $0, at: point) != nil }) else { return }
    cancel()
    selection = nil
  }

  // MARK: - the finger

  /// A touch at `point`: takes the drawing there, else begins one with the chosen tool, else lets
  /// the selection go. True when it holds a drawing, so the chart must not scroll.
  public mutating func touch(_ point: CGPoint, on plane: ChartPlane) -> Bool {
    cancel()
    for drawing in shown.reversed() {
      guard let part = plane.part(of: drawing, at: point) else { continue }
      selection = drawing.id
      held = Held(part: part, from: point, original: drawing, before: sheet, fresh: false)
      return true
    }
    guard let tool else {
      selection = nil
      return false
    }
    let anchor = plane.anchor(point), inks = ChartDrawing.Ink.allCases
    let width = tool == .channel ? (plane.price(0) - plane.price(plane.size.height)) * Self.channelShare : 0
    let drawing = ChartDrawing(
      kind: tool, ink: inks[sheet[scale].count % inks.count], start: anchor, end: anchor, width: width)
    held = Held(part: tool == .level ? .whole : .end, from: point, original: drawing, before: sheet, fresh: true)
    hidden = false
    sheet[scale].append(drawing)
    selection = drawing.id
    return true
  }

  /// The finger moved to `point`.
  public mutating func drag(to point: CGPoint, on plane: ChartPlane) {
    guard let held else { return }
    var drawing = held.original
    switch held.part {
    case .start: drawing.start = plane.anchor(point)
    case .end: drawing.end = plane.anchor(point)
    case .width: drawing.width = (drawing.start.price + drawing.end.price) / 2 - plane.price(point.y)
    case .whole where drawing.kind == .level:
      drawing.start = plane.anchor(point)
      drawing.end = drawing.start
    case .whole:
      let candles = plane.index(x: point.x) - plane.index(x: held.from.x)
      let price = plane.price(point.y) - plane.price(held.from.y)
      // At the candles' end it stops as a whole, never bent.
      guard let start = plane.moved(drawing.start, candles: candles, price: price),
        let end = plane.moved(drawing.end, candles: candles, price: price) else { return }
      drawing.start = start
      drawing.end = end
    }
    replace(drawing)
  }

  /// The finger left the screen: the drawing is kept, unless a new one never got a length.
  public mutating func release(on plane: ChartPlane) {
    guard let held, let drawing = selected else { return cancel() }
    if held.fresh, drawing.kind != .level {
      let box = plane.box(drawing) ?? .zero
      guard max(box.width, box.height) >= Self.shortest else { return cancel() }
    }
    self.held = nil
    if held.fresh { tool = nil }
    if sheet != held.before { remember(held.before) }
  }

  /// Puts back what the finger was changing (the system took the touch, or it was only a tap).
  public mutating func cancel() {
    guard let held else { return }
    sheet = held.before
    if held.fresh { selection = nil }
    self.held = nil
  }

  // MARK: - the bar's buttons

  public mutating func recolor(_ ink: ChartDrawing.Ink) {
    guard var drawing = selected, drawing.ink != ink else { return }
    remember(sheet)
    drawing.ink = ink
    replace(drawing)
  }

  public mutating func deleteSelected() {
    guard let selected else { return }
    remember(sheet)
    sheet[scale].removeAll { $0.id == selected.id }
    selection = nil
  }

  /// Every drawing of the candles shown; the other candles keep theirs.
  public mutating func deleteAll() {
    guard !isEmpty else { return }
    remember(sheet)
    sheet[scale] = []
    selection = nil
  }

  public mutating func toggleHidden() {
    hidden.toggle()
    selection = nil
  }

  public mutating func undo() {
    cancel()
    guard let last = past.popLast() else { return }
    sheet = last
    if selected == nil { selection = nil }
  }

  /// The tool closed: nothing is selected or held; the drawings stay.
  public mutating func finish() {
    cancel()
    selection = nil
    tool = .trend
  }

  private mutating func remember(_ sheet: Sheet) {
    past.append(sheet)
    if past.count > Self.undoDepth { past.removeFirst() }
  }

  private mutating func replace(_ drawing: ChartDrawing) {
    guard let index = sheet[scale].firstIndex(where: { $0.id == drawing.id }) else { return }
    sheet[scale][index] = drawing
  }
}

extension DrawingBoard.Sheet: Codable {
  private enum CodingKeys: String, CodingKey {
    case minutes, days
  }

  /// A drawing this app cannot read (a newer app's kind) is left out, the others stay.
  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    minutes = try values.decode([Readable].self, forKey: .minutes).compactMap(\.drawing)
    days = try values.decode([Readable].self, forKey: .days).compactMap(\.drawing)
  }

  private struct Readable: Decodable {
    let drawing: ChartDrawing?
    init(from decoder: any Decoder) throws { drawing = try? ChartDrawing(from: decoder) }
  }
}

/// Keeps every symbol's drawings on this device.
public struct DrawingStore {
  /// Start of the UserDefaults keys; the symbol follows.
  static let keyPrefix = "chart.drawings."

  private let defaults: UserDefaults

  public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

  public func sheet(of symbol: String) -> DrawingBoard.Sheet {
    let data = defaults.data(forKey: Self.keyPrefix + symbol)
    return data.flatMap { try? JSONDecoder().decode(DrawingBoard.Sheet.self, from: $0) } ?? DrawingBoard.Sheet()
  }

  public func save(_ sheet: DrawingBoard.Sheet, of symbol: String) throws {
    guard sheet != DrawingBoard.Sheet() else { return defaults.removeObject(forKey: Self.keyPrefix + symbol) }
    defaults.set(try JSONEncoder().encode(sheet), forKey: Self.keyPrefix + symbol)
  }
}
