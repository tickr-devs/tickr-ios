import SwiftUI
import TickrDesign
import TickrKit

/// The Mac's "Check for Updates…" sheet (mockup v233, board MacUpdates; v308, board PMacDirect):
/// checking, up to date, a newer App Store version, a TestFlight build, a build installed directly
/// or a failed check, each with its own buttons. It
/// shows while `AppUpdates.check` is set; every button but "Try again" closes it.
struct UpdateCheckSheet: View {
  @Environment(\.openURL) private var openURL
  @State private var updates = Container.shared.appUpdates()

  /// The sheet's width, in points (the board's).
  static let width: CGFloat = 340

  var body: some View {
    VStack(spacing: Tokens.Space.m) {
      glyph
      Text(title)
        .font(Tokens.Typography.button)
        .foregroundStyle(Palette.textPrimary)
        .accessibilityAddTraits(.isHeader)
      if let line {
        Text(verbatim: line)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textSecondary)
      }
      HStack(spacing: Tokens.Space.s) {
        Spacer(minLength: .zero)
        buttons
      }
      .padding(.top, Tokens.Space.xs)
    }
    .multilineTextAlignment(.center)
    .fixedSize(horizontal: false, vertical: true)
    .padding(Tokens.Space.l)
    .frame(width: Self.width)
    .background(Palette.background)
  }

  private var check: AppUpdates.Check { updates.check ?? .checking }

  @ViewBuilder private var glyph: some View {
    if check == .checking {
      Spinner()
    } else {
      let tone = check == .failed ? Palette.loss : Palette.info
      Image(systemName: UpdateLook.symbol)
        .font(Tokens.Typography.symbol)
        .foregroundStyle(tone)
        .frame(width: UpdateLook.chip, height: UpdateLook.chip)
        .background(tone.opacity(Tokens.Opacity.glow),
          in: RoundedRectangle(cornerRadius: UpdateLook.chipRadius, style: .continuous))
        .accessibilityHidden(true)
    }
  }

  private var title: LocalizedStringResource {
    switch check {
    case .checking: L10n.Updates.checking
    case .upToDate: L10n.Updates.upToDate
    case .available(let release): L10n.Updates.available(release.version)
    case .testFlight: L10n.Updates.testFlight
    case .direct: L10n.Updates.direct
    case .failed: L10n.Updates.failed
    }
  }

  /// The line under the title: this build, or the new version's first note.
  private var line: String? {
    switch check {
    case .upToDate, .testFlight: updates.shownBuild
    case .available(let release): release.notes
    case .direct: String(localized: L10n.Updates.directLine)
    case .checking, .failed: nil
    }
  }

  @ViewBuilder private var buttons: some View {
    switch check {
    case .checking:
      close(L10n.Updates.later, primary: false)
    case .upToDate, .direct:
      close(L10n.Updates.done, primary: true)
    case .available:
      close(L10n.Updates.later, primary: false)
      install(L10n.Updates.openAppStore)
    case .testFlight:
      close(L10n.Updates.done, primary: false)
      install(L10n.Updates.openTestFlight)
    case .failed:
      close(L10n.Updates.done, primary: false)
      Button {
        Task { await updates.checkNow() }
      } label: {
        Text(L10n.Updates.tryAgain)
      }
      .buttonStyle(.action(.primary, size: .compact))
      .keyboardShortcut(.defaultAction)
    }
  }

  private func close(_ label: LocalizedStringResource, primary: Bool) -> some View {
    Button {
      updates.check = nil
    } label: {
      Text(label)
    }
    .buttonStyle(.action(primary ? .primary : .secondary, size: .compact))
    .keyboardShortcut(primary ? .defaultAction : .cancelAction)
  }

  private func install(_ label: LocalizedStringResource) -> some View {
    Button {
      if let address = updates.installAddress { openURL(address) }
      updates.check = nil
    } label: {
      Text(label)
    }
    .buttonStyle(.action(.primary, size: .compact))
    .keyboardShortcut(.defaultAction)
    .disabled(updates.installAddress == nil)
  }
}

#Preview {
  UpdateCheckSheet()
}
