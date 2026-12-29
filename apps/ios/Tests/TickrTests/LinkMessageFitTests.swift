import SwiftUI
import Testing
@testable import Tickr
import TickrDesign
import TickrKit
import UIKit

/// What a screen's bar says of the link and of the bot stands in the bar's empty place, and at the top
/// of the page where the bar has no room for it whole.
@MainActor
@Suite struct LinkMessageFitTests {
  /// Widths of the narrowest iPhone and of the usual one, in points.
  private static let narrow: CGFloat = 375
  private static let usual: CGFloat = 402
  /// About what an iPad window's buttons take in the corner, in points.
  private static let buttons: CGFloat = 80
  /// The alarm's words for a silent bot, in each language.
  private static let alarms = [
    (Locale(identifier: "en_US"), "Bot isn’t answering"), (Locale(identifier: "es_US"), "El bot no responde"),
  ]

  private func words(_ resource: LocalizedStringResource, _ locale: Locale) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }

  private func width(_ view: some View, _ locale: Locale) -> CGFloat {
    UIHostingController(rootView: view.fixedSize().environment(\.dynamicTypeSize, .large)
      .environment(\.locale, locale))
      .sizeThatFits(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)).width
  }

  private func pill(_ words: String, _ locale: Locale) -> CGFloat {
    let headline = Headline(text: words, severity: .alarm)
    return width(BotDownPill.face(headline, place: .bar), locale)
  }

  @Test("After a message the bar's centre stays empty until the large title has folded into it")
  func centreAfterAMessage() {
    let empty = ScreenBarMetrics.keepsCentreEmpty
    #expect(empty(false, true, false) && empty(false, true, true), "while it speaks")
    #expect(empty(true, false, false), "over an unscrolled page")
    #expect(!empty(true, false, true), "scrolled, the title is the bar's")
    #expect(!empty(false, false, false) && !empty(false, false, true), "without a message the system's")
  }

  @Test("A large title never stands over an empty centre where the clock is beside the screens")
  func titleBesideTheClock() {
    #expect(ScreenBarMetrics.titleMode(own: false, empty: true, clockBeside: true) == .inline)
    #expect(ScreenBarMetrics.titleMode(own: false, empty: false, clockBeside: true) == .large, "no message")
    #expect(ScreenBarMetrics.titleMode(own: false, empty: true, clockBeside: false) == .large, "the page keeps still")
    #expect(ScreenBarMetrics.titleMode(own: true, empty: false, clockBeside: false) == .inline)
  }

  @Test("The title has folded once the bar is shorter by its row, at once and also at rest there")
  func fold() {
    let open: CGFloat = 168
    let fold = TitleFold()
    // A bar laid out before its large title is in it.
    fold.measured(bar: open - ScreenBarMetrics.titleFold, page: Self.usual)
    for bar in stride(from: open, to: open - ScreenBarMetrics.titleFold, by: -1) {
      fold.measured(bar: bar, page: Self.usual)
      #expect(!fold.folded || bar == open - ScreenBarMetrics.titleFold + 1)
    }
    fold.measured(bar: open - ScreenBarMetrics.titleFold, page: Self.usual)
    #expect(fold.folded)
    fold.measured(bar: open, page: Self.usual)
    #expect(!fold.folded, "back at the top")
    fold.measured(bar: open - ScreenBarMetrics.titleFold, page: Self.narrow)
    #expect(!fold.folded, "a turned page says nothing yet")
    fold.moved(past: true)
    #expect(fold.folded, "but it is scrolled")
  }

  @Test("A silent bot's alarm fits the bar beside Close all, off then, in both languages")
  func besideCloseAll() {
    for (locale, alarm) in Self.alarms {
      let short = Text(verbatim: words(CommandCardText.closeAllShort, locale))
      let done = Text(verbatim: words(CommandCardText.closeAllDone, locale))
      let card = ActionCard(short, done: done, consequence: short, symbol: Symbols.failure, tone: .loss,
        press: .hold(seconds: Tokens.Hold.closeAllSeconds), compact: short) {}
      let closeAll = width(card.commandOff(true, .silent), locale)
      #expect(closeAll < width(CompactCardRoom(short, done: done), locale), "off it hugs its title")
      #expect(width(card.commandOff(true, .closing), locale) > closeAll, "while the bot sells it keeps its room")
      #expect(LinkMessage.fits(pill(alarm, locale), beside: [0, closeAll], in: Self.usual, at: .large),
        "\(locale.identifier)")
    }
  }

  @Test("It fits beside the way back of a pushed screen on the narrowest iPhone")
  func besideBack() {
    for (locale, alarm) in Self.alarms {
      let back = width(Button {} label: { BackCapsule(L10n.Settings.title) }.buttonStyle(.backCapsule), locale)
      #expect(LinkMessage.fits(pill(alarm, locale), beside: [back, 0], in: Self.narrow, at: .large),
        "\(locale.identifier)")
    }
  }

  @Test("Both margins, a gap to each end and an iPad window's buttons are counted; large text never fits")
  func rule() {
    let room = Self.narrow - 2 * Tokens.Space.l
    #expect(LinkMessage.fits(room, beside: [0, 0], in: Self.narrow, at: .large))
    #expect(!LinkMessage.fits(room, beside: [1, 0], in: Self.narrow, at: .large))
    #expect(LinkMessage.fits(room - 1 - Tokens.Space.s, beside: [1, 0], in: Self.narrow, at: .large))
    #expect(!LinkMessage.fits(room, beside: [0, 0], in: Self.narrow, besides: Self.buttons, at: .large))
    #expect(LinkMessage.fits(room, beside: [0, 0], in: nil, at: .large), "not laid out yet")
    #expect(!LinkMessage.fits(1, beside: [0, 0], in: Self.usual, at: .accessibility1), "it wraps, taller than a bar")
  }
}
