import SwiftUI

/// The apps' one segmented switch, as the boards' shared spec draws it (`.u-seg`): equal segments
/// on a `segmentTrack` track with a `separator` hairline, `SegmentSwitchLook.radius` corners and
/// padding; the chosen segment raised on a `segmentThumb` thumb with a soft shadow (and a faint
/// light edge in dark), its title in `textPrimary` semibold, the others in `textTertiary` regular.
/// One thumb slides to the chosen segment (`Motion.quick`; at once with Reduce Motion). A segment
/// may lead with a `DesignGlyph` (the chart type: candles or a line). Used wherever one of a few
/// choices switches what a screen shows (the Activity panes, the Chart's range and type, the Lab's
/// replay span, the Watching closely sort, the Mac's theme), so every switch in both apps looks
/// alike.
///
/// `fit` sizes each segment to its title (`.u-seg.fit`, the Mac Chart's controls); otherwise the
/// segments share the width. `wraps` (the large text sizes, p-nomenus) sizes each segment to its
/// whole title and lays the segments in rows on the track, as many as fit across, so a long title
/// never breaks inside a word. A title that does not fit its segment wraps onto another line, never
/// cut. On iOS each segment answers taps over `Size.touchTarget`. The chosen segment carries
/// VoiceOver's selected trait; name the group with `.accessibilityLabel` on the switch.
///
/// `init(options:shown:)` draws a choice made elsewhere and only shown here (the iPhone Settings'
/// Sandbox | Production, which only the Mac's config and the owner's authorization change): the
/// same look, nothing to tap. A `locked` option carries a lock before its title and a dashed edge
/// in `textQuaternary`, as the board draws "Production · locked".
public struct SegmentSwitch<Value: Hashable>: View {
  /// One segment: its value, its title and an optional glyph before the title.
  public struct Option {
    let value: Value
    let title: Text
    let glyph: DesignGlyph?
    /// Cannot be picked here: a lock before the title and a dashed edge.
    let locked: Bool

    public init(_ value: Value, title: Text, glyph: DesignGlyph? = nil, locked: Bool = false) {
      self.value = value
      self.title = title
      self.glyph = glyph
      self.locked = locked
    }
  }

  let options: [Option]
  @Binding var selection: Value
  let fit: Bool
  /// Segments in rows, each as wide as its whole title.
  let wraps: Bool
  /// Accessibility identifier of each segment (UI tests find them by it).
  let identifier: String?
  /// Shows a choice made elsewhere: no segment can be tapped.
  var readOnly = false
  /// The one thumb, moved from segment to segment.
  @Namespace private var thumb
  @Environment(\.colorScheme) private var scheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(
    options: [Option], selection: Binding<Value>, fit: Bool = false, wraps: Bool = false, identifier: String? = nil
  ) {
    self.options = options
    _selection = selection
    self.fit = fit
    self.wraps = wraps
    self.identifier = identifier
  }

  /// A choice made elsewhere, only shown: `shown` raised (a value of no option raises none).
  public init(options: [Option], shown: Value) {
    self.init(options: options, selection: .constant(shown))
    readOnly = true
  }

  public init(
    options: [(value: Value, title: Text)], selection: Binding<Value>, fit: Bool = false, wraps: Bool = false,
    identifier: String? = nil
  ) {
    self.init(options: options.map { Option($0.value, title: $0.title) }, selection: selection, fit: fit,
      wraps: wraps, identifier: identifier)
  }

  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: SegmentSwitchLook.radius, style: .continuous)
    let layout = wraps ? AnyLayout(ChipFlow(spacing: Tokens.Space.xs)) : AnyLayout(HStackLayout(spacing: Tokens.Space.xs))
    layout {
      ForEach(Array(options.enumerated()), id: \.offset) { _, option in
        segment(option)
      }
    }
    .padding(SegmentSwitchLook.padding)
    .frame(maxWidth: wraps ? .infinity : nil, alignment: .leading)
    .background(Palette.segmentTrack, in: shape)
    .overlay(shape.strokeBorder(Palette.separator, lineWidth: Tokens.Stroke.thin))
    .fixedSize(horizontal: fit, vertical: false)
    // One group holding its segments: a label given to the switch names the group, and each
    // segment keeps its own title (VoiceOver reads "Dark, selected" inside "Theme").
    .accessibilityElement(children: .contain)
    .animation(reduceMotion ? nil : Tokens.Motion.quick, value: selection)
    // The switch moves as one piece: when the screen around it changes in the same transaction,
    // its segments' titles never glide from their old places while the track has moved.
    .geometryGroup()
    #if os(iOS)
    // A light tick on each change of segment, as the system's segmented control gives.
    .sensoryFeedback(.selection, trigger: selection)
    #endif
  }

  @ViewBuilder
  private func segment(_ option: Option) -> some View {
    let chosen = option.value == selection
    if readOnly {
      face(option, chosen: chosen)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? [.isSelected] : [])
    } else {
      Button {
        selection = option.value
      } label: {
        face(option, chosen: chosen)
          // The tap area reaches over and under the drawn segment, up to a full touch target.
          .padding(.vertical, SegmentSwitchLook.reach)
          .contentShape(Rectangle())
          .padding(.vertical, -SegmentSwitchLook.reach)
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(chosen ? [.isSelected] : [])
      .accessibilityIdentifier(identifier ?? "")
    }
  }

  private func face(_ option: Option, chosen: Bool) -> some View {
    let tile = RoundedRectangle(cornerRadius: SegmentSwitchLook.segmentRadius, style: .continuous)
    let locked = option.locked && !chosen
    return HStack(spacing: SegmentSwitchLook.glyphGap) {
      if locked {
        Image(systemName: SegmentSwitchLook.lockSymbol)
      }
      if let glyph = option.glyph {
        DesignGlyphView(glyph, side: SegmentSwitchLook.glyph)
      }
      option.title
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: fit || wraps, vertical: true)
    }
    .font(chosen ? Tokens.Typography.segment : Tokens.Typography.segmentIdle)
    .foregroundStyle(chosen ? Palette.textPrimary : locked ? Palette.textQuaternary : Palette.textTertiary)
    .padding(.horizontal, Tokens.Space.m)
    .padding(.vertical, Tokens.Space.xs)
    .frame(maxWidth: fit || wraps ? nil : .infinity, minHeight: SegmentSwitchLook.minHeight)
    .background {
      if chosen {
        let dark = scheme == .dark
        tile.fill(Palette.segmentThumb)
          .overlay {
            tile.strokeBorder(dark ? Palette.onTile.opacity(SegmentSwitchLook.edgeDark)
              : Palette.segmentShadow.opacity(SegmentSwitchLook.edgeLight), lineWidth: Tokens.Stroke.thin)
          }
          .shadow(color: Palette.segmentShadow.opacity(dark ? SegmentSwitchLook.shadowDark : SegmentSwitchLook.shadowLight),
            radius: SegmentSwitchLook.shadowRadius, x: 0, y: SegmentSwitchLook.shadowDrop)
          .shadow(color: Palette.segmentShadow.opacity(dark ? SegmentSwitchLook.contactDark
            : SegmentSwitchLook.contactLight), radius: SegmentSwitchLook.contactRadius, x: 0, y: SegmentSwitchLook.shadowDrop)
          .matchedGeometryEffect(id: SegmentSwitchLook.thumbID, in: thumb)
          // The thumb moves, it never fades out in one segment and in at the next.
          .transition(.identity)
      } else if locked {
        tile.strokeBorder(Palette.separatorStrong,
          style: StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dashFine))
      }
    }
  }
}

/// `SegmentSwitch`'s look (a generic type cannot keep static constants of its own): the boards'
/// `.u-seg`.
enum SegmentSwitchLook {
  /// Corner radius of the track, in points.
  static let radius: CGFloat = 12
  /// Corner radius of the chosen segment, in points.
  static let segmentRadius: CGFloat = 9
  /// The track's padding around the segments, in points.
  static let padding: CGFloat = 3
  /// Side of a segment's glyph, in points.
  static let glyph: CGFloat = 12
  /// Gap between a segment's glyph and its title, in points.
  static let glyphGap: CGFloat = 6
  /// The thumb's two shadows, both dropped `shadowDrop` points: a soft one (blur radius, strength
  /// in light and dark) and a tight contact one under its edge.
  static let shadowRadius: CGFloat = 1.5
  static let shadowDrop: CGFloat = 1
  static let shadowLight = 0.16
  static let shadowDark = 0.45
  static let contactRadius: CGFloat = 0.5
  static let contactLight = 0.06
  static let contactDark = 0.3
  /// The thumb's inner hairline: white in dark, the shadow's ink in light, at these strengths.
  static let edgeDark = 0.1
  static let edgeLight = 0.08
  /// Identifier of the one thumb that slides between segments.
  static let thumbID = "thumb"
  /// Symbol before the title of an option that cannot be picked here (`Option.locked`).
  static let lockSymbol = "lock.fill"
  #if os(iOS)
  /// Least height of a segment, in points (`.u-seg`; 28 on the Mac, `.u-seg.mac`).
  static let minHeight: CGFloat = 32
  /// How far a segment's tap area reaches above and below it, so it answers over
  /// `Size.touchTarget`.
  static let reach = (Tokens.Size.touchTarget - minHeight) / 2
  #else
  /// Least height of a segment, in points (`.u-seg.mac`).
  static let minHeight: CGFloat = 28
  /// The Mac clicks the drawn segment only.
  static let reach: CGFloat = 0
  #endif
}
