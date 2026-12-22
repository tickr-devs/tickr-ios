import CoreGraphics
import Testing

@testable import TickrDesign

/// What a finger on a floating notice does: a tap or a swipe down dismisses it, any other swipe is
/// the list's.
struct NoticeTouchTests {
  @Test("A tap and a swipe down dismiss; a swipe up, sideways or a short pull do not", arguments: [
    (CGSize(width: 0, height: 0), true),
    (CGSize(width: 3, height: -3), true),
    (CGSize(width: 0, height: 60), true),
    (CGSize(width: 0, height: 12), false),
    (CGSize(width: 0, height: -60), false),
    (CGSize(width: 60, height: 0), false)
  ])
  func dismissal(travel: CGSize, dismissed: Bool) {
    #expect(NoticeTouch.dismisses(travel) == dismissed)
  }

  @Test("The notice follows the finger down and stays put while the list scrolls up")
  func follows() {
    var touch = NoticeTouch()
    touch.drag(CGSize(width: 0, height: 30))
    #expect(touch.offset == 30)
    #expect(touch.touching)
    touch.drag(CGSize(width: 0, height: -30))
    #expect(touch.offset == 0)
  }
}
