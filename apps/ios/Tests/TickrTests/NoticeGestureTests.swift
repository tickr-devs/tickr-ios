import Testing
@testable import Tickr
@testable import TickrDesign
import UIKit

/// Which gestures run beside a finger on a floating notice, and what VoiceOver reads of it.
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

  @Test("VoiceOver reads the second line too: which positions were sold and what each made")
  func spokenWhole() {
    #expect(Notice("2 positions closed", detail: "MVLD, QRTZ", tone: .success).spoken == "2 positions closed. MVLD, QRTZ")
    #expect(Notice("Pause: done", tone: .success).spoken == "Pause: done")
  }
}
