import Testing
@testable import TickrDesign
import UIKit

/// Which gestures run beside a finger on a floating notice.
@MainActor
struct NoticeGestureTests {
  @Test("Only a scroll view's own pan runs beside a touch on a notice")
  func scrollPanOnly() {
    let list = UIScrollView()
    let tap = UITapGestureRecognizer()
    let hold = UILongPressGestureRecognizer()
    let pan = UIPanGestureRecognizer()
    list.addGestureRecognizer(tap)
    list.addGestureRecognizer(pan)
    UIView().addGestureRecognizer(hold)
    #expect(NoticeTouch.scrolls(list.panGestureRecognizer))
    #expect(!NoticeTouch.scrolls(tap) && !NoticeTouch.scrolls(hold) && !NoticeTouch.scrolls(pan))
  }
}
