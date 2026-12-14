import SwiftUI
import TickrKit

/// A row that scrolls slowly to the left in a loop, faded at both ends, paused when `moving` is
/// false or Reduce Motion is on; then it is an ordinary horizontal scroll view. While a finger
/// presses it (on the Mac, while the pointer is over it) it stands still where it is, so a line
/// can be read whole, and moves on from there when let go. `onTap` gets the place in the row
/// (points from its leading edge) a tap or click landed on, moving or still.
///
/// The row is drawn into a picture once per change of `content` (or of appearance) and Core
/// Animation scrolls it (`MarqueeLayer`), so the scroll costs the app nothing per frame. Hover
/// help on the scrolling row is not shown; VoiceOver reads the live row.
public struct Marquee<Row: View>: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.displayScale) private var displayScale
  @Environment(\.locale) private var locale
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.colorSchemeContrast) private var contrast
  @State private var picture: [CGImage] = []
  /// Width of the live row, in points: what the picture's tiles cover.
  @State private var rowWidth: CGFloat = 0
  /// Whether the pointer is over the strip (the Mac's hover).
  @State private var hovered = false
  /// Whether a finger presses the strip; false again when the touch ends or moves off into a
  /// scroll of the page.
  @State private var pressed = false
  /// Where a tap reads the scrolling row's place.
  @State private var reading = MarqueeReading()
  let moving: Bool
  /// What the row shows; a change draws the picture again.
  let content: AnyHashable
  /// Points per second.
  let speed: Double
  let onTap: ((CGFloat) -> Void)?
  let row: Row

  public init(
    moving: Bool = true, content: AnyHashable, speed: Double = Tokens.Motion.tickerSpeed,
    onTap: ((CGFloat) -> Void)? = nil, @ViewBuilder row: () -> Row
  ) {
    self.moving = moving
    self.content = content
    self.speed = speed
    self.onTap = onTap
    self.row = row()
  }

  /// Everything the picture depends on.
  private struct PictureKey: Hashable {
    let content: AnyHashable
    let scheme: ColorScheme
    let scale: CGFloat
    let locale: Locale
    let typeSize: DynamicTypeSize
    let contrast: ColorSchemeContrast
    let width: CGFloat
  }

  public var body: some View {
    Group {
      if moving && !reduceMotion {
        ZStack(alignment: .leading) {
          // The live row, invisible: it gives the strip its height and the picture its width.
          row.fixedSize().hidden()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
          if !picture.isEmpty {
            MarqueeLayer(tiles: picture, scale: displayScale, speed: speed, paused: hovered || pressed,
              reading: reading)
              .accessibilityRepresentation { row }
          }
        }
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        // A press, not a drag: a drag gesture (even simultaneous) kept a vertical swipe that began
        // on the strip from scrolling the page. A press that moves is cancelled and the page
        // scrolls; its least duration is infinite, so it never completes and holds for as long as
        // the finger.
        .onLongPressGesture(minimumDuration: .infinity, perform: {}, onPressingChanged: { pressed = $0 })
        // A tap beside the hold: the place under it in the row as drawn now.
        .simultaneousGesture(SpatialTapGesture().onEnded { tap in
          onTap?(reading.rowX(at: tap.location.x, width: rowWidth))
        }, isEnabled: onTap != nil)
        // The strip that stops moving (the bot stops, the status goes stale) under the pointer or a
        // finger hears no end of the hover or press: it must not come back held.
        .onDisappear {
          hovered = false
          pressed = false
        }
        // minWidth 0: the strip takes the width it is offered, never the width of its row
        // (else it widens the whole screen and pushes everything else off the sides).
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .clipped()
        .task(id: pictureKey) { draw() }
      } else {
        ScrollView(.horizontal) {
          row
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { place in onTap?(place.x) }
        }
          .withoutScrollIndicators()
      }
    }
    .mask(LinearGradient(
      stops: [.init(color: .clear, location: 0), .init(color: .black, location: MarqueeLayout.fadeEdge),
        .init(color: .black, location: 1 - MarqueeLayout.fadeEdge), .init(color: .clear, location: 1)],
      startPoint: .leading, endPoint: .trailing))
    .accessibilityElement(children: .combine)
  }

  private var pictureKey: PictureKey {
    PictureKey(
      content: content, scheme: colorScheme, scale: displayScale, locale: locale, typeSize: typeSize,
      contrast: contrast, width: rowWidth)
  }

  /// Draws the row into the picture the layer scrolls. A renderer does not inherit the screen's
  /// environment, so what the row's look depends on is passed in. Increased contrast cannot be
  /// set on a view (it is read-only), so a change of it only redraws; the palette has one value
  /// per appearance.
  private func draw() {
    let key = pictureKey
    let pictures = Container.shared.marqueePictures()
    if let kept = pictures.tiles(for: key) {
      picture = kept
      return
    }
    picture = MarqueeTiles.render(
      row.environment(\.colorScheme, colorScheme)
        .environment(\.locale, locale)
        .environment(\.dynamicTypeSize, typeSize),
      width: rowWidth, scale: displayScale)
    if !picture.isEmpty { pictures.keep(picture, for: key) }
  }
}

/// The pictures drawn last, by everything they depend on (`Marquee.PictureKey`): a strip that
/// comes back on screen (a screen picked again in the sidebar or the tab bar builds its views
/// anew, and its state with them) shows the picture it had at once instead of drawing the whole
/// row again, which took most of a screen switch on a long row. One for the app
/// (`Container.marqueePictures`).
@MainActor
public final class MarqueePictures {
  /// Pictures kept at most: one per strip on screen in every appearance a switch meets, with room
  /// to spare; the oldest goes first.
  static let capacity = 8
  private var kept: [(key: AnyHashable, tiles: [CGImage])] = []

  public init() {}

  func tiles(for key: AnyHashable) -> [CGImage]? {
    kept.first { $0.key == key }?.tiles
  }

  func keep(_ tiles: [CGImage], for key: AnyHashable) {
    kept.removeAll { $0.key == key }
    kept.append((key, tiles))
    if kept.count > Self.capacity { kept.removeFirst(kept.count - Self.capacity) }
  }
}

extension Container {
  /// The marquees' kept pictures (`MarqueePictures`), shared by every strip of the app.
  @MainActor
  public var marqueePictures: Factory<MarqueePictures> {
    self { MarqueePictures() }.cached
  }
}

/// A long row drawn as several pictures side by side. A renderer draws a picture wider than its
/// largest texture as blank (an iPhone's ticker at @3x passed 8,192 pixels and showed nothing,
/// 2026-11-15), so no tile is wider than `maxPixels`.
enum MarqueeTiles {
  /// Widest tile, in pixels: well under the 8,192-pixel texture limit a renderer met on iPhone.
  static let maxPixels: CGFloat = 4096

  /// Where each tile starts in the row and how wide it is, in points. Every tile but the last is
  /// a whole number of points, so the tiles meet on pixel edges at any whole display scale.
  static func spans(width: CGFloat, scale: CGFloat) -> [(x: CGFloat, width: CGFloat)] {
    guard width > 0, scale > 0 else { return [] }
    let step = max(1, (maxPixels / scale).rounded(.down))
    return stride(from: 0, to: width, by: step).map { x in (x: x, width: min(step, width - x)) }
  }

  /// The row (laid out at its ideal size) as tiles at `scale` pixels per point, left to right.
  /// Empty when the row has no width yet or a tile could not be drawn.
  @MainActor
  static func render(_ row: some View, width: CGFloat, scale: CGFloat) -> [CGImage] {
    var tiles: [CGImage] = []
    for span in spans(width: width, scale: scale) {
      let renderer = ImageRenderer(
        content: row.fixedSize()
          .offset(x: -span.x)
          .frame(width: span.width, alignment: .leading)
          .clipped())
      renderer.scale = scale
      guard let tile = renderer.cgImage else { return [] }
      tiles.append(tile)
    }
    return tiles
  }
}

private enum MarqueeLayout {
  /// Share of a marquee's width that fades out at each end.
  static let fadeEdge = 0.06
}
