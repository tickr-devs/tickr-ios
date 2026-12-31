import SwiftUI
import TickrDesign
import TickrKit

/// The sheet of a recovery of the account someone started by email (boards PSUiPhoneRecoveryCancel,
/// PSUMacRecoveryCancel): what it would do, when it opens and where it was started from, then
/// "Cancel recovery", confirmed with Face ID or Touch ID. Shown when the app comes to the front
/// signed in while one is pending, which the "Account recovery started" notification leads to.
struct RecoveryCancelSheet: View {
  @Environment(AccountRecoveryCancel.self) private var watch
  @Environment(\.dynamicTypeSize) private var typeSize
  let client: APIClient

  /// SF Symbols of the sheet.
  static let startedSymbol = "exclamationmark.shield" // symbol: the account's recovery, not a stop
  static let cancelSymbol = "xmark.shield" // symbol: cancelling the recovery, not a stop
  static let doneSymbol = "checkmark.shield" // symbol: no recovery pending, not a stop

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: Tokens.Space.l) {
          if let outcome = watch.outcome { banner(outcome) }
          if watch.outcome != .cancelled && watch.outcome != .over { pending }
        }
        .padding(Tokens.Space.l)
      }
      .scrollEdgeHints()
      .navigationTitle(Text(L10n.Recovery.title))
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button { watch.shows = false } label: { Text(L10n.Recovery.close) }
        }
      }
    }
    #if os(macOS)
    .frame(minWidth: RecoveryLayout.width)
    #endif
  }

  @ViewBuilder private var pending: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      Label { Text(L10n.Recovery.started) } icon: { Image(systemName: Self.startedSymbol) }
        .font(Tokens.Typography.heading)
        .foregroundStyle(Palette.textPrimary)
      Text(L10n.Recovery.whatItDoes)
        .font(Tokens.Typography.body)
        .foregroundStyle(Palette.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    VStack(spacing: .zero) {
      fact(L10n.Recovery.opens, opens)
      Divider().overlay(Palette.separator)
      fact(L10n.Recovery.startedFrom, origin)
    }
    .padding(.horizontal, Tokens.Space.m)
    .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous))
    Button { Task { await watch.cancel(client, reason: String(localized: L10n.Recovery.reason)) } } label: {
      Label { Text(L10n.Recovery.cancel) } icon: { Image(systemName: Self.cancelSymbol) }
        .frame(maxWidth: .infinity, minHeight: RecoveryLayout.control)
    }
    .buttonStyle(.command(.destructive))
    .inFlight(watch.busy ? Text(L10n.Recovery.cancelling) : nil)
    .disabled(watch.busy)
    Text("\(Text(L10n.Recovery.confirmedBy(LiveText.name(watch.check)))) \(Text(L10n.Recovery.notYou))")
      .font(Tokens.Typography.caption)
      .foregroundStyle(Palette.textTertiary)
      .fixedSize(horizontal: false, vertical: true)
  }

  private func fact(_ name: LocalizedStringResource, _ value: Text) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.m) {
      Text(name)
        .foregroundStyle(Palette.textTertiary)
      Spacer(minLength: Tokens.Space.m)
      value
        .foregroundStyle(Palette.textPrimary)
        .multilineTextAlignment(.trailing)
    }
    .font(Tokens.Typography.body)
    .frame(minHeight: RecoveryLayout.control)
  }

  /// When the recovery opens, as every time in the apps: New York's weekday and clock; a dash when
  /// the bot gave none.
  private var opens: Text {
    guard let date = watch.recovery?.opensAt?.date else { return Text(verbatim: RecoveryLayout.none) }
    return Text(verbatim: ClockText.weekdayMinutes(date))
  }

  /// "Safari on macOS", or the one part known, or "Unknown browser".
  private var origin: Text {
    let from = watch.recovery?.startedFrom
    switch (from?.browser, from?.system) {
    case let (browser?, system?): return Text(L10n.Recovery.browserOn(browser, system))
    case let (browser?, nil): return Text(verbatim: browser)
    case let (nil, system?): return Text(verbatim: system)
    case (nil, nil): return Text(L10n.Recovery.unknownOrigin)
    }
  }

  @ViewBuilder private func banner(_ outcome: AccountRecoveryCancel.Outcome) -> some View {
    switch outcome {
    case .cancelled:
      WarningBanner(L10n.Recovery.cancelledTitle, detail: L10n.Recovery.cancelledDetail,
        systemImage: Self.doneSymbol, tone: .profit)
    case .over:
      WarningBanner(L10n.Recovery.overTitle, detail: L10n.Recovery.overDetail, systemImage: Self.doneSymbol,
        tone: .info)
    case .tryAgain: failure(Text(L10n.Recovery.tryAgain))
    case .signInAgain: failure(Text(L10n.Recovery.signInAgain))
    case .noCheck: failure(Text(L10n.Recovery.noCheck))
    case .failed(let cause): failure(Text(verbatim: cause))
    }
  }
}

extension RecoveryCancelSheet {
  /// A failed cancel: what happened and what to do. The banner drops its detail at the largest text
  /// sizes, so there the detail stands under it as its own wrapping text.
  @ViewBuilder fileprivate func failure(_ detail: Text) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      WarningBanner(L10n.Recovery.failedTitle, detail: detail, systemImage: Symbols.failure)
      if typeSize.isAccessibilitySize {
        detail
          .font(Tokens.Typography.body)
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }
}

/// The sheet's sizes.
enum RecoveryLayout {
  /// A row's and the command's least height, as the sign-in's controls.
  static let control = SignInLayout.control
  /// The sheet's least width on the Mac.
  static let width: CGFloat = 420
  /// What a value the bot did not send shows.
  static let none = "—"
}

extension View {
  /// Reads the account's recovery state whenever the app is in front signed in at `endpoint`, and
  /// shows its sheet while one is pending. The demo day and a signed-out app read nothing.
  public func accountRecovery(_ endpoint: APIClient.Endpoint?, active: Bool) -> some View {
    modifier(AccountRecoveryWatch(endpoint: endpoint, active: active))
  }
}

private struct AccountRecoveryWatch: ViewModifier {
  let endpoint: APIClient.Endpoint?
  let active: Bool
  @State private var watch = Container.shared.accountRecoveryCancel()

  private struct Look: Equatable {
    let endpoint: APIClient.Endpoint?
    let active: Bool
  }

  private var client: APIClient? {
    guard let endpoint, endpoint.signedIn else { return nil }
    return Container.shared.apiClient(endpoint)
  }

  func body(content: Content) -> some View {
    @Bindable var watch = watch
    content
      .onChange(of: client == nil) { _, signedOut in
        if signedOut { watch.signedOut() }
      }
      .task(id: Look(endpoint: endpoint, active: active)) {
        guard active, let client else { return }
        await watch.look(client)
      }
      .sheet(isPresented: $watch.shows) {
        if let client {
          RecoveryCancelSheet(client: client).environment(watch)
        }
      }
  }
}
