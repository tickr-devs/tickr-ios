import SwiftUI
import TickrDesign
import UIKit

/// Pull-to-refresh with the design's own ring (owner's pick, p-refresh v220) over the system's
/// refresh behaviour, which the screens keep (`.refreshable`): the system's spinner is hidden
/// (`hideSystemSpinner()`), and the ring (`RefreshRing`) stands centred in the gap the pull
/// opens under the bar, its arc filling with the pull, then turning while the refresh runs.
/// Apply it on the scroll view or form itself, before the screen's `.refreshable`: it wraps that
/// action to know when the refresh runs. A screen without a refresh action is left as it is.
struct PullRefresh: ViewModifier {
  @Environment(\.refresh) private var refresh
  /// How far the content stands below its resting top, in points (UIKit's refresh inset counted
  /// as rest while it refreshes, measured with the system bar shown).
  @State private var pull: CGFloat = 0
  @State private var refreshing = false

  func body(content: Content) -> some View {
    if let refresh {
      content
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
          max(-(geometry.contentOffset.y + geometry.contentInsets.top), 0)
        } action: { _, new in
          pull = new
        }
        .refreshable {
          refreshing = true
          await refresh()
          refreshing = false
        }
        .overlay(alignment: .top) {
          let gap = PullRefreshGap.gap(pull: pull, refreshing: refreshing)
          if gap > 0 {
            RefreshRing(fill: refreshing ? nil : PullRefreshGap.fill(pull: pull))
              .offset(y: PullRefreshGap.ringTop(gap: gap))
              .allowsHitTesting(false)
          }
        }
    } else {
      content
    }
  }
}

/// Where the pull-to-refresh ring stands, from the pull: pure, so the tests check it.
enum PullRefreshGap {
  /// The gap under the bar, in points: the pull, plus UIKit's refresh inset while it refreshes.
  static func gap(pull: CGFloat, refreshing: Bool) -> CGFloat {
    pull + (refreshing ? Tokens.Loading.refreshInset : 0)
  }

  /// The arc's share of the ring while the finger pulls: full where the refresh starts.
  static func fill(pull: CGFloat) -> Double {
    Double(min(max(pull / Tokens.Loading.refreshTrigger, 0), 1))
  }

  /// The ring's top, centred in the gap; at the gap's top while the gap is smaller than the ring.
  static func ringTop(gap: CGFloat) -> CGFloat {
    max((gap - Tokens.Loading.refreshSpinner) / 2, 0)
  }
}

extension View {
  /// The design's pull-to-refresh ring over the screen's `.refreshable` (`PullRefresh`).
  func pullRefreshRing() -> some View { modifier(PullRefresh()) }
}

/// The system's refresh spinner, hidden: the screens show the design's ring (`PullRefresh`) in its
/// place. Set once at launch, on the appearance of every refresh control.
enum SystemRefreshIndicator {
  @MainActor static func hide() {
    UIRefreshControl.appearance().tintColor = .clear
  }
}
