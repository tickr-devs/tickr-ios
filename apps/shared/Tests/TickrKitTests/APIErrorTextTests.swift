import Foundation
import Testing
@testable import TickrKit

/// An answer the app cannot read is an app and a bot from different releases: the person reads
/// that and what to do, never the field path or the word "contract". Tests read the English
/// default values.
@Suite struct APIErrorTextTests {
  @Test func unreadableAnswerSaysReinstallNotTheField() {
    let data = Data("{\"api_version\": 2}".utf8)
    do {
      _ = try Wire.decoder().decode(StatusResponseV1.self, from: data)
      Issue.record("a newer API version decoded")
    } catch {
      let detail = Wire.detail(error)
      #expect(detail.contains("api_version"))
      let text = ErrorText.text(APIError.unreadable(detail))
      #expect(text.contains("different releases"))
      #expect(!text.contains("api_version"))
      #expect(!text.contains("contract"))
    }
  }

  @Test("A failure of the link is told from the bot's answer: only the bot's own refusal is the card's")
  func linkFailure() {
    #expect(ErrorText.isLinkFailure(APIError.unreachable("lost")))
    #expect(ErrorText.isLinkFailure(APIError.offline("no network")))
    #expect(ErrorText.isLinkFailure(URLError(.networkConnectionLost)))
    #expect(ErrorText.isLinkFailure(UnsentRequest(URLError(.notConnectedToInternet))))
    #expect(!ErrorText.isLinkFailure(APIError.refused(status: 503, error: "unavailable", cause: "busy")))
    #expect(!ErrorText.isLinkFailure(APIError.unreadable("field")))
    #expect(!ErrorText.isLinkFailure(CancellationError()))
  }

  @Test("Only the link's failure keeps what a card shows, and only when there is something to keep")
  func keepsShown() {
    let lost = APIError.unreachable("lost")
    #expect(ErrorText.keepsShown(1, after: lost))
    #expect(!ErrorText.keepsShown(Int?.none, after: lost))
    #expect(!ErrorText.keepsShown(1, after: APIError.refused(status: 503, error: "unavailable", cause: "busy")))
  }

  @Test("A card of a day keeps only a document of the day that was read")
  func keepsShownOfTheDay() throws {
    struct Shown: DayDocument { let documentDay: WireDate }
    let (day, next) = (try WireDate("2026-11-16"), try WireDate("2026-11-17"))
    let lost = APIError.unreachable("lost")
    let refused = APIError.refused(status: 503, error: "unavailable", cause: "busy")
    let shown = Shown(documentDay: day)
    #expect(ErrorText.keepsShown(shown, of: day, after: lost))
    #expect(!ErrorText.keepsShown(shown, of: next, after: lost))
    #expect(!ErrorText.keepsShown(shown, of: day, after: refused))
    var read = CardRead()
    #expect(read.keeps(shown, of: day, after: lost) && !read.keeps(shown, of: day, after: refused))
    read.answered()
    #expect(read.keeps(shown, of: day, after: refused))
    #expect(!read.keeps(shown, of: next, after: refused) && !read.keeps(shown, of: next, after: lost))
  }
}
