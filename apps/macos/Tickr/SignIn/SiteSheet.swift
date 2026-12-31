import SwiftUI
import TickrDesign
import WebKit

/// A tickr.bot page in a sheet over the sign-in (boards PSUiPhoneForgot, PSUMacForgot): the site's
/// own page in a web view, the lock and the site's name over it, and Done to come back. The site
/// does the email link, the waits and the new factors; nothing of it passes through the app.
struct SiteSheet: View {
  let link: SiteLink
  @Environment(\.dismiss) private var dismiss
  /// The page, which loads only tickr.bot over https (`SiteOnly`), so the lock and the name over
  /// it are true of what is on screen.
  @State private var page = WebPage(navigationDecider: SiteOnly())

  /// SF Symbol before the site's name.
  static let lockSymbol = "lock.fill"

  var body: some View {
    NavigationStack {
      WebView(page)
        .onAppear { _ = page.load(URLRequest(url: link.url)) }
        .toolbar {
          ToolbarItem(placement: .principal) {
            Label {
              Text(verbatim: SiteLink.site.host() ?? "")
            } icon: {
              Image(systemName: Self.lockSymbol)
            }
            .labelStyle(.titleAndIcon)
            .font(Tokens.Typography.callout)
            .foregroundStyle(Palette.textSecondary)
          }
          ToolbarItem(placement: .confirmationAction) {
            Button { dismiss() } label: { Text(L10n.SignIn.done) }
          }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
    #if os(macOS)
    .frame(minWidth: SignInLayout.siteWidth, minHeight: SignInLayout.siteHeight)
    #endif
  }
}

/// Lets the sheet's page go only to tickr.bot over https; any other address is refused.
struct SiteOnly: WebPage.NavigationDeciding {
  func decidePolicy(
    for action: WebPage.NavigationAction, preferences: inout WebPage.NavigationPreferences
  ) async -> WKNavigationActionPolicy {
    SiteLink.allows(action.request.url) ? .allow : .cancel
  }
}
