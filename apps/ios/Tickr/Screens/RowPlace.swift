import SwiftUI

/// Keeps a form's row where it stands on the screen while cards come and go above it. The form's
/// own collection view is corrected: `ScrollViewProxy.scrollTo` leaves its offset as it is while
/// the form lays such a change out. Mark the row with `RowPlaceMarker`.
@MainActor
final class RowPlace {
  /// The row's marker, inside the row's cell; a cell built anew brings a new one.
  fileprivate weak var marker: UIView? { didSet { follow() } }
  private weak var list: UICollectionView?
  private var hold: RowHold?
  /// The list's size and offset, watched while the row is held or room is left under the content:
  /// the layout changes both, in steps.
  private var watches: [NSKeyValueObservation] = []
  /// The room added under the content while it is too short to keep the row in its place, in points.
  private var room: CGFloat = 0

  /// Holds the row where it stands now, however late the new cards come, until a finger or anything
  /// else scrolls the page, or the page itself changes its height. Returns how much stands between
  /// the form's first section and the row, in points; nil without a row on screen.
  @discardableResult
  func keep() -> CGFloat? {
    guard let list = marker?.enclosing(UICollectionView.self), let row = rowTop(in: list) else { return nil }
    if list !== self.list { room = 0 }
    self.list = list
    hold = RowHold(row: row, content: list.contentSize.height, offset: list.contentOffset.y, page: page(of: list))
    watches = [
      list.observe(\.contentSize) { [weak self] _, _ in MainActor.assumeIsolated { self?.follow() } },
      list.observe(\.contentOffset) { [weak self] _, _ in MainActor.assumeIsolated { self?.follow() } },
    ]
    return max(row - firstSectionEnd(in: list), 0)
  }

  /// The bottom of the first section's last row in the list's content; its top without one.
  private func firstSectionEnd(in list: UICollectionView) -> CGFloat {
    guard list.numberOfSections > 0, list.numberOfItems(inSection: 0) > 0 else { return 0 }
    let last = IndexPath(item: list.numberOfItems(inSection: 0) - 1, section: 0)
    return list.layoutAttributesForItem(at: last)?.frame.maxY ?? 0
  }

  /// The top of the row's cell in the list's content, as the layout has it: the cell itself moves
  /// there later.
  private func rowTop(in list: UICollectionView) -> CGFloat? {
    guard let cell = marker?.enclosing(UICollectionViewCell.self),
      let path = list.indexPath(for: cell) else { return nil }
    return list.layoutAttributesForItem(at: path)?.frame.minY
  }

  private func page(of list: UICollectionView) -> RowHold.Page {
    let inset = list.adjustedContentInset
    return .init(height: list.bounds.height, top: inset.top, bottom: inset.bottom - room)
  }

  /// Answers a change of the list: its layout moved the row, which goes back to its place at once, or
  /// something else scrolled the page, which ends the hold.
  private func follow() {
    guard let list else { return }
    if list.isDragging { hold = nil }
    guard hold != nil else { return giveBack(list) }
    guard let row = rowTop(in: list) else { return }
    switch hold?.step(row: row, content: list.contentSize.height, offset: list.contentOffset.y, page: page(of: list)) {
    case .put(let offset, let room):
      setRoom(room)
      // Calls back here once, with nothing left to correct.
      list.contentOffset.y = offset
    case .end:
      hold = nil
      giveBack(list)
    case .rest, nil: break
    }
  }

  /// After the hold, takes away the room that is out of sight, so the page never jumps for it.
  private func giveBack(_ list: UICollectionView) {
    setRoom(RowHold.room(left: room, content: list.contentSize.height, offset: list.contentOffset.y, page: page(of: list)))
    if room == 0 { watches = [] }
  }

  private func setRoom(_ points: CGFloat) {
    guard points != room else { return }
    let added = points - room
    // First: the changed inset may call back.
    room = points
    list?.contentInset.bottom += added
  }
}

/// Where a held row belongs, and what a change of its list calls for.
struct RowHold: Equatable {
  /// The least move worth correcting, in points: less is the layout's rounding.
  static let leastMove: CGFloat = 1

  /// The list's own height and the insets of its content, in points.
  struct Page: Equatable {
    let height: CGFloat
    let top: CGFloat
    let bottom: CGFloat
  }

  enum Step: Equatable {
    /// Nothing moved the row.
    case rest
    /// The list's layout moved it: scroll to `offset`, with `room` more points under the content.
    case put(offset: CGFloat, room: CGFloat)
    /// The page was scrolled by something else than its layout (a finger, a tap on the status bar,
    /// VoiceOver), or has another height (the device was turned).
    case end
  }

  /// The row's top below the list's, in points.
  private let held: CGFloat
  /// The row's top in the content, the content's height, the offset and the top inset, as last seen.
  private var row: CGFloat
  private var content: CGFloat
  private var offset: CGFloat
  private var top: CGFloat
  /// The list's own height when the hold began, in points.
  private let height: CGFloat

  init(row: CGFloat, content: CGFloat, offset: CGFloat, page: Page) {
    held = row - offset
    self.row = row
    self.content = content
    self.offset = offset
    top = page.top
    height = page.height
  }

  mutating func step(row: CGFloat, content: CGFloat, offset: CGFloat, page: Page) -> Step {
    guard abs(page.height - height) < Self.leastMove else { return .end }
    // The bar's title opens and closes with the page's top and takes the offset along: that is
    // layout too.
    let laidOut = abs(row - self.row) >= Self.leastMove || abs(content - self.content) >= Self.leastMove
      || abs(page.top - top) >= Self.leastMove
    let scrolled = abs(offset - self.offset) >= Self.leastMove
    (self.row, self.content, top) = (row, content, page.top)
    guard laidOut || scrolled else { return .rest }
    guard laidOut else { return .end }
    // Never above the content's own top; past its end the page gets room for it.
    let place = max(row - held, -page.top)
    self.offset = place
    return .put(offset: place, room: max(place - Self.last(content: content, page: page), 0))
  }

  /// What stays of the room once the hold has ended: only the part on screen, never more than before.
  static func room(left room: CGFloat, content: CGFloat, offset: CGFloat, page: Page) -> CGFloat {
    min(room, max(offset - last(content: content, page: page), 0))
  }

  /// The furthest offset the content itself allows, in points.
  private static func last(content: CGFloat, page: Page) -> CGFloat {
    max(content + page.bottom - page.height, -page.top)
  }
}

/// Marks the row it stands behind as the one `place` keeps.
struct RowPlaceMarker: UIViewRepresentable {
  let place: RowPlace

  func makeUIView(context: Context) -> Marker { Marker(place: place) }

  func updateUIView(_ marker: Marker, context: Context) {}

  /// An empty view that tells `place` where it is each time it comes on screen.
  final class Marker: UIView {
    private let place: RowPlace

    init(place: RowPlace) {
      self.place = place
      super.init(frame: .zero)
      isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      if window != nil { place.marker = self }
    }
  }
}

extension UIView {
  /// The nearest view of `type` around this one.
  fileprivate func enclosing<Found: UIView>(_ type: Found.Type) -> Found? {
    sequence(first: self, next: \.superview).lazy.compactMap { $0 as? Found }.first
  }
}
