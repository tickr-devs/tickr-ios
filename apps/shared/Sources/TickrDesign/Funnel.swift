import SwiftUI
import TickrKit

// The live flow's stages drawn small, as on the IOS2Home and IOS2Funnel boards (mockup v155): the
// one-line funnel of rings (`FunnelRings`) and the funnel sheet's bars (`FunnelBarRow`). Each stage
// keeps its one colour (`PipelineStage.fill`), glyph and name (`PipelineStage.title`), the Mac's.

public extension PipelineStage {
  /// The stage's line glyph, as on the Mac's live flow.
  var glyph: DesignGlyph {
    switch self {
    case .screeners: .screeners
    case .universe: .universe
    case .quote: .quote
    case .bars: .bars
    case .strategy: .strategy
    case .risk: .risk
    case .order: .order
    case .stop: .brokerStop
    case .reconcile: .reconcile
    }
  }
}

/// One stage of a funnel drawing: its colour, what it shows and what stands beside its count.
public struct FunnelStage: Identifiable, Hashable, Sendable {
  public let stage: PipelineStage
  /// Fill of its ring and bar: `stage.fill` while healthy, the state's tone otherwise
  /// (`Palette.textQuaternary` while not reported).
  public let color: Color
  /// Its name's colour: `stage.text`, or the state's tone's text.
  public let text: Color
  /// The figure its bar is drawn to; nil draws no bar.
  public let count: Int?
  /// What it shows ("412", "OK"); nil while the bot does not report it (a dash, the ring faint).
  public let value: String?
  /// Beside the value, what explains the next count ("−7 · 5 wait", "8 buys"): pink where the
  /// stage dropped symbols; nil when nothing does (`FunnelCounts.note`).
  public let note: String?
  public let drops: Bool

  public var id: PipelineStage { stage }

  public init(
    stage: PipelineStage, color: Color, text: Color, count: Int?, value: String?, note: String? = nil,
    drops: Bool = false
  ) {
    self.stage = stage
    self.color = color
    self.text = text
    self.count = count
    self.value = value
    self.note = note
    self.drops = drops
  }
}

/// The funnel on one line (iOS Home): each stage's ring, its glyph in its colour on a tint of it,
/// spread along a faint rail in the stages' colours. A stage not reported is faint. While
/// `moving`, a status update that changes stages plays their cascade (`FunnelCascade`, board
/// PFunnelMotion A): each changed ring sends a wave and a dot hops along the rail to the next ring.
/// Nothing moves while nothing changes.
public struct FunnelRings: View {
  let stages: [FunnelStage]
  let moving: Bool
  /// The last cascade the stages' values played, and a count of them.
  @State private var cascade = FunnelCascade(old: [], new: [])
  @State private var cascades = 0

  public init(_ stages: [FunnelStage], moving: Bool) {
    self.stages = stages
    self.moving = moving
  }

  public var body: some View {
    ZStack {
      rail
      HStack(spacing: 0) {
        ForEach(Array(stages.enumerated()), id: \.element.id) { index, stage in
          // The rings may touch: nine of them and their gaps were wider than a folded Duo's column.
          if index > 0 { Spacer(minLength: 0) }
          ring(stage)
        }
      }
      FunnelCascadeLine(colors: stages.map(\.color), ringSide: Tokens.Size.funnelRing, line: .rings,
        cascade: cascade, event: cascades)
    }
    .frame(height: Tokens.Size.funnelLine)
    // One layer under any fade from above (a screen dimmed while it shows last-known data): faded
    // piece by piece, each opaque disc turned translucent and the rail showed through the rings.
    .compositingGroup()
    .accessibilityHidden(true)
    .onChange(of: stages.map(\.value)) { old, new in
      guard moving else { return }
      let next = FunnelCascade(old: old, new: new)
      guard !next.isEmpty else { return }
      cascade = next
      cascades += 1
    }
  }

  /// The rail from the first ring's centre to the last one's.
  private var rail: some View {
    Capsule()
      .fill(LinearGradient(colors: PipelineStage.allCases.map(\.fill), startPoint: .leading, endPoint: .trailing))
      .frame(height: Tokens.Stroke.bold)
      .opacity(Tokens.Opacity.funnelRail)
      .padding(.horizontal, Tokens.Size.funnelRing / 2)
  }

  private func ring(_ stage: FunnelStage) -> some View {
    let lit = stage.value != nil
    // A stage not reported is faint, but its disc stays opaque: faded as a whole, the rail showed
    // through the ring and crossed its glyph.
    return ZStack {
      Circle().fill(Palette.surface)
      ZStack {
        Circle().fill(stage.color.opacity(Tokens.Opacity.glow))
        Circle().strokeBorder(stage.color, lineWidth: Tokens.Stroke.regular)
        DesignGlyphView(stage.stage.glyph, side: Tokens.Size.funnelGlyph)
          .foregroundStyle(stage.color)
      }
      .opacity(lit ? 1 : Tokens.Opacity.faint)
    }
    .frame(width: Tokens.Size.funnelRing, height: Tokens.Size.funnelRing)
    .shadow(color: lit ? stage.color.opacity(Tokens.Opacity.faint) : .clear, radius: Tokens.Size.funnelRing / 2)
  }
}

/// A stage of the funnel sheet (IOS2Funnel): its name in its colour, its bar centred in the row and
/// as wide as its count against the widest stage's, then its value and its note ("−144").
/// The names and the values of every row of `stages` line up in columns as wide as the widest of
/// each; at large text sizes the name takes a line over the bar. VoiceOver reads the row as one.
public struct FunnelBarRow: View {
  let stage: FunnelStage
  let stages: [FunnelStage]
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var grown = false

  /// Between the value and its note for VoiceOver.
  static let separator = ", "

  public init(_ stage: FunnelStage, in stages: [FunnelStage]) {
    self.stage = stage
    self.stages = stages
  }

  public var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.s) {
        column { name($0) }
        track
        column { value($0) }
      }
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        name(stage)
        HStack(spacing: Tokens.Space.s) {
          track
          value(stage)
        }
      }
    }
    .frame(minHeight: Tokens.Size.funnelBar + Tokens.Space.s)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(stage.stage.title))
    .accessibilityValue(Text(verbatim: accessibilityValue))
    .onAppear {
      withAnimation(reduceMotion ? nil : Tokens.Motion.standard) { grown = true }
    }
  }

  /// This row's piece over every row's, hidden, so the column is as wide as its widest piece.
  private func column<Piece: View>(@ViewBuilder _ piece: @escaping (FunnelStage) -> Piece) -> some View {
    ZStack(alignment: .leading) {
      ForEach(stages) { other in piece(other).hidden() }
      piece(stage)
    }
  }

  private func name(_ stage: FunnelStage) -> some View {
    Text(stage.stage.title)
      .textCase(.uppercase)
      .font(Tokens.Typography.annotationBold)
      .tracking(Tokens.Typography.labelTracking)
      .foregroundStyle(stage.value == nil ? Palette.textQuaternary : stage.text)
      .fixedSize()
  }

  private func value(_ stage: FunnelStage) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xs) {
      Text(verbatim: stage.value ?? Money.missing)
        .font(Tokens.Typography.figure)
        .foregroundStyle(stage.value == nil ? Palette.textQuaternary : Palette.textPrimary)
        .contentTransition(.numericText())
      if let note = stage.note {
        Text(verbatim: note)
          .font(Tokens.Typography.annotation)
          .foregroundStyle(stage.drops ? Palette.droppedText : Palette.textTertiary)
      }
    }
    .fixedSize()
  }

  /// The bar, centred in the room between the columns.
  private var track: some View {
    GeometryReader { proxy in
      if let share = share {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.small, style: .continuous)
        shape
          .fill(stage.color.opacity(Tokens.Opacity.muted))
          .overlay(shape.strokeBorder(stage.color, lineWidth: Tokens.Stroke.regular))
          .shadow(color: stage.color.opacity(Tokens.Opacity.faint), radius: Tokens.Space.s)
          .frame(width: max(Tokens.Size.funnelBarMin, proxy.size.width * share), height: Tokens.Size.funnelBar)
          .scaleEffect(x: grown ? 1 : 0)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .frame(minWidth: Tokens.Size.funnelBarMin, maxWidth: .infinity, minHeight: Tokens.Size.funnelBar)
    // Where the funnel sheet's dots fall (`funnelDrops(moving:)`).
    .anchorPreference(key: FunnelTracks.self, value: .bounds) { [$0] }
  }

  /// The bar's width as a share of the track: its count against the widest stage's; nil for no bar.
  private var share: CGFloat? {
    guard let count = stage.count, let widest = stages.compactMap(\.count).max(), widest > 0 else { return nil }
    return max(Tokens.Funnel.leastShare, CGFloat(count) / CGFloat(widest))
  }

  private var accessibilityValue: String {
    let shown = stage.value ?? Money.missing
    return [shown, stage.note].compactMap { $0 }.joined(separator: Self.separator)
  }
}
