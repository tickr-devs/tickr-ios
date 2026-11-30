import SwiftUI
import TickrKit

/// Fixed parts of `ConnectionCard`.
public enum ConnectionCardLook {
  /// Side of the glyph chip, in points.
  static let chipSide = Tokens.Size.iconButtonCompact
  /// Opacity of last known data under the card: visibly not current (the mockup's 60%).
  public static let lastKnownOpacity = 0.6
  /// How often the countdown in the line and the details moves on, in seconds.
  static let tickSeconds = 1.0
  #if os(iOS)
  /// The title: semibold, the board's 15.5 px on the phone.
  static let title = Font.subheadline.weight(.semibold)
  #else
  /// The title: semibold, the board's 13 px on the Mac.
  static let title = Font.body.weight(.semibold)
  #endif
  /// The line under the title (the board's 13.5 px, muted).
  static let line = Font.subheadline
  /// Symbols of the chip: the server, no network, the sign-in's key.
  static let serverSymbol = "server.rack"
  static let offlineSymbol = "wifi.slash"
  static let signInSymbol = "key"
  /// The Try now button's symbol.
  static let tryNowSymbol = "arrow.clockwise"
}

/// The apps' one way of saying the link to the bot is down (board ConnCard, mockup v210): one card
/// from the shared components on iPhone, iPad and Mac. A chip tinted by the cause, a title that
/// names it (TickrKit `ConnectionMessage`), one line with an honest countdown to the next read,
/// one button (Try now, or Sign in; none when nothing helps), and "Details" as the card's footer
/// link: a sheet on iOS, a popover on the Mac, with the details as readable rows, never an API
/// code. It never replaces a screen: it stands above the screen's last known data, drawn at
/// `lastKnownOpacity`.
public struct ConnectionCard: View {
  #if os(iOS)
  @Environment(\.horizontalSizeClass) private var sizeClass
  #endif
  let message: ConnectionMessage
  /// The bot's address, for the details.
  let address: String
  let tryNow: @MainActor () async -> Void
  let signIn: @MainActor () async -> Void
  /// A press is on its way: the button waits for it.
  @State private var busy = false
  @State private var detailsOpen = false

  public init(
    _ message: ConnectionMessage, address: String, tryNow: @escaping @MainActor () async -> Void,
    signIn: @escaping @MainActor () async -> Void
  ) {
    self.message = message
    self.address = address
    self.tryNow = tryNow
    self.signIn = signIn
  }

  public var body: some View {
    TimelineView(.periodic(from: .now, by: ConnectionCardLook.tickSeconds)) { context in
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        top(now: context.date)
        if !message.details(address: address, now: context.date).isEmpty {
          CardFooterLink(ConnectionMessage.detailsLabel) { detailsOpen = true }
            .accessibilityAddTraits(detailsOpen ? .isSelected : [])
        }
      }
    }
    .padding(Tokens.Space.l)
    .tickrCard(radius: Tokens.Radius.large, tint: tint)
    #if os(macOS)
    .popover(isPresented: $detailsOpen, arrowEdge: .bottom) { detailsSheet.inPopover() }
    #else
    .sheet(isPresented: $detailsOpen) { detailsSheet }
    #endif
  }

  /// The button beside the words; under them on a phone-wide screen (the board's iPhone card).
  private var buttonBeside: Bool {
    #if os(iOS)
    sizeClass == .regular
    #else
    true
    #endif
  }

  private func top(now: Date) -> some View {
    HStack(alignment: .top, spacing: Tokens.Space.m) {
      chip
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        words(now: now)
        if !buttonBeside {
          button(now: now, size: .compact).padding(.top, Tokens.Space.xs)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if buttonBeside {
        button(now: now, size: .compact)
      }
    }
  }

  private var tint: Color {
    switch message.kind {
    case .noAnswer, .wait, .noBotStatus: Palette.warning
    case .offline: Palette.textQuaternary
    case .signedOut, .notConfigured: Palette.info
    }
  }

  private var chipColor: Color {
    switch message.kind {
    case .noAnswer, .wait, .noBotStatus: Palette.warningText
    case .offline: Palette.textTertiary
    case .signedOut, .notConfigured: Palette.infoText
    }
  }

  private var symbol: String {
    switch message.kind {
    case .noAnswer, .wait, .noBotStatus: ConnectionCardLook.serverSymbol
    case .offline: ConnectionCardLook.offlineSymbol
    case .signedOut, .notConfigured: ConnectionCardLook.signInSymbol
    }
  }

  private var chip: some View {
    Image(systemName: symbol)
      .font(Tokens.Typography.symbolCompact)
      .foregroundStyle(chipColor)
      .frame(width: ConnectionCardLook.chipSide, height: ConnectionCardLook.chipSide)
      .background(tint.opacity(Tokens.Opacity.glow),
        in: RoundedRectangle(cornerRadius: Tokens.Radius.small, style: .continuous))
      .accessibilityHidden(true)
  }

  private func words(now: Date) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(message.title)
        .font(ConnectionCardLook.title)
        .foregroundStyle(Palette.textPrimary)
      Text(message.line(now: now))
        .font(ConnectionCardLook.line)
        .monospacedDigit()
        .foregroundStyle(Palette.textTertiary)
    }
    .multilineTextAlignment(.leading)
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder
  private func button(now: Date, size: ActionButtonStyle.Size) -> some View {
    switch message.action {
    case .tryNow:
      Button {
        press(tryNow)
      } label: {
        Label { Text(ConnectionMessage.tryNow) } icon: { Image(systemName: ConnectionCardLook.tryNowSymbol) }
      }
      .buttonStyle(.action(.secondary, size: size))
      // While its read is on its way (a bot that answers slowly holds it up to the request's
      // timeout) the button shows the library's spinner, never a bare disabled look.
      .inFlight(busy ? Text(ConnectionMessage.trying) : nil)
      .disabled(busy || !message.canTry(now: now))
    case .signIn:
      Button {
        press(signIn)
      } label: { Text(ConnectionMessage.signIn) }
        .buttonStyle(.action(.primary, size: size))
        .disabled(busy)
    case nil:
      EmptyView()
    }
  }

  private func press(_ action: @escaping @MainActor () async -> Void) {
    Task {
      busy = true
      await action()
      busy = false
    }
  }

  /// The details as readable rows, counting down with the card; Try now under them on the phone.
  private var detailsSheet: CardSheet<some View> {
    let shown = $detailsOpen
    return CardSheet(title: ConnectionMessage.detailsTitle, subtitle: nil, close: { shown.wrappedValue = false },
      rows: {
      TimelineView(.periodic(from: .now, by: ConnectionCardLook.tickSeconds)) { context in
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
          let rows = message.details(address: address, now: context.date)
          ForEach(rows.indices, id: \.self) { index in
            if index > 0 { Divider().overlay(Palette.separator) }
            ValueRow(rows[index].label) {
              Text(verbatim: rows[index].value)
                .font(rows[index].mono ? Tokens.Typography.captionMono : Tokens.Typography.callout)
                .monospacedDigit()
                .foregroundStyle(Palette.textPrimary)
            }
          }
          #if os(iOS)
          if !buttonBeside, message.action == .tryNow {
            button(now: context.date, size: .large)
              .frame(maxWidth: .infinity)
              .padding(.top, Tokens.Space.s)
          }
          #endif
        }
      }
    })
  }
}

public extension View {
  /// Draws data that is the last known, not current, as the connection card above it says.
  func lastKnown(_ isLastKnown: Bool) -> some View {
    opacity(isLastKnown ? ConnectionCardLook.lastKnownOpacity : 1)
  }
}
