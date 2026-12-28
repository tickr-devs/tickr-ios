import SwiftUI
import TickrDesign
import TickrKit
import UIKit

/// Where a screen's message about the link and the bot stands (`ScreenBar`).
struct LinkMessagePlace {
  /// The bar has room for it: the page then says nothing itself (`PageLinkMessage`).
  var inBar = true
  /// The Connection sheet is open. The place stays until it closes: the sheet belongs to the message.
  var sheetOpen = false
  /// Told when the sheet opens and when it has closed.
  var opened: @MainActor (Bool) -> Void = { _ in }
}

extension EnvironmentValues {
  @Entry var linkMessagePlace = LinkMessagePlace()
}

/// What a screen's bar says while the bot is not fine, in the empty place of its row, so the page
/// never moves when it comes or goes: Home's alarm about the bot as a red pill on one line, else the
/// link's state. Home has the state in its wordmark's place and the alarm as its headline.
struct LinkMessage: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openURL) private var openURL
  /// The screen repeats Home's alarm (every tab but Home, and Risk).
  let alarms: Bool
  /// Told when the Connection sheet opens and when it has closed.
  let opened: @MainActor (Bool) -> Void

  /// What there is to say.
  enum Said: Equatable {
    /// Home's alarm about the bot (`BotDownPill`).
    case alarm
    case link(ConnectionMessage)

    /// Of the two the alarm is seen; nil for neither.
    static func of(alarm: Bool, link: ConnectionMessage?) -> Said? { alarm ? .alarm : link.map(Said.link) }

    /// On a screen that repeats Home's alarm when `alarms`.
    @MainActor static func of(_ model: AppModel, alarms: Bool) -> Said? {
      of(alarm: alarms && model.alarmsEverywhere, link: model.connectionMessage)
    }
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
    // The link's state goes in as it is, also under the alarm: an open sheet would take none for "Connected".
    let alarmed = Said.of(model, alarms: alarms) == .alarm
    ConnectionPresenter(model.connectionMessage, covered: alarmed, popover: false, tryNow: { await model.tryNow() },
      signIn: { await model.signOut() }, openSettings: { ConnectionPrompt.openSettings(openURL) }, opened: opened,
      face: { ConnectionTitle($0) }, idle: { if alarmed { BotDownPill(place: .bar) } })
  }

  /// The message laid out and not drawn: its width says whether the bar has room for it.
  struct Room: View {
    @Environment(AppModel.self) private var model
    let alarms: Bool

    var body: some View {
      Group {
        switch Said.of(model, alarms: alarms) {
        case .alarm: BotDownPill.face(model.headline, place: .bar)
        case .link(let message): ConnectionTitle(message)
        case nil: Color.clear.frame(width: 0, height: 0)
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
  @Environment(\.linkMessagePlace) private var place
  let alarms: Bool

  var body: some View {
    if !place.inBar {
      ConnectionPrompt()
      if alarms { BotDownPill() }
    }
  }
}

/// The same as a pushed form's first row, on the screen's own ground; no row while there is nothing
/// to say.
struct FormLinkMessage: View {
  @Environment(AppModel.self) private var model
  @Environment(\.linkMessagePlace) private var place

  var body: some View {
    if !place.inBar, model.connectionMessage != nil || place.sheetOpen {
      Section {
        PageLinkMessage(alarms: false)
          .listRowInsets(EdgeInsets())
          .listRowBackground(Color.clear)
      }
    }
  }
}

/// The link to the bot while it is not fine (TickrKit `ConnectionState`) at the top of a page, on the
/// Chart tab and where a bar has no room (`PageLinkMessage`): the state as a title
/// ("Connecting…", "showing 10:42"; board PSockConn, variant D) over the last known data, and the
/// Connection sheet a tap away; nothing while the link is fine. Commands stay off while it shows (`canCommand`).
struct ConnectionPrompt: View {
  @Environment(AppModel.self) private var model
  @Environment(\.linkMessagePlace) private var place
  @Environment(\.openURL) private var openURL

  var body: some View {
    ConnectionPresenter(model.connectionMessage, popover: false, tryNow: { await model.tryNow() },
      signIn: { await model.signOut() }, openSettings: { Self.openSettings(openURL) },
      opened: place.opened, face: { ConnectionTitle($0) })
    .rise()
  }

  /// Opens this app's page in Settings, the way to Wi-Fi and mobile data.
  static func openSettings(_ openURL: OpenURLAction) {
    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
    openURL(url)
  }
}

/// Home's headline on every other tab, and on Risk pushed over Home, while open positions have no bot watching them (board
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
  @Environment(\.dismiss) private var dismiss
  var place = Place.page

  var body: some View {
    if model.alarmsEverywhere {
      Button {
        // On the Home tab only a screen pushed over Home shows it: back to Home itself.
        if model.selectedTab == .home { dismiss() } else { model.selectedTab = .home }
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
