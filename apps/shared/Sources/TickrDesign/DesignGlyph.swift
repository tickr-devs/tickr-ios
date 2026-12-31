import SwiftUI

/// Outline glyphs the design draws itself and SF Symbols has no match for: the iOS tab bar
/// (dashboard panels, thin lock, a bare polyline, three lines, star), the title-row actions
/// (Home's thin power and settings gear), the chart-type buttons, a place's pin and
/// the macOS Overview live flow's stages.
/// Each is the design's own SVG path on its 24-point grid, stroked with round caps and joins; the
/// path data separates numbers with "+" signs (valid SVG) rather than spaces.
public enum DesignGlyph: Sendable, CaseIterable {
  case home, positions, chart, activity, lab, power, settings, calendar, candles, line
  /// The other chart types (`ChartKind`), as the chart-type choice draws them.
  case area, baseline, hollowCandles, heikinAshi, ohlcBars, coloredBars
  /// The live flow's stages, in the order a setup passes them.
  case screeners, universe, quote, bars, strategy, risk, order, brokerStop, reconcile
  /// Where a device was: a pin (the Devices page's "Show city and IP").
  case place

  /// The design's SVG path data, on the 24-point grid (the boards' `<path d>`).
  public var pathData: String {
    switch self {
    case .home: return Self.homePath
    case .positions: return Self.positionsPath
    case .chart: return Self.chartPath
    case .activity: return Self.activityPath
    case .lab: return Self.labPath
    case .power: return Self.powerPath
    case .settings: return Self.settingsPath
    case .calendar: return Self.calendarPath
    case .candles: return Self.candlesPath
    case .line: return Self.linePath
    case .area: return Self.areaPath
    case .baseline: return Self.baselinePath
    case .hollowCandles: return Self.candlesPath
    case .heikinAshi: return Self.heikinAshiPath
    case .ohlcBars: return Self.ohlcBarsPath
    case .coloredBars: return Self.coloredBarsUpPath
    case .screeners: return Self.screenersPath
    case .universe: return Self.universePath
    case .quote: return Self.quotePath
    case .bars: return Self.barsPath
    case .strategy: return Self.strategyPath
    case .risk: return Self.riskPath
    case .order: return Self.orderPath
    case .brokerStop: return Self.brokerStopPath
    case .reconcile: return Self.reconcilePath
    case .place: return Self.placePath
    }
  }

  /// The design's stroke width on the 24-point grid.
  public var gridStroke: CGFloat {
    switch self {
    case .power, .candles, .line, .area, .baseline, .hollowCandles, .heikinAshi, .ohlcBars, .coloredBars:
      return Tokens.Stroke.glyphHeavy
    case .settings, .calendar: return Tokens.Stroke.gear
    default: return Tokens.Stroke.bold
    }
  }

  /// The filled part drawn under the strokes, if any: the chart types' solid bodies and the
  /// area's wash (`fillOpacity`).
  public var fillData: String? {
    switch self {
    case .candles: return Self.candleBodiesPath
    case .area: return Self.areaFillPath
    case .hollowCandles: return Self.downBodyPath
    case .heikinAshi: return Self.heikinBodyPath
    default: return nil
    }
  }

  /// Opacity of `fillData`: the area's wash is faint, bodies are solid.
  public var fillOpacity: Double {
    self == .area ? Tokens.Opacity.faint : 1
  }

  /// Strokes drawn in the falling colour (`Palette.candleDown`): the coloured bars' second bar.
  public var fallingData: String? {
    self == .coloredBars ? Self.coloredBarsDownPath : nil
  }

  /// Tab bar: dashboard panels, a thin lock, a bare polyline, three lines (the last shorter), a star.
  static let homePath = "M4+13h6V4H4zM14+20h6V11h-6zM4+20h6v-3H4zM14+7h6V4h-6z"
  static let positionsPath = "M6+11h12v9H6zM8+11V8a4+4+0+0+1+8+0v3"
  static let chartPath = "M4+19l5-6l4+3l7-9"
  static let activityPath = "M4+6h16M4+12h16M4+18h10"
  static let labPath = "M12+3l2.2+5.3L20+9l-4.4+3.8L17+19l-5-3l-5+3l1.4-6.2L4+9l5.8-.7z"
  /// Home's bot control: a ring open at the top.
  static let powerPath = "M12+3v9M6.5+6.5a8+8+0+1+0+11+0"
  /// Settings: a gear of twelve rounded teeth around a hub ring (mockup v94),
  /// in pieces that keep each line readable.
  static let settingsPath = settingsPart1 + settingsPart2 + settingsPart3 + settingsPart4 + settingsPart5 +
    settingsPart6 + settingsPart7 + settingsPart8 + settingsPart9
  /// Settings gear path data, piece 1 of 9.
  static let settingsPart1 = "M9.78+4.73L10.23+2.87A9.3+9.3+0+0+1+13.77+2.87L14.22+4.73A7.6+7.6+0+0+1+15.57+5.29"
  /// Settings gear path data, piece 2 of 9.
  static let settingsPart2 = "L17.2+4.29A9.3+9.3+0+0+1+19.71+6.8L18.71+8.43A7.6+7.6+0+0+1+19.27+9.78L21.13+10.23"
  /// Settings gear path data, piece 3 of 9.
  static let settingsPart3 = "A9.3+9.3+0+0+1+21.13+13.77L19.27+14.22A7.6+7.6+0+0+1+18.71+15.57L19.71+17.2"
  /// Settings gear path data, piece 4 of 9.
  static let settingsPart4 = "A9.3+9.3+0+0+1+17.2+19.71L15.57+18.71A7.6+7.6+0+0+1+14.22+19.27L13.77+21.13"
  /// Settings gear path data, piece 5 of 9.
  static let settingsPart5 = "A9.3+9.3+0+0+1+10.23+21.13L9.78+19.27A7.6+7.6+0+0+1+8.43+18.71L6.8+19.71"
  /// Settings gear path data, piece 6 of 9.
  static let settingsPart6 = "A9.3+9.3+0+0+1+4.29+17.2L5.29+15.57A7.6+7.6+0+0+1+4.73+14.22L2.87+13.77"
  /// Settings gear path data, piece 7 of 9.
  static let settingsPart7 = "A9.3+9.3+0+0+1+2.87+10.23L4.73+9.78A7.6+7.6+0+0+1+5.29+8.43L4.29+6.8"
  /// Settings gear path data, piece 8 of 9.
  static let settingsPart8 = "A9.3+9.3+0+0+1+6.8+4.29L8.43+5.29"
  /// Settings gear path data, piece 9 of 9.
  static let settingsPart9 = "A7.6+7.6+0+0+1+9.78+4.73ZM15.2+12a3.2+3.2+0+1+1-6.4+0a3.2+3.2+0+1+1+6.4+0Z"
  /// Home's day button: a page with rounded corners, its header line and two rings, over the same
  /// span of the grid as the gear and in its stroke, so the two buttons read as one pair.
  static let calendarPath = "M5+5h14a2+2+0+0+1+2+2v12a2+2+0+0+1-2+2H5a2+2+0+0+1-2-2V7a2+2+0+0+1+2-2zM3+10h18M8+3v4M16+3v4"
  /// The chart-type buttons (the design's 16-point drawings, scaled onto the 24-point grid).
  static let candlesPath = "M7.5+3v18M16.5+4.5v15M5.25+7.5h4.5v7.5h-4.5zM14.25+9h4.5v6h-4.5z"
  static let linePath = "M3+18l6-6l4.5+3l7.5-9"
  /// Both candles' bodies, filled (candles); the hollow type fills only the falling one.
  static let candleBodiesPath = "M5.25+7.5h4.5v7.5h-4.5zM14.25+9h4.5v6h-4.5z"
  static let downBodyPath = "M14.25+9h4.5v6h-4.5z"
  /// Area: the line, and under it a wash down to the bottom.
  static let areaPath = "M3+17l5-6l4+3l6-8"
  static let areaFillPath = "M3+17l5-6l4+3l6-8v13H3z"
  /// Baseline: a dashed level and a line crossing it.
  static let baselinePath = "M3+11h2M7+11h2M11+11h2M15+11h2M19+11h2M3+14l4-6l4+5l4-7l5+9"
  /// Heikin Ashi: two candles, the first filled, the second hollow and shorter.
  static let heikinAshiPath = "M7+5v14M17+7v10M5+9h4v6h-4zM15+10h4v4h-4z"
  static let heikinBodyPath = "M5+9h4v6h-4z"
  /// OHLC bars: a stem each, open tick to the left, close tick to the right.
  static let ohlcBarsPath = coloredBarsUpPath + coloredBarsDownPath
  /// The coloured bars: the first in the line's colour, the second in the falling colour.
  static let coloredBarsUpPath = "M8+4v16M5+8h3M8+15h3"
  static let coloredBarsDownPath = "M17+6v12M14+9h3M17+14h3"
  /// The live flow's stages, as on the Overview board: screeners (lines under a magnifier),
  /// universe (lines narrowing), strategy (a path branching right), risk (a half gauge with ticks
  /// and its needle), order (a paper plane), broker stop (a shield with a check) and reconcile
  /// (two arrows going round).
  static let screenersPath = "M4+6h10M4+11h6M4+16h4M15.5+10.5a3.5+3.5+0+1+0+0+7a3.5+3.5+0+1+0+0-7zM18+17l3+3"
  static let universePath = "M4+7h16M7+12h10M10+17h4"
  /// Quote (mockup v89): a coin, then the dollar sign's S and its two strokes.
  static let quotePath = quoteCoinPath + quoteDollarPath
  /// The quote glyph's coin.
  static let quoteCoinPath = "M12+4a8+8+0+1+0+0+16a8+8+0+1+0+0-16z"
  /// The quote glyph's dollar sign: its S, then its two strokes.
  static let quoteDollarPath = quoteSPath + quoteStrokesPath
  /// The dollar sign's S: its upper curve, then its lower one.
  static let quoteSPath = quoteUpperPath + quoteLowerPath
  /// The S's upper curve, from its top right end to its middle.
  static let quoteUpperPath = "M14.5+9.2c-.5-.8-1.4-1.2-2.5-1.2-1.4+0-2.5.7-2.5+1.9+0+2.6+5+1.4+5+4.1"
  /// The S's lower curve, from its middle to its bottom left end.
  static let quoteLowerPath = "c0+1.2-1.1+2-2.5+2-1.2+0-2.1-.5-2.6-1.3"
  /// The dollar sign's strokes above and below the S.
  static let quoteStrokesPath = "M12+6.5V8M12+16v1.5"
  /// Bars (mockup v89): four bars on a baseline.
  static let barsPath = "M5+20V12M10+20V6M15+20V9M20+20V14M3+20h18"
  static let strategyPath = "M6+20V10a4+4+0+0+1+4-4h9M16+3l3+3-3+3M6+14a4+4+0+0+0+4+4h9M16+15l3+3-3+3"
  static let riskPath = "M3.5+17a8.5+8.5+0+0+1+17+0M12+17l4-5M6.5+11l1+.8M12+8.5V10M17.5+11l-1+.8"
  static let orderPath = "M21+3L3+10.5l7.5+3L13+21zM21+3L10.5+13.5"
  static let brokerStopPath = "M12+3l7+3v6c0+4.5-3+7.5-7+9c-4-1.5-7-4.5-7-9V6zM9+12l2+2+4-4"
  static let reconcilePath = "M4+12a8+8+0+0+1+14-5.3M20+3v4h-4M20+12a8+8+0+0+1-14+5.3M4+21v-4h4"
  /// A drop standing on its point, with a ring in its head.
  static let placePath = placeDropPath + placeRingPath
  static let placeDropPath = "M12+21c0+0+7-6.2+7-11.5A7+7+0+0+0+5+9.5C5+14.8+12+21+12+21z"
  static let placeRingPath = "M14.5+9.5a2.5+2.5+0+1+1-5+0a2.5+2.5+0+1+1+5+0"
}

extension DesignGlyph {
  /// Every glyph's path on its grid, parsed once: parsed on each draw, the live flow's stage
  /// glyphs took 5% of the main thread while Overview scrolled (Time Profiler, 2026-11-19).
  static let parsed: [DesignGlyph: Path] = Dictionary(
    uniqueKeysWithValues: allCases.map { ($0, SVGPath.parse($0.pathData)) })

  /// The glyph's path on its 24-point grid.
  var path: Path { Self.parsed[self] ?? SVGPath.parse(pathData) }

  /// The filled and the falling parts, parsed once.
  static let parsedFills: [DesignGlyph: Path] = Dictionary(
    uniqueKeysWithValues: allCases.compactMap { glyph in glyph.fillData.map { (glyph, SVGPath.parse($0)) } })
  static let parsedFalling: [DesignGlyph: Path] = Dictionary(
    uniqueKeysWithValues: allCases.compactMap { glyph in glyph.fallingData.map { (glyph, SVGPath.parse($0)) } })
}

/// A `DesignGlyph` as a shape filling its rectangle (the 24-point grid scaled to fit).
public struct DesignGlyphShape: Shape {
  /// Side of the grid the design's paths are drawn on.
  static let grid: CGFloat = 24

  /// Which of the glyph's parts this shape draws.
  public enum Part: Sendable {
    case strokes, fill, falling
  }

  public let glyph: DesignGlyph
  public let part: Part

  public init(_ glyph: DesignGlyph, part: Part = .strokes) {
    self.glyph = glyph
    self.part = part
  }

  public func path(in rect: CGRect) -> Path {
    let scale = min(rect.width, rect.height) / Self.grid
    let side = Self.grid * scale
    let drawn = switch part {
    case .strokes: glyph.path
    case .fill: DesignGlyph.parsedFills[glyph] ?? Path()
    case .falling: DesignGlyph.parsedFalling[glyph] ?? Path()
    }
    return drawn
      .applying(CGAffineTransform(translationX: rect.midX - side / 2, y: rect.midY - side / 2)
        .scaledBy(x: scale, y: scale))
  }
}

/// A `DesignGlyph` at `side` points, stroked in the current foreground style at the design's
/// weight (its grid stroke scaled to the side).
public struct DesignGlyphView: View {
  let glyph: DesignGlyph
  let side: CGFloat
  let gridStroke: CGFloat

  /// `gridStroke` replaces the glyph's own weight on the 24-point grid, for a size the design
  /// draws heavier (the settings gear in the 13-point menu bar).
  public init(_ glyph: DesignGlyph, side: CGFloat, gridStroke: CGFloat? = nil) {
    self.glyph = glyph
    self.side = side
    self.gridStroke = gridStroke ?? glyph.gridStroke
  }

  public var body: some View {
    let stroke = StrokeStyle(lineWidth: gridStroke * side / DesignGlyphShape.grid, lineCap: .round, lineJoin: .round)
    ZStack {
      if glyph.fillData != nil {
        DesignGlyphShape(glyph, part: .fill).opacity(glyph.fillOpacity)
      }
      DesignGlyphShape(glyph).stroke(style: stroke)
      if glyph.fallingData != nil {
        DesignGlyphShape(glyph, part: .falling).stroke(Palette.candleDown, style: stroke)
      }
    }
    .frame(width: side, height: side)
    .accessibilityHidden(true)
  }
}
