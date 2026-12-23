import SwiftUI

/// Keeps a form's row where it stands on the screen while cards come and go above it. The form's
/// own collection view is corrected: `ScrollViewProxy.scrollTo` leaves its offset as it is while
/// the form lays such a change out. Mark the row with `RowPlaceMarker`.
@MainActor
final class RowPlace: NSObject {
  /// How long a hold lasts, in seconds: the new cards arrive within it, the last ones with a read's
  /// answer. A change of the page after that is not the switch's.
  static let holdSeconds: TimeInterval = 5

  /// The row's marker, inside the row's cell; a cell built anew brings a new one.
  fileprivate weak var marker: UIView? { didSet { follow() } }
  private weak var list: UICollectionView?
  private var hold: RowHold?
  /// The list's size and offset, watched while the row is held: the layout changes both, in steps.
  private var watches: [NSKeyValueObservation] = []
  /// The room added under the content while it is too short to keep the row in its place, in points.
  private var room: CGFloat = 0
  private var end: Task<Void, Never>?

  /// Holds the row where it stands now, until a finger or anything else scrolls the page, or until
  /// `holdSeconds` have passed.
  func keep() {
    release()
    guard let list = marker?.enclosing(UICollectionView.self), let row = rowTop(in: list) else { return }
    self.list = list
    hold = RowHold(row: row, content: list.contentSize.height, offset: list.contentOffset.y)
    watches = [
      list.observe(\.contentSize) { [weak self] _, _ in MainActor.assumeIsolated { self?.follow() } },
      list.observe(\.contentOffset) { [weak self] _, _ in MainActor.assumeIsolated { self?.follow() } },
    ]
    // The list's own gesture: a Form reports no scroll phase to SwiftUI.
    list.panGestureRecognizer.addTarget(self, action: #selector(panned(_:)))
    end = Task { [weak self] in
      try? await Task.sleep(for: .seconds(Self.holdSeconds))
      if !Task.isCancelled { self?.release() }
    }
  }

  /// The row goes with the scroll again.
  private func release() {
    end?.cancel()
    end = nil
    hold = nil
    watches = []
    list?.panGestureRecognizer.removeTarget(self, action: #selector(panned(_:)))
    addRoom(0)
  }

  @objc private func panned(_ pan: UIPanGestureRecognizer) {
    if pan.state == .began { release() }
  }

  /// The top of the row's cell in the list's content, as the layout has it: the cell itself moves
  /// there later.
  private func rowTop(in list: UICollectionView) -> CGFloat? {
    guard let cell = marker?.enclosing(UICollectionViewCell.self),
      let path = list.indexPath(for: cell) else { return nil }
    return list.layoutAttributesForItem(at: path)?.frame.minY
  }

  /// Answers a change of the list: its layout moved the row, which goes back to its place at once, or
  /// something else scrolled the page, which ends the hold.
  private func follow() {
    guard let list, let row = rowTop(in: list) else { return }
    let inset = list.adjustedContentInset
    let step = hold?.step(row: row, content: list.contentSize.height, offset: list.contentOffset.y,
      page: .init(height: list.bounds.height, top: inset.top, bottom: inset.bottom - room))
    switch step {
    case .put(let offset, let room):
      addRoom(room)
      // Calls back here once, with nothing left to correct.
      list.contentOffset.y = offset
    case .end: release()
    case .rest, nil: break
    }
  }

  private func addRoom(_ points: CGFloat) {
    guard points != room else { return }
    list?.contentInset.bottom += points - room
    room = points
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
    /// The page was scrolled by something else than its layout (a tap on the status bar, VoiceOver).
    case end
  }

  /// The row's top below the list's, in points.
  private let held: CGFloat
  /// The row's top in the content, the content's height and the offset, as last seen.
  private var row: CGFloat
  private var content: CGFloat
  private var offset: CGFloat

  init(row: CGFloat, content: CGFloat, offset: CGFloat) {
    held = row - offset
    self.row = row
    self.content = content
    self.offset = offset
  }

  mutating func step(row: CGFloat, content: CGFloat, offset: CGFloat, page: Page) -> Step {
    let laidOut = abs(row - self.row) >= Self.leastMove || abs(content - self.content) >= Self.leastMove
    let scrolled = abs(offset - self.offset) >= Self.leastMove
    (self.row, self.content) = (row, content)
    guard laidOut || scrolled else { return .rest }
    guard laidOut else { return .end }
    // Never above the content's own top; past its end the page gets room for it.
    let place = max(row - held, -page.top)
    self.offset = place
    let last = content + page.bottom - page.height
    return .put(offset: place, room: max(place - max(last, -page.top), 0))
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
