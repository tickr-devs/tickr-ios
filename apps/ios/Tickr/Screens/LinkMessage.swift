import SwiftUI
import TickrDesign
import TickrKit
import UIKit

extension EnvironmentValues {
  /// The screen's bar has room for what it says of the link and of the bot (`ScreenBar`): the page
  /// then says nothing itself (`PageLinkMessage`).
  @Entry var linkMessageFits = true
}

/// What a screen's bar says while the bot is not fine, in the empty place of its row, so the page
/// never moves when it comes or goes: Home's alarm about the bot as a red pill on one line, else the
/// link's state. Home has the state in its wordmark's place and the alarm as its headline.
struct LinkMessage: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openURL) private var openURL
  /// The screen repeats Home's alarm (every tab but Home).
  let alarms: Bool

  /// Whether it has something to say.
  static func speaks(_ model: AppModel, alarms: Bool) -> Bool {
    (alarms && model.alarmsEverywhere) || model.connectionMessage != nil
  }

  /// Whether a message `width` wide fits the bar of a screen `page` wide (nil: not laid out yet)
  /// whole, beside what stands at the bar's ends and the `buttons` points of an iPad window's own
  /// buttons. At the accessibility sizes it wraps and is taller than a bar.
  static func fits(
    _ width: CGFloat, beside ends: [CGFloat], in page: CGFloat?, besides buttons: CGFloat = 0, at size: DynamicTypeSize
  ) -> Bool {
    guard !size.isAccessibilitySize else { return false }
    guard let page else { return true }
    let taken = ends.filter { $0 > 0 }.reduce(0) { $0 + $1 + Tokens.Space.s }
    return width + taken <= page - buttons - Tokens.Space.l - Tokens.Space.l
  }

  var body: some View {
    // Of the two the alarm is seen.
    let alarmed = alarms && model.alarmsEverywhere
    ConnectionPresenter(alarmed ? nil : model.connectionMessage, popover: false, tryNow: { await model.tryNow() },
      signIn: { await model.signOut() }, openSettings: { ConnectionPrompt.openSettings(openURL) },
      face: { ConnectionTitle($0) }, idle: { if alarmed { BotDownPill(place: .bar) } })
  }

  /// The message laid out and not drawn: its width says whether the bar has room for it.
  struct Room: View {
    @Environment(AppModel.self) private var model
    let alarms: Bool

    var body: some View {
      Group {
        if alarms, model.alarmsEverywhere {
          BotDownPill.face(model.headline, place: .bar)
        } else if let message = model.connectionMessage {
          ConnectionTitle(message)
        } else {
          Color.clear.frame(width: 0, height: 0)
        }
      }
      .fixedSize()
      .hidden()
    }
  }
}

/// The same at the top of the page where the bar has no room for it (a large text size, a long
/// message on a narrow screen).
struct PageLinkMessage: View {
  @Environment(\.linkMessageFits) private var barSays
  let alarms: Bool

  var body: some View {
    if !barSays {
      ConnectionPrompt()
      if alarms { BotDownPill() }
    }
  }
}

/// The link to the bot while it is not fine (TickrKit `ConnectionState`) at the top of a page, on the
/// Chart tab and where a bar has no room (`PageLinkMessage`): the state as a title
/// ("Connecting…", "showing 10:42"; board PSockConn, variant D) over the last known data, and the
/// Connection sheet a tap away; nothing while the link is fine. Commands stay off while it shows (`canCommand`).
struct ConnectionPrompt: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openURL) private var openURL

  var body: some View {
    ConnectionPresenter(model.connectionMessage, popover: false, tryNow: { await model.tryNow() },
      signIn: { await model.signOut() }, openSettings: { Self.openSettings(openURL) },
      face: { ConnectionTitle($0) })
    .rise()
  }

  /// Opens this app's page in Settings, the way to Wi-Fi and mobile data.
  static func openSettings(_ openURL: OpenURLAction) {
    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
    openURL(url)
  }
}

/// Home's headline on every other tab while open positions have no bot watching them (board
/// PUnattended) or one of them has no stop (board PNoStop): the same pill with a chevron, and a
/// press opens Home, where they and Start bot are. Nothing otherwise.
struct BotDownPill: View {
  /// Where it stands.
  enum Place {
    /// At the top of a page, the title over the detail; one line in landscape, where height is short.
    case page
    /// In a bar's row or the whole-screen chart's one line: the title alone, on one line.
    case bar, chartLine
  }

  @Environment(AppModel.self) private var model
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  var place = Place.page

  var body: some View {
    if model.alarmsEverywhere {
      Button {
        model.selectedTab = .home
      } label: {
        Self.face(model.headline, place: place, landscape: verticalSizeClass == .compact)
      }
      .buttonStyle(.glyph)
      .accessibilityIdentifier(AccessibilityID.botDown)
      .rise()
    }
  }

  static func face(_ headline: Headline, place: Place, landscape: Bool = false) -> HeadlineBanner {
    HeadlineBanner(headline.text, detail: place == .page ? headline.detail : nil, tone: headline.tone,
      alarm: headline.severity == .alarm, pulse: AnyHashable(headline.pulse),
      arrangement: landscape || place == .bar ? .inline : .stacked)
      .leading()
  }
}
