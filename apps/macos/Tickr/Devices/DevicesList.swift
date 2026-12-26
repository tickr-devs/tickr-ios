import SwiftUI
import TickrDesign
import TickrKit

/// The devices signed in to the account (boards PDevices, IOSDevices): this one, then the others,
/// each opening to its facts and to its sign-out, and under them the sign-out of all the others. The
/// one list of the Mac, the iPad and the iPhone; each app puts it on its own page.
public struct DevicesList: View {
  let client: APIClient
  /// Each command's line stands beside its button, where the page is wide enough for both.
  let wide: Bool
  @State private var list = Container.shared.signedInDevices()

  /// SF Symbol of a sign-out.
  static let signOutSymbol = "rectangle.portrait.and.arrow.right"
  /// SF Symbol of an iPhone.
  static let phoneSymbol = "iphone"
  /// SF Symbol of an iPad.
  static let padSymbol = "ipad"
  /// SF Symbol of a Mac.
  static let macSymbol = "laptopcomputer"
  /// SF Symbol of a browser's sign-in.
  static let webSymbol = "globe"
  /// SF Symbol of a sign-in that did not say what it is.
  static let unknownSymbol = "questionmark.circle"
  /// Accessibility id of the sign-out of every other device, for the UI tests.
  static let othersID = "devices-sign-out-others"

  public init(client: APIClient, wide: Bool) {
    self.client = client
    self.wide = wide
  }

  public var body: some View {
    Group {
      if let error = list.error {
        SettingsCard(DeviceText.title) {
          ReadFailureNote(DeviceText.readFailed, detail: error)
          Button { Task { await list.read(client) } } label: { Text(BrokerAccountText.tryAgain) }
            .buttonStyle(.command(.secondary(.accent)))
            .fixedSize()
        }
      }
      if let others = list.others {
        if let this = list.this {
          SettingsCard(DeviceText.thisDevice) { row(this, own: true) }
        }
        if !others.isEmpty {
          SettingsCard(DeviceText.others) {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
              ForEach(others) { device in
                if device.id != others.first?.id { Divider() }
                row(device, own: false)
              }
            }
          } trailing: {
            Text(verbatim: String(others.count))
              .font(Tokens.Typography.annotation)
              .foregroundStyle(Palette.textQuaternary)
          }
          signOutAll
        }
      } else if list.notServed {
        SettingsCard(DeviceText.title) {
          Text(DeviceText.notServed)
            .font(Tokens.Typography.body)
            .foregroundStyle(Palette.textTertiary)
        }
      } else if list.error == nil {
        SettingsCard(DeviceText.title) {
          Skeleton(L10n.Common.loading) { SkeletonLines(Tokens.Loading.fewLines) }
        }
      }
    }
    .task(id: client.baseURL) { await list.follow(client) }
  }

  private func row(_ device: DeviceCard, own: Bool) -> some View {
    RowExpander {
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        if let app = device.app { fact(DeviceText.app, app) }
        if let system = device.system { fact(DeviceText.system, system) }
        if let at = device.signedInAt { fact(DeviceText.signedIn, DeviceCard.moment(at)) }
        if let at = device.lastActiveAt { fact(DeviceText.lastActive, DeviceCard.moment(at)) }
        // This device signs out on the account's page: the bot refuses it here.
        if !own {
          command(.device(device.id), DeviceText.signOut, line: DeviceText.signOutLine, seconds: Tokens.Hold.startSeconds)
            .padding(.top, Tokens.Space.xs)
        }
      }
      .padding(.top, Tokens.Space.xs)
    } label: {
      HStack(spacing: Tokens.Space.m) {
        SettingsTile(systemImage: Self.symbol(device.family))
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          Text(verbatim: device.name)
            .font(Tokens.Typography.body.weight(.semibold))
            .foregroundStyle(Palette.textPrimary)
          line(device, own: own)
            .font(Tokens.Typography.callout)
            .foregroundStyle(Palette.textTertiary)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
      }
      .touchTarget()
    }
  }

  /// Under the name: this device's system and app, another's last activity.
  private func line(_ device: DeviceCard, own: Bool) -> Text {
    if !own, let active = device.active(now: list.readAt ?? .distantPast) { return Text(active) }
    let facts = [device.system, device.app].compactMap(\.self)
    return facts.isEmpty ? Text(DeviceText.noDetails) : Text(verbatim: facts.joined(separator: Format.itemSeparator))
  }

  private func fact(_ title: LocalizedStringResource, _ value: String) -> some View {
    LabeledContent {
      Text(verbatim: value)
        .foregroundStyle(Palette.textPrimary)
        .textSelection(.enabled)
    } label: {
      Text(title).foregroundStyle(Palette.textTertiary)
    }
    .font(Tokens.Typography.callout)
  }

  private var signOutAll: some View {
    command(.others, DeviceText.signOutOthers, line: DeviceText.signOutOthersLine, seconds: Tokens.Hold.closeAllSeconds)
      .accessibilityIdentifier(Self.othersID)
      .padding(Tokens.Space.m)
      .frame(maxWidth: .infinity, alignment: .leading)
      .tickrCard(radius: Tokens.Notifications.cardRadius)
  }

  /// A held sign-out with its line; the line says instead that the bot did not confirm the last one.
  @ViewBuilder
  private func command(
    _ target: SignedInDevices.Target, _ title: LocalizedStringResource, line says: LocalizedStringResource, seconds: Double
  ) -> some View {
    let failed = list.failed == target
    let line = Text(failed ? DeviceText.signOutFailed : says)
    let card = ActionCard(Text(title), done: Text(DeviceText.signedOut), consequence: line, symbol: Self.signOutSymbol,
      tone: .loss, press: .hold(seconds: seconds), phase: list.signingOut == target ? .loading : .ready,
      busy: Text(DeviceText.signingOut)) {
      Task { await list.signOut(target, client) }
    }
    // One sign-out at a time: the others wait for its answer.
    .disabled(list.signingOut != nil && list.signingOut != target)
    if wide {
      LineBeside(line, tone: failed ? Palette.warningText : Palette.textTertiary) { card }
    } else {
      card
    }
  }

  static func symbol(_ family: DeviceCard.Family) -> String {
    switch family {
    case .iPhone: phoneSymbol
    case .iPad: padSymbol
    case .mac: macSymbol
    case .web: webSymbol
    case .unknown: unknownSymbol
    }
  }
}
