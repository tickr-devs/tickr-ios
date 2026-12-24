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

  /// A command's notice, and a narrower one with a gap above it.
  static let command = CGRect(x: 40, y: 700, width: 300, height: 44)
  static let refusal = CGRect(x: 100, y: 648, width: 180, height: 44)

  private var both: NoticeTouch {
    var touch = NoticeTouch()
    touch.frames = ["command": Self.command, "refusal": Self.refusal]
    return touch
  }

  @Test("Only a touch on a notice's own shape is the notice's", arguments: [
    (CGPoint(x: 190, y: 720), "command"),
    (CGPoint(x: 190, y: 670), "refusal"),
    // Beside the narrower notice, between the two, and in the room beside the wider one.
    (CGPoint(x: 60, y: 670), nil),
    (CGPoint(x: 190, y: 696), nil),
    (CGPoint(x: 20, y: 720), nil),
  ])
  func claimed(point: CGPoint, notice: String?) {
    #expect(both.notice(at: point) == notice)
    #expect(NoticeTouch().notice(at: point) == nil, "no notice shows")
  }

  @Test("The notice under the finger follows it down and stays put while the list scrolls up; the other never moves")
  func follows() {
    var touch = both
    touch.begin(at: CGPoint(x: 190, y: 720))
    #expect(touch.held == "command")
    touch.drag(CGSize(width: 0, height: 30))
    #expect(touch.offset(of: "command") == 30 && touch.offset(of: "refusal") == 0)
    touch.drag(CGSize(width: 0, height: -30))
    #expect(touch.offset(of: "command") == 0)
    touch.release()
    #expect(touch.held == nil)
  }
}
