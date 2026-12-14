import SwiftUI
import TickrKit

/// Fixed parts of a card whose own read failed (board CardStale, mockup v303).
enum CardStaleLook {
  /// Height of the strip's Ask again button, in points (the board's 34 px).
  static let retryHeight: CGFloat = 34
  /// Side of the strip's "!" badge, in points (the board's 22 px).
  static let badgeSide: CGFloat = 22
  /// Opacity of a card's content while its own read failed and the rest of the screen is live
  /// (the board's "~45%"), and of a screen's content while the link to the bot is down.
  static let dimmed = 0.45
  /// Symbols: the strip's badge and the Ask again buttons'.
  static let badgeSymbol = "exclamationmark"
  static let retrySymbol = "arrow.clockwise"
  static let updatedSymbol = "checkmark"
}

public extension View {
  /// Dims a card's content to `CardStaleLook.dimmed` while its own read failed over data it read
  /// before and the link to the bot is up; while the link is down the header's connection state
  /// speaks and nothing is dimmed.
  func staleDimmed(_ stale: CardStale?) -> some View {
    modifier(StaleDim(dims: stale?.shownAt != nil))
  }
}

public extension View {
  /// Dims a screen's content to `CardStaleLook.dimmed` while the link to the bot is down over last
  /// known data (board PSockConn, variant D): its figures are the last answer's ("prices as of
  /// 10:42"), and the header's state says why. Nothing dims before the first answer: the cards
  /// then show their quiet outlines. `enabled` false leaves the content as it is, for a screen
  /// that dims its own parts.
  func linkDownDimmed(enabled: Bool = true) -> some View {
    modifier(LinkDownDim(enabled: enabled))
  }
}

private struct LinkDownDim: ViewModifier {
  let enabled: Bool
  @Environment(\.readFailureContext) private var context

  func body(content: Content) -> some View {
    let on = enabled && context?.connectionDown == true && context?.noData != true
    content
      .opacity(on ? CardStaleLook.dimmed : 1)
      .animation(Tokens.Motion.quick, value: on)
  }
}

private struct StaleDim: ViewModifier {
  let dims: Bool
  @Environment(\.readFailureContext) private var context

  func body(content: Content) -> some View {
    let on = dims && context?.connectionDown != true
    content
      .opacity(on ? CardStaleLook.dimmed : 1)
      .animation(Tokens.Motion.quick, value: on)
  }
}

/// The amber strip at a card's bottom (board CardStale): a "!" badge, which document the bot could
/// not build, that the rest of the screen is live (with the shown data's time), and a filled Ask
/// again. A tap anywhere else on it opens the sheet (the popover on the iPad and the Mac) with the
/// plain reason and Ask again. Shows nothing while the card's reads answer, and nothing while the
/// link to the bot is down: the header's connection state speaks then. While the sheet is open it
/// keeps what it showed, so an Ask again that answers says "Updated" before the sheet closes and
/// the strip leaves.
public struct CardStaleStrip: View {
  /// Accessibility id of the strip, for the UI tests.
  public static let id = "card-stale"
  let stale: CardStale?
  let popover: Bool
  let retry: @MainActor @Sendable () async -> Bool
  @Environment(\.readFailureContext) private var context
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  #if os(iOS)
  @Environment(\.horizontalSizeClass) private var sizeClass
  #endif
  @State private var shown: CardStale?
  @State private var open = false
  @State private var trying = false
  @State private var failures = 0

  /// - Parameters:
  ///   - stale: what the card says about its failed read; nil while its reads answer.
  ///   - popover: the details as a popover (the Mac); on iOS a regular width (the iPad) takes one
  ///     too, a compact one (the iPhone) a sheet.
  ///   - retry: reads the card again, at most `ReadFailures.tryLimitSeconds`; true when it
  ///     answered.
  public init(_ stale: CardStale?, popover: Bool = false, retry: @escaping @MainActor @Sendable () async -> Bool) {
    self.stale = stale
    self.popover = popover
    self.retry = retry
  }

  public var body: some View {
    Group {
      if let shown, context?.connectionDown != true {
        let pops = popsOver
        strip(shown)
          .popover(isPresented: pops ? $open : .constant(false), arrowEdge: .bottom) { sheet(shown).inPopover() }
          .sheet(isPresented: pops ? .constant(false) : $open) { sheet(shown) }
      }
    }
    .onAppear { shown = stale }
    .onChange(of: stale) { _, new in
      if new != nil || !open { shown = new }
    }
    .onChange(of: open) { _, isOpen in
      if !isOpen { shown = stale }
    }
  }

  /// The details open as a popover rather than a sheet.
  private var popsOver: Bool {
    #if os(iOS)
    popover || sizeClass == .regular
    #else
    popover
    #endif
  }

  private func strip(_ stale: CardStale) -> some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.large, style: .continuous)
    let still = reduceMotion
    return HStack(spacing: Tokens.Space.s) {
      Button {
        open = true
      } label: {
        words(stale)
      }
      .buttonStyle(.plain)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.isButton)
      Button(action: press) {
        Label { Text(CardStale.askAgain) } icon: { Image(systemName: CardStaleLook.retrySymbol) }
          .frame(minHeight: CardStaleLook.retryHeight)
      }
      .buttonStyle(.action(.primary, size: .compact))
      .inFlight(trying ? Text(CardStale.askAgain) : nil)
    }
    .padding(.vertical, Tokens.Space.s)
    .padding(.leading, Tokens.Space.m)
    .padding(.trailing, Tokens.Space.s)
    .background(Palette.warning.opacity(Tokens.Opacity.wash), in: shape)
    .overlay(shape.strokeBorder(Palette.warning.opacity(Tokens.Opacity.border), lineWidth: Tokens.Stroke.thin))
    .keyframeAnimator(initialValue: CGFloat.zero, trigger: failures) { view, x in
      view.offset(x: still ? 0 : x)
    } keyframes: { _ in
      let step = Tokens.Hold.refuseSeconds / Double(Tokens.Hold.refuseShake.count)
      let shake = Tokens.Hold.refuseShake
      KeyframeTrack {
        LinearKeyframe(shake[0], duration: step)
        LinearKeyframe(shake[1], duration: step)
        LinearKeyframe(shake[2], duration: step)
        LinearKeyframe(shake[3], duration: step)
        LinearKeyframe(shake[4], duration: step)
      }
    }
    .sensoryFeedback(.error, trigger: failures)
    .transition(.opacity)
    .accessibilityIdentifier(Self.id)
  }

  /// The badge, the title and the line: the part of the strip a tap opens the sheet from.
  private func words(_ stale: CardStale) -> some View {
    HStack(spacing: Tokens.Space.s) {
      Image(systemName: CardStaleLook.badgeSymbol)
        .font(Tokens.Typography.badgeSymbol)
        .foregroundStyle(Palette.onAccent)
        .frame(width: CardStaleLook.badgeSide, height: CardStaleLook.badgeSide)
        .background(Palette.warning, in: Circle())
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        Text(stale.title)
          .font(Tokens.Typography.footnoteStrong)
          .foregroundStyle(Palette.textPrimary)
        Text(stale.line)
          .font(Tokens.Typography.caption)
          .monospacedDigit()
          .foregroundStyle(Palette.warningText)
      }
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .contentShape(Rectangle())
  }

  private func sheet(_ stale: CardStale) -> CardSheet<CardStalePanel> {
    let isOpen = $open
    return CardSheet(title: stale.sheetTitle, subtitle: nil, close: { isOpen.wrappedValue = false },
      rows: { CardStalePanel(stale: stale, retry: retry) { isOpen.wrappedValue = false } })
  }

  /// Ask again: the spinner while the card is read again; no answer shakes the strip once.
  private func press() {
    guard !trying else { return }
    trying = true
    Task {
      let answered = await retry()
      trying = false
      if !answered { failures += 1 }
    }
  }
}

/// The sheet a card's strip opens (board CardStale): the plain reason, a tile for when the shown
/// data is from, Ask again with Try now's whole cycle, and the raw failure only behind "Show
/// technical details".
struct CardStalePanel: View {
  let stale: CardStale
  let retry: @MainActor @Sendable () async -> Bool
  let close: @MainActor () -> Void
  @State private var technical = false

  var body: some View {
    TimelineView(.periodic(from: .now, by: ConnectionLook.tickSeconds)) { context in
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        Text(CardStale.reason)
          .font(Tokens.Typography.subheadline)
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
        tile(CardStale.showingLabel, stale.shownText)
        TryNowButton(words: words, now: context.date, recovered: false,
          tryNow: retry, connected: close)
        technicalDetails
      }
    }
  }

  private var words: TryNowButton.Words {
    TryNowButton.Words(label: CardStale.askAgain, trying: CardStale.askAgain, done: CardStale.updated,
      doneLine: CardStale.updatedLine, failed: CardStale.stillFailing)
  }

  private func tile(_ label: LocalizedStringResource, _ value: String) -> some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
    return VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(label)
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
      Text(verbatim: value)
        .font(Tokens.Typography.calloutMono.weight(.bold))
        .monospacedDigit()
        .foregroundStyle(Palette.textPrimary)
    }
    .padding(Tokens.Space.s)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Palette.surfaceSunken, in: shape)
    .overlay(shape.strokeBorder(Palette.separator, lineWidth: Tokens.Stroke.thin))
    .accessibilityElement(children: .combine)
  }

  private var technicalDetails: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      Button {
        withAnimation(Tokens.Motion.quick) { technical.toggle() }
      } label: {
        Text(ConnectionMessage.technicalDetails)
      }
      .buttonStyle(.action(.ghost, size: .compact))
      .frame(maxWidth: .infinity)
      if technical {
        Text(verbatim: stale.detail)
          .font(Tokens.Typography.captionMono)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled)
      }
    }
  }
}
