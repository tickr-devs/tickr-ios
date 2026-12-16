import SwiftUI
import TickrKit

// The cards of the notification settings screen (`NotificationSettingsView`): their shared shell,
// the disclosure row that opens one, and the Urgent card with its sample and its themes.

/// Symbols of the notification settings cards' tiles and of the Urgent card's themes.
enum NotificationSymbol {
  /// Cards: Urgent, needs-you-soon, trading, the day and the bot, the model lab.
  static let urgent = "bolt.fill"
  static let soon = "exclamationmark.triangle.fill"
  static let trading = "chart.line.uptrend.xyaxis"
  static let day = "calendar"
  static let lab = "sparkles"
  /// Themes: positions and stops, orders and the broker, the bot, the watchdog, security, other.
  static let positions = "checkmark.shield.fill"
  static let orders = "arrow.left.arrow.right"
  static let bot = "power"
  static let watchdog = "eye.fill"
  static let security = "key.fill"
  static let other = "ellipsis"
  /// Channels: Telegram, push.
  static let telegram = "paperplane.fill"
  static let push = "bell.fill"
}

/// A notification settings card: a gradient tile with its symbol, the title and "N alerts", an
/// accessory on the right, then the card's content, on the card surface with a soft glow of the
/// tile's colour in the top right corner. With a `side` (the wide Urgent card's sample) the
/// header and the `lead` under it form the left column and the side stands beside them at the
/// top, so neither leaves an empty band beside the other.
struct NotificationCard<Accessory: View, Content: View>: View {
  let title: LocalizedStringResource
  let count: Int
  let symbol: String
  let gradient: (top: Color, bottom: Color)
  let accessory: Accessory
  let content: Content
  var lead: AnyView?
  var side: AnyView?
  @Environment(\.dynamicTypeSize) private var typeSize

  init(
    title: LocalizedStringResource, count: Int, symbol: String, gradient: (top: Color, bottom: Color),
    lead: AnyView? = nil, side: AnyView? = nil,
    @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content
  ) {
    self.lead = lead
    self.side = side
    self.title = title
    self.count = count
    self.symbol = symbol
    self.gradient = gradient
    self.accessory = accessory()
    self.content = content()
  }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Notifications.cardRadius, style: .continuous)
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      if let side {
        HStack(alignment: .top, spacing: Tokens.Space.xl) {
          VStack(alignment: .leading, spacing: Tokens.Space.m) {
            header
            lead
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          side.frame(width: Tokens.Notifications.wideSample)
        }
      } else {
        header
        lead
      }
      content
    }
    .padding(Tokens.Notifications.cardPadding)
    .modifier(CardSurface(shape: shape, glow: gradient.top))
  }

  /// The tile, the title with its count, and the accessory in one line; at accessibility sizes
  /// the title goes under the tile and the accessory, which otherwise left it no width at all.
  @ViewBuilder private var header: some View {
    if typeSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        HStack(spacing: Tokens.Space.m) {
          NotificationTile(symbol: symbol, gradient: gradient)
          Spacer(minLength: Tokens.Space.s)
          accessory
        }
        titles
      }
    } else {
      HStack(spacing: Tokens.Space.m) {
        NotificationTile(symbol: symbol, gradient: gradient)
        titles
        Spacer(minLength: Tokens.Space.s)
        accessory
      }
    }
  }

  private var titles: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(title)
        .font(Tokens.Notifications.titleFont)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
      Text(AlertText.count(count))
        .font(Tokens.Notifications.countFont)
        .foregroundStyle(Palette.textTertiary)
    }
  }
}

/// The card's surface: full width, the glow of its colour in the top right corner, clipped to
/// the card's shape.
private struct CardSurface<S: Shape>: ViewModifier {
  let shape: S
  let glow: Color

  func body(content: Content) -> some View {
    content
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(alignment: .topTrailing) {
        Circle()
          .fill(glow)
          .frame(width: Tokens.Notifications.glow, height: Tokens.Notifications.glow)
          .blur(radius: Tokens.Notifications.glowBlur)
          .opacity(Tokens.Notifications.glowOpacity)
          .offset(x: Tokens.Notifications.glowRight, y: -Tokens.Notifications.glowUp)
          .accessibilityHidden(true)
      }
      .clipShape(shape)
      .tickrCard(radius: Tokens.Notifications.cardRadius)
  }
}

/// A card's tile: its symbol in white on the card's gradient, with a shadow of its colour.
private struct NotificationTile: View {
  let symbol: String
  let gradient: (top: Color, bottom: Color)

  var body: some View {
    RoundedRectangle(cornerRadius: Tokens.Notifications.tileRadius, style: .continuous)
      .fill(LinearGradient(colors: [gradient.top, gradient.bottom], startPoint: .topLeading, endPoint: .bottomTrailing))
      .frame(width: Tokens.Notifications.tile, height: Tokens.Notifications.tile)
      .overlay {
        Image(systemName: symbol)
          .font(Tokens.Notifications.tileFont)
          .foregroundStyle(Palette.onTile)
      }
      .shadow(color: gradient.top.opacity(Tokens.Notifications.tileShadowOpacity),
        radius: Tokens.Notifications.tileShadowRadius, x: 0, y: Tokens.Notifications.tileShadowDrop)
      .accessibilityHidden(true)
  }
}

/// A row across the card under a hairline ("See all 28 ›", "Choose for each alert ›") that opens
/// its content in place with a spring, the chevron turning down; the rows below move, never jump.
struct Disclosure<Content: View>: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let title: Text
  @Binding var open: Bool
  @ViewBuilder let content: () -> Content

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Divider().overlay(Palette.separator)
      Button {
        withAnimation(reduceMotion ? nil : Tokens.Motion.standard) { open.toggle() }
      } label: {
        HStack(spacing: Tokens.Space.s) {
          title
            .font(Tokens.Typography.body.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: Tokens.Space.s)
          Image(systemName: Symbols.next)
            .font(Tokens.Typography.chevron)
            .rotationEffect(.degrees(open ? Tokens.Notifications.chevronTurn : 0))
            .accessibilityHidden(true)
        }
        .foregroundStyle(Palette.infoText)
        .padding(.vertical, Tokens.Space.m)
        .frame(minHeight: Tokens.Notifications.disclosureHeight)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      if open {
        content()
          .transition(.opacity)
      }
    }
  }
}

// MARK: - Urgent

extension AlertTheme {
  /// The theme's name, its tile's symbol and colour in the Urgent card's full list.
  var title: LocalizedStringResource {
    switch self {
    case .positions: AlertText.themePositions
    case .orders: AlertText.themeOrders
    case .bot: AlertText.themeBot
    case .watchdog: AlertText.themeWatchdog
    case .security: AlertText.themeSecurity
    case .other: AlertText.themeOther
    }
  }

  var symbol: String {
    switch self {
    case .positions: NotificationSymbol.positions
    case .orders: NotificationSymbol.orders
    case .bot: NotificationSymbol.bot
    case .watchdog: NotificationSymbol.watchdog
    case .security: NotificationSymbol.security
    case .other: NotificationSymbol.other
    }
  }

  var colour: Color {
    switch self {
    case .positions: Palette.themePositions
    case .orders: Palette.themeOrders
    case .bot: Palette.themeBot
    case .watchdog: Palette.themeWatchdog
    case .security: Palette.themeSecurity
    case .other: Palette.themeOther
    }
  }
}

/// Every alert that is always on: "Urgent", its count and an "Always on" lock, one sentence, a
/// sample notification (marked as one), and "See all N ›" opening the alerts by theme.
struct UrgentAlertsCard: View {
  @State private var open = false
  let alerts: AlertsV1
  let wide: Bool

  var body: some View {
    let count = alerts.lockedKinds.count
    // Wide (mockup MacNotif): the header and the sentence on the left, the sample stack beside
    // them from the top; narrow: one above the other.
    NotificationCard(title: AlertText.urgent, count: count, symbol: NotificationSymbol.urgent,
      gradient: (Palette.urgentTop, Palette.urgentBottom), lead: AnyView(note),
      side: wide ? AnyView(NotificationSample()) : nil) {
      StatusPill(AlertText.locked, systemImage: Symbols.gateClosed, tone: .loss)
    } content: {
      if !wide { NotificationSample() }
      Disclosure(title: Text(AlertText.seeAll(count)), open: $open) { themes }
    }
  }

  private var note: some View {
    Text(AlertText.urgentNote)
      .font(Tokens.Notifications.noteFont)
      .foregroundStyle(Palette.textSecondary)
      .fixedSize(horizontal: false, vertical: true)
  }

  @ViewBuilder private var themes: some View {
    let sections = alerts.lockedThemes
    if wide {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Tokens.Space.xl, alignment: .top),
        count: Tokens.Notifications.wideThemeColumns), alignment: .leading, spacing: Tokens.Space.xs) {
        ForEach(sections, id: \.theme) { section in theme(section.theme, section.kinds) }
      }
    } else {
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        ForEach(sections, id: \.theme) { section in theme(section.theme, section.kinds) }
      }
    }
  }

  private func theme(_ theme: AlertTheme, _ kinds: [AlertKindV1]) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: Tokens.Space.s) {
        RoundedRectangle(cornerRadius: Tokens.Notifications.themeTileRadius, style: .continuous)
          .fill(theme.colour)
          .frame(width: Tokens.Notifications.themeTile, height: Tokens.Notifications.themeTile)
          .overlay {
            Image(systemName: theme.symbol)
              .font(Tokens.Notifications.themeFont)
              .foregroundStyle(Palette.onTile)
          }
          .accessibilityHidden(true)
        Text(theme.title)
          .font(Tokens.Typography.body.weight(.semibold))
          .foregroundStyle(Palette.textPrimary)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        Spacer(minLength: Tokens.Space.s)
        Text(verbatim: kinds.count.formatted())
          .font(Tokens.Typography.caption.weight(.semibold))
          .foregroundStyle(Palette.textQuaternary)
          .accessibilityHidden(true)
      }
      .padding(.top, Tokens.Space.m)
      .padding(.bottom, Tokens.Space.xs)
      ForEach(kinds, id: \.kind) { kind in
        HStack(alignment: .firstTextBaseline, spacing: 0) {
          Circle()
            .fill(Palette.separatorStrong)
            .frame(width: Tokens.Notifications.bullet, height: Tokens.Notifications.bullet)
            .frame(width: Tokens.Notifications.itemIndent, alignment: .center)
            .accessibilityHidden(true)
          Text(AlertText.kind(kind.kind))
            .font(Tokens.Typography.callout)
            .foregroundStyle(Palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, Tokens.Space.xs)
      }
    }
  }
}

/// The Urgent card's sample notification as a system banner would show it, with two more peeking
/// out behind it, darker; tagged "Example" so it never reads as a real alert.
struct NotificationSample: View {
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Notifications.sampleRadius, style: .continuous)
    ZStack(alignment: .bottom) {
      peek(shape, shade: Tokens.Notifications.peekShadeFar)
        .padding(.horizontal, Tokens.Notifications.peekInsetFar)
      peek(shape, shade: Tokens.Notifications.peekShadeNear)
        .padding(.horizontal, Tokens.Notifications.peekInsetNear)
        .padding(.bottom, Tokens.Notifications.peekLiftNear)
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        HStack(spacing: Tokens.Space.s) {
          Wordmark(height: Tokens.Notifications.sampleWordmark)
            .accessibilityHidden(true)
          Spacer(minLength: Tokens.Space.s)
          Badge(AlertText.example, tone: .neutral)
        }
        Text(AlertText.exampleTitle)
          .font(Tokens.Typography.body.weight(.semibold))
          .foregroundStyle(Palette.textPrimary)
          .fixedSize(horizontal: false, vertical: true)
        Text(AlertText.exampleBody)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(.horizontal, Tokens.Space.l)
      .padding(.vertical, Tokens.Space.m)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background { shape.fill(Palette.notificationSample) }
      .overlay {
        shape.strokeBorder(Palette.push.opacity(Tokens.Notifications.sampleRing), lineWidth: Tokens.Stroke.thin)
      }
      .padding(.bottom, Tokens.Notifications.peekRoom)
      .accessibilityElement(children: .combine)
    }
  }

  private func peek(_ shape: RoundedRectangle, shade: Double) -> some View {
    // A hairline gives the banner its edge in both appearances; a dark shade hid it in dark mode
    // and read as a heavy grey slab in light.
    shape.fill(Palette.notificationSample)
      .overlay { shape.strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin) }
      .opacity(shade)
      .frame(height: Tokens.Notifications.peekHeight)
      .accessibilityHidden(true)
  }
}
