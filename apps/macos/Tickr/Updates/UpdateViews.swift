import SwiftUI
import TickrDesign
import TickrKit

/// Sizes and symbols of the update views (mockup v233, boards MacUpdates, IOSUpdates, IPadUpdates).
enum UpdateLook {
  /// The download symbol: an app's rounded square with an arrow, never the app icon.
  static let symbol = "arrow.down.app"
  /// The card's close button.
  static let closeSymbol = "xmark"
  /// The hard block's symbol well and the card's glyph chip.
  static let well: CGFloat = 76
  static let wellRadius: CGFloat = 22
  static let chip = Tokens.Size.iconButtonCompact
  static let chipRadius: CGFloat = 9
  /// The widest the hard block's line and buttons get.
  static let blockWidth: CGFloat = 300
}

/// "Update required": shown in place of every screen when the bot no longer serves this build
/// (`AppUpdateGate`). One line, "Update" to the App Store or TestFlight, and "Check again", which
/// only reads the bot's minimum (never a command); a read that fails leaves the screen as it is.
public struct UpdateRequiredScreen: View {
  @Environment(\.openURL) private var openURL
  @State private var gate = Container.shared.appUpdateGate()
  @State private var updates = Container.shared.appUpdates()
  /// The bot to ask again.
  let endpoint: APIClient.Endpoint?

  public init(endpoint: APIClient.Endpoint?) {
    self.endpoint = endpoint
  }

  public var body: some View {
    VStack(spacing: Tokens.Space.l) {
      Image(systemName: UpdateLook.symbol)
        .font(Tokens.Typography.display)
        .foregroundStyle(Palette.info)
        .frame(width: UpdateLook.well, height: UpdateLook.well)
        .background(Palette.info.opacity(Tokens.Opacity.glow),
          in: RoundedRectangle(cornerRadius: UpdateLook.wellRadius, style: .continuous))
        .accessibilityHidden(true)
      Text(L10n.Updates.required)
        .font(Tokens.Typography.title)
        .foregroundStyle(Palette.textPrimary)
        .accessibilityAddTraits(.isHeader)
      Text(L10n.Updates.requiredLine)
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textSecondary)
      VStack(spacing: Tokens.Space.s) {
        Button {
          if let address = updates.installAddress { openURL(address) }
        } label: {
          Text(L10n.Updates.update).frame(maxWidth: .infinity)
        }
        .buttonStyle(.action(.primary, size: .large))
        Button {
          guard let endpoint else { return }
          Task { await gate.check(endpoint) }
        } label: {
          ZStack {
            Text(L10n.Updates.checkAgain).opacity(gate.checking ? .zero : 1)
            if gate.checking { Spinner() }
          }
          .frame(maxWidth: .infinity)
        }
        .buttonStyle(.action(.secondary, size: .large))
        .disabled(gate.checking || endpoint == nil)
      }
      .padding(.top, Tokens.Space.s)
    }
    .multilineTextAlignment(.center)
    .frame(maxWidth: UpdateLook.blockWidth)
    .padding(.horizontal, Tokens.Space.xl)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background { Palette.background.ignoresSafeArea() }
    .task { await updates.refresh() }
  }
}

/// "Version X is available" at the top of Overview, for an App Store build with a newer version:
/// the release notes' first line, a close button (hidden until a newer version) and "Update ›"
/// as the card's footer link, to the App Store page.
public struct UpdateAvailableCard: View {
  @Environment(\.openURL) private var openURL
  @State private var updates = Container.shared.appUpdates()

  public init() {}

  public var body: some View {
    if updates.showsCard, let release = updates.available {
      VStack(spacing: .zero) {
        HStack(alignment: .top, spacing: Tokens.Space.m) {
          Image(systemName: UpdateLook.symbol)
            .font(Tokens.Typography.symbol)
            .foregroundStyle(Palette.info)
            .frame(width: UpdateLook.chip, height: UpdateLook.chip)
            .background(Palette.info.opacity(Tokens.Opacity.glow),
              in: RoundedRectangle(cornerRadius: UpdateLook.chipRadius, style: .continuous))
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
            Text(L10n.Updates.available(release.version))
              .font(Tokens.Typography.button)
              .foregroundStyle(Palette.textPrimary)
            if let notes = release.notes {
              Text(verbatim: notes)
                .font(Tokens.Typography.callout)
                .foregroundStyle(Palette.textSecondary)
            }
          }
          .fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: .zero)
          Button {
            updates.dismissCard()
          } label: {
            Label { Text(L10n.Updates.dismiss) } icon: { Image(systemName: UpdateLook.closeSymbol) }
              .labelStyle(.iconOnly)
          }
          .buttonStyle(.icon(compact: true))
        }
        .padding(Tokens.Space.l)
        CardFooterLink(L10n.Updates.update) {
          if let address = updates.installAddress { openURL(address) }
        }
      }
      .tickrCard(tint: Palette.info)
    }
  }
}

/// Settings' version value: this build ("0.1 (12)"), and "Update available ›" to the App Store
/// page when a newer version is.
public struct AppVersionValue: View {
  @Environment(\.openURL) private var openURL
  @State private var updates = Container.shared.appUpdates()

  public init() {}

  public var body: some View {
    HStack(spacing: Tokens.Space.s) {
      Text(verbatim: updates.shownBuild ?? Format.missing)
        .font(Tokens.Typography.bodyMono)
      if updates.available != nil {
        Button {
          if let address = updates.installAddress { openURL(address) }
        } label: {
          HStack(spacing: Tokens.Space.xxs) {
            Text(L10n.Updates.updateAvailable)
            Chevron()
          }
        }
        .buttonStyle(.action(.ghost, size: .compact))
      }
    }
  }
}
