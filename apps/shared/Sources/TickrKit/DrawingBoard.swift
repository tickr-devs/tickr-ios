import Foundation

/// One symbol's drawings and the drawing in progress. Minute candles and daily ones keep their own:
/// a line across ten minutes says nothing on a chart of months.
public struct DrawingBoard: Equatable, Sendable {
  /// Which candles a drawing belongs to.
  public enum Scale: String, CaseIterable, Sendable {
    case minutes, days
  }

  /// Everything drawn on one symbol.
  public struct Sheet: Equatable, Sendable {
    public var minutes: [ChartDrawing] = []
    public var days: [ChartDrawing] = []
    /// Drawings of a kind or colour newer than this app, as stored: never shown, and written back.
    private var newerMinutes: [JSONValue] = []
    private var newerDays: [JSONValue] = []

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
  /// A new drawing shorter than this, or a finger that moved less, is a tap, in points.
  static let shortest = 8.0

  public private(set) var sheet: Sheet
  public private(set) var scale: Scale
  /// The kind the next touch draws; nil after a drawing is done, so a touch does not add another.
  public private(set) var tool: ChartDrawing.Kind? = .trend
  public private(set) var selection: ChartDrawing.ID?
  public private(set) var hidden = false
  /// The steps Undo goes back, for each kind of candle its own.
  private var past: [Scale: [[ChartDrawing]]] = [:]
  private var held: Held?

  /// What the finger holds.
  private struct Held: Equatable, Sendable {
    let part: DrawingPart
    let from: CGPoint
    /// The drawing, all of them and whether they were hidden, as it was when it was taken.
    let original: ChartDrawing
    let before: [ChartDrawing]
    let hidden: Bool
    let fresh: Bool
    /// Where the finger is now.
    var point: CGPoint
  }

  public init(_ sheet: Sheet = Sheet(), scale: Scale = .minutes) {
    self.sheet = sheet
    self.scale = scale
  }

  /// The drawings of the candles shown; none while hidden.
  public var shown: [ChartDrawing] { hidden ? [] : sheet[scale] }
  public var selected: ChartDrawing? { sheet[scale].first { $0.id == selection } }
  public var canUndo: Bool { past[scale]?.isEmpty == false }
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
    cancel()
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
      held = Held(
        part: part, from: point, original: drawing, before: sheet[scale], hidden: hidden, fresh: false, point: point)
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
    held = Held(
      part: tool == .level ? .whole : .end, from: point, original: drawing, before: sheet[scale], hidden: hidden,
      fresh: true, point: point)
    hidden = false
    sheet[scale].append(drawing)
    selection = drawing.id
    return true
  }

  /// The finger moved to `point`.
  public mutating func drag(to point: CGPoint, on plane: ChartPlane) {
    guard let held else { return }
    self.held?.point = point
    var drawing = held.original
    switch held.part {
    case .start: drawing.start = plane.anchor(point, from: drawing.start)
    case .end: drawing.end = plane.anchor(point, from: drawing.end)
    case .width: drawing.width = (drawing.start.price + drawing.end.price) / 2 - plane.price(point.y)
    case .whole where drawing.kind == .level:
      drawing.start = plane.anchor(point)
      drawing.end = drawing.start
    case .whole:
      let candles = plane.index(x: point.x) - plane.index(x: held.from.x)
      let price = plane.price(point.y) - plane.price(held.from.y)
      guard let moved = plane.moved(drawing, candles: candles, price: price) else { return }
      drawing = moved
    }
    replace(drawing)
  }

  /// The finger left the screen: the drawing is kept, unless a new one never got a length.
  public mutating func release(on plane: ChartPlane) {
    guard let held, let drawing = selected else { return cancel() }
    if held.fresh, drawing.kind != .level {
      let box = plane.box(drawing) ?? .zero
      // The finger's own way counts too: the magnet alone can stretch a tap to a candle or a price.
      guard max(box.width, box.height) >= Self.shortest,
        ChartPlane.distance(held.from, held.point) >= Self.shortest else { return cancel() }
    }
    self.held = nil
    if held.fresh { tool = nil }
    if sheet[scale] != held.before { remember(held.before) }
  }

  /// Puts back what the finger was changing (the system took the touch, or it was only a tap).
  public mutating func cancel() {
    guard let held else { return }
    sheet[scale] = held.before
    hidden = held.hidden
    if held.fresh { selection = nil }
    self.held = nil
  }

  // MARK: - the bar's buttons
  // Each first lets go of a drawing another finger still holds, else its release would undo the press.

  public mutating func recolor(_ ink: ChartDrawing.Ink) {
    cancel()
    guard var drawing = selected, drawing.ink != ink else { return }
    remember(sheet[scale])
    drawing.ink = ink
    replace(drawing)
  }

  public mutating func deleteSelected() {
    cancel()
    guard let selected else { return }
    remember(sheet[scale])
    sheet[scale].removeAll { $0.id == selected.id }
    selection = nil
  }

  /// Every drawing of the candles shown; the other candles keep theirs.
  public mutating func deleteAll() {
    cancel()
    guard !isEmpty else { return }
    remember(sheet[scale])
    sheet[scale] = []
    selection = nil
  }

  public mutating func toggleHidden() {
    cancel()
    hidden.toggle()
    selection = nil
  }

  public mutating func undo() {
    cancel()
    guard let last = past[scale]?.popLast() else { return }
    sheet[scale] = last
    if selected == nil { selection = nil }
  }

  /// Puts back the drawings as the device has them, after a change it could not keep, with that
  /// change's own step back; what is hidden, the tool and the earlier steps stay.
  mutating func putBack(_ kept: Sheet) {
    cancel()
    _ = past[scale]?.popLast()
    sheet = kept
    if selected == nil { selection = nil }
  }

  /// The tool closed: nothing is selected or held; the drawings stay.
  public mutating func finish() {
    cancel()
    selection = nil
    tool = .trend
  }

  private mutating func remember(_ drawings: [ChartDrawing]) {
    past[scale, default: []].append(drawings)
    if past[scale, default: []].count > Self.undoDepth { past[scale]?.removeFirst() }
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

  /// A drawing as stored: one this app knows, or one of a newer kind or colour, kept as it is.
  private enum Stored: Codable {
    case known(ChartDrawing)
    case newer(JSONValue)

    init(from decoder: any Decoder) throws {
      do {
        self = .known(try ChartDrawing(from: decoder))
      } catch where NewerValue.caused(error) {
        self = .newer(try JSONValue(from: decoder))
      }
    }

    func encode(to encoder: any Encoder) throws {
      switch self {
      case .known(let drawing): try drawing.encode(to: encoder)
      case .newer(let value): try value.encode(to: encoder)
      }
    }

    var known: ChartDrawing? { if case .known(let drawing) = self { drawing } else { nil } }
    var newer: JSONValue? { if case .newer(let value) = self { value } else { nil } }
  }

  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    let minutes = try values.decode([Stored].self, forKey: .minutes)
    let days = try values.decode([Stored].self, forKey: .days)
    self.minutes = minutes.compactMap(\.known)
    self.days = days.compactMap(\.known)
    newerMinutes = minutes.compactMap(\.newer)
    newerDays = days.compactMap(\.newer)
  }

  public func encode(to encoder: any Encoder) throws {
    var values = encoder.container(keyedBy: CodingKeys.self)
    try values.encode(minutes.map(Stored.known) + newerMinutes.map(Stored.newer), forKey: .minutes)
    try values.encode(days.map(Stored.known) + newerDays.map(Stored.newer), forKey: .days)
  }
}

/// Keeps every symbol's drawings on this device.
public struct DrawingStore {
  /// The drawings stored for `symbol` cannot be read. Saving over them would erase them.
  public struct Unreadable: Error, Equatable {
    public let symbol: String
  }

  /// Start of the UserDefaults keys; the symbol follows.
  static let keyPrefix = "chart.drawings."

  private let defaults: UserDefaults

  public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

  /// `symbol`'s drawings, empty when it has none.
  public func sheet(of symbol: String) throws(Unreadable) -> DrawingBoard.Sheet {
    guard let stored = defaults.object(forKey: Self.keyPrefix + symbol) else { return DrawingBoard.Sheet() }
    guard let data = stored as? Data, let sheet = try? JSONDecoder().decode(DrawingBoard.Sheet.self, from: data)
    else { throw Unreadable(symbol: symbol) }
    return sheet
  }

  public func save(_ sheet: DrawingBoard.Sheet, of symbol: String) throws {
    guard sheet != DrawingBoard.Sheet() else { return defaults.removeObject(forKey: Self.keyPrefix + symbol) }
    defaults.set(try JSONEncoder().encode(sheet), forKey: Self.keyPrefix + symbol)
  }
}
