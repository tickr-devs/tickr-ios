import SwiftUI
import TickrDesign
import TickrKit

/// The pages of Settings, in the design's order: the account, then what belongs to the bot, then
/// what belongs to this app. The broker's and the devices' pages open from the
/// account's and have no row of their own.
enum SettingsTab: String, CaseIterable, Identifiable {
  case account, broker, devices, status, trading, environment, notifications, storage, advanced, app

  var id: String { rawValue }

  /// The rows under "Bot" and under "This app".
  static let botTabs: [Self] = [.status, .trading, .environment, .notifications, .storage, .advanced]
  static let appTabs: [Self] = [.app]
  /// Every row of the list, top to bottom.
  static let rows: [Self] = [.account] + botTabs + appTabs
  /// The rows while nobody is signed in: the bot's pages have nothing to show then.
  static let guestRows: [Self] = [.account] + appTabs

  /// The page shown when `self` is asked for: without an account (`guest`) the account's, with its
  /// "Sign in", stands for every page of the bot's.
  func shown(guest: Bool) -> Self {
    guest && !Self.guestRows.contains(self) ? .account : self
  }

  /// The page this one opens from, whose row stays chosen; nil for a page with a row.
  var parent: Self? { self == .broker || self == .devices ? .account : nil }

  var title: LocalizedStringResource {
    switch self {
    case .account: L10n.Account.title
    case .broker: L10n.Account.broker
    case .devices: DeviceText.title
    case .status: L10n.Settings.status
    case .trading: L10n.Settings.rules
    case .environment: L10n.Settings.mode
    case .notifications: L10n.Settings.notifications
    case .storage: L10n.Settings.historyBackups
    case .advanced: L10n.Settings.advanced
    #if os(macOS)
    case .app: L10n.Settings.look
    #else
    case .app: L10n.Settings.appearance
    #endif
    }
  }

  /// The SF Symbols closest to the design's thin line icons.
  static let accountSymbol = "person"
  static let brokerSymbol = "building.columns"
  static let devicesSymbol = "laptopcomputer.and.iphone"
  static let statusSymbol = "power"
  static let tradingSymbol = "chart.xyaxis.line"
  static let environmentSymbol = "shield" // symbol: the environment (Sandbox, Production), not a stop
  static let notificationsSymbol = "bell"
  static let storageSymbol = "cylinder"
  static let advancedSymbol = "slider.horizontal.3"
  static let appSymbol = "display"

  var symbol: String {
    switch self {
    case .account: Self.accountSymbol
    case .broker: Self.brokerSymbol
    case .devices: Self.devicesSymbol
    case .status: Self.statusSymbol
    case .trading: Self.tradingSymbol
    case .environment: Self.environmentSymbol
    case .notifications: Self.notificationsSymbol
    case .storage: Self.storageSymbol
    case .advanced: Self.advancedSymbol
    case .app: Self.appSymbol
    }
  }

  /// Prefix of a row's accessibility id.
  static let idPrefix = "settings-tab-"

  /// Accessibility id of the page's row, for the UI tests.
  var buttonID: String { Self.idPrefix + rawValue }
}

/// The list at the leading edge of Settings, on the sidebar's fill: the account on top, then the
/// pages under "Bot" and "This app". ↑ and ↓ move between the rows while the list has the focus.
struct SettingsList: View {
  @Environment(AppModel.self) private var model
  @Binding var selection: SettingsTab
  /// Nobody is signed in: the list has the account and this app only.
  let guest: Bool
  @State private var signIn = Container.shared.signInState()
  @FocusState private var focused: Bool

  /// Width of the list, in points.
  static let width: CGFloat = 224
  #if os(macOS)
  /// Room over the first row for the window's buttons, in points.
  static let topRoom: CGFloat = 40
  #else
  /// Room over the first row, in points.
  static let topRoom: CGFloat = 14
  #endif
  /// Side of the account's avatar in its row, in points.
  static let avatar: CGFloat = 36
  #if os(macOS)
  /// Least height of a row, in points.
  static let rowHeight: CGFloat = 36
  #else
  /// Least height of a row, in points: a finger's.
  static let rowHeight = Tokens.Size.touchTarget
  #endif

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        account
        if !guest { group(L10n.Common.bot, SettingsTab.botTabs) }
        group(L10n.Settings.thisApp, SettingsTab.appTabs)
      }
      .focusable()
      .focused($focused)
      .focusEffectDisabled()
      #if os(macOS)
      .onMoveCommand(perform: move)
      #endif
      .padding(.horizontal, Tokens.Space.s)
      .padding(.top, Self.topRoom)
      .padding(.bottom, Tokens.Space.l)
    }
    .scrollEdgeHints()
    .scrollBounceBehavior(.basedOnSize)
    .frame(width: Self.width)
    .background(Palette.sidebar)
    .overlay(alignment: .trailing) { Rectangle().fill(Palette.separator).frame(width: Tokens.Stroke.thin) }
  }

  private var account: some View {
    row(.account) {
      AccountAvatar(email: model.signedInAccount(signIn), side: Self.avatar, needsYou: model.headline.choosesAccount)
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        Text(SettingsTab.account.title)
          .font(Tokens.Typography.body.weight(.semibold))
          .foregroundStyle(Palette.textPrimary)
        if guest {
          Text(GuestWords.notSignedIn)
            .font(Tokens.Typography.caption)
            .foregroundStyle(Palette.textTertiary)
        }
      }
    }
  }

  @ViewBuilder
  private func group(_ title: LocalizedStringResource, _ tabs: [SettingsTab]) -> some View {
    CardLabel(title)
      .padding(.horizontal, Tokens.Space.s)
      .padding(.top, Tokens.Space.m)
      .padding(.bottom, Tokens.Space.xs)
      .accessibilityAddTraits(.isHeader)
    ForEach(tabs) { tab in
      row(tab) {
        Image(systemName: tab.symbol)
          .font(Tokens.Typography.body)
          .foregroundStyle(chosen == tab ? Palette.infoText : Palette.textTertiary)
          .frame(width: Tokens.Size.rowSymbol)
          .accessibilityHidden(true)
        Text(tab.title)
          .font(Tokens.Typography.body.weight(.medium))
          .foregroundStyle(chosen == tab ? Palette.textPrimary : Palette.textSecondary)
      }
    }
  }

  private func row(_ tab: SettingsTab, @ViewBuilder _ face: () -> some View) -> some View {
    let label = face()
    return Button {
      selection = tab
      focused = true
    } label: {
      HStack(spacing: Tokens.Space.s) { label }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Tokens.Space.s)
        .padding(.vertical, Tokens.Space.xs)
        .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
    }
    .buttonStyle(.selectionRow(chosen: chosen == tab, radius: Tokens.Radius.medium))
    .accessibilityIdentifier(tab.buttonID)
    .accessibilityAddTraits(chosen == tab ? .isSelected : [])
  }

  /// The row of the shown page: its own, or that of the page it opened from.
  private var chosen: SettingsTab { selection.parent ?? selection }

  #if os(macOS)
  private func move(_ direction: MoveCommandDirection) {
    let rows = guest ? SettingsTab.guestRows : SettingsTab.rows
    guard let index = rows.firstIndex(of: chosen) else { return }
    switch direction {
    case .up where index > rows.startIndex: selection = rows[rows.index(before: index)]
    case .down where rows.index(after: index) < rows.endIndex: selection = rows[rows.index(after: index)]
    default: break
    }
  }
  #endif
}
