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
  @State private var places = Container.shared.devicePlaces()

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
  /// SF Symbol of the command that shows the places.
  static let placesSymbol = "mappin.and.ellipse"
  /// Accessibility id of that command, for the UI tests.
  static let placesID = "devices-show-places"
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
        }
        if places.shown {
          if let credit = places.credit { note(credit) }
        } else if places.offered == true {
          showPlaces
        }
        if !others.isEmpty { signOutAll }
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
    .task(id: client.baseURL) {
      places.forget()
      await list.follow(client)
    }
    // Asked after each read of the list until the bot answered.
    .task {
      guard ProcessInfo.processInfo.arguments.contains("-framesDevices") else { return }
      try? await Task.sleep(for: .seconds(25))
      await places.show(client, reason: String())
    }
    .task(id: list.readAt) { if list.others != nil { await places.look(client) } }
    .onDisappear { places.forget() }
  }

  private func row(_ device: DeviceCard, own: Bool) -> some View {
    RowExpander {
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        if let app = device.app { fact(DeviceText.app, app) }
        if let system = device.system { fact(DeviceText.system, system) }
        let place = places[device.id]
        if let at = device.signedInAt { fact(DeviceText.signedIn, DeviceCard.moment(at)) }
        if let place { fact(DeviceText.signedInFrom, place.signedInFrom) }
        if let at = device.lastActiveAt { fact(DeviceText.lastActive, DeviceCard.moment(at)) }
        if let place { fact(DeviceText.lastFrom, place.lastFrom) }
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
    }
  }

  /// Under the name: this device's system and app, another's last activity; then, once shown, the city
  /// it was last used from.
  private func line(_ device: DeviceCard, own: Bool) -> Text {
    var facts = [device.system, device.app].compactMap(\.self)
    if !own, let active = device.active(now: list.readAt ?? .distantPast) { facts = [String(localized: active)] }
    if facts.isEmpty { facts = [String(localized: DeviceText.noDetails)] }
    if let place = places[device.id] {
      facts.append(place.lastFrom?.shortPlace ?? String(localized: DeviceText.placeUnknown))
    }
    return Text(verbatim: facts.joined(separator: Format.itemSeparator))
  }

  private func fact(_ title: LocalizedStringResource, _ value: String) -> some View {
    fact(title) { Text(verbatim: value) }
  }

  /// A place with its address under it; the address alone where no place is known for it.
  private func fact(_ title: LocalizedStringResource, _ from: DeviceAddressV1?) -> some View {
    fact(title) {
      VStack(alignment: .trailing, spacing: Tokens.Space.xxs) {
        if let place = from?.place { Text(verbatim: place) }
        if let from {
          Text(verbatim: from.address).font(Tokens.Typography.annotation)
        } else {
          Text(DeviceText.placeNotKnown)
        }
      }
      .multilineTextAlignment(.trailing)
    }
  }

  private func fact(_ title: LocalizedStringResource, @ViewBuilder value: () -> some View) -> some View {
    LabeledContent {
      value()
        .foregroundStyle(Palette.textPrimary)
        .textSelection(.enabled)
    } label: {
      Text(title).foregroundStyle(Palette.textTertiary)
    }
    .font(Tokens.Typography.callout)
  }

  /// Under the lists: how far to trust the places, and the credit their file asks for.
  private func note(_ credit: PlaceCredit) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(DeviceText.placesNote)
      Text(credit.text)
    }
    .font(Tokens.Typography.callout)
    .foregroundStyle(Palette.textTertiary)
    .fixedSize(horizontal: false, vertical: true)
    .padding(.horizontal, Tokens.Space.xs)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// Asks for Face ID or Touch ID, then shows where each device came from.
  private var showPlaces: some View {
    let failure = places.failure
    let line = failure.map { Text(verbatim: $0) } ?? Text(DeviceText.placesLine)
    let check = Text(verbatim: LiveText.name(places.check))
    return beside(line, failed: failure != nil) {
      ActionCard(Text(DeviceText.showPlaces), done: Text(DeviceText.showPlaces), consequence: line,
        symbol: Self.placesSymbol, tone: .info, phase: places.step == .ready ? .ready : .loading,
        busyLine: places.step == .asking ? check : nil, asks: check) {
        Task { await places.show(client, reason: String(localized: DeviceText.placesReason)) }
      }
    }
    .accessibilityIdentifier(Self.placesID)
    .commandPlate()
  }

  private var signOutAll: some View {
    command(.others, DeviceText.signOutOthers, line: DeviceText.signOutOthersLine, seconds: Tokens.Hold.closeAllSeconds)
      .accessibilityIdentifier(Self.othersID)
      .commandPlate()
  }

  /// A held sign-out with its line; the line says instead that the bot did not confirm the last one.
  private func command(
    _ target: SignedInDevices.Target, _ title: LocalizedStringResource, line says: LocalizedStringResource, seconds: Double
  ) -> some View {
    let failed = list.failed == target
    let line = Text(failed ? DeviceText.signOutFailed : says)
    return beside(line, failed: failed) {
      ActionCard(Text(title), done: Text(DeviceText.signedOut), consequence: line, symbol: Self.signOutSymbol,
        tone: .loss, press: .hold(seconds: seconds), phase: list.signingOut == target ? .loading : .ready,
        busy: Text(DeviceText.signingOut)) {
        Task { await list.signOut(target, client) }
      }
      // One sign-out at a time: the others wait for its answer.
      .disabled(list.signingOut != nil && list.signingOut != target)
    }
  }

  /// `card` with its line beside it where the page is `wide`; elsewhere the card writes it under itself.
  @ViewBuilder
  private func beside(_ line: Text, failed: Bool, @ViewBuilder card: () -> some View) -> some View {
    if wide {
      LineBeside(line, tone: failed ? Palette.warningText : Palette.textTertiary) { card() }
    } else {
      card()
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

private extension View {
  /// A command on a card of its own, under the lists.
  func commandPlate() -> some View {
    padding(Tokens.Space.m)
      .frame(maxWidth: .infinity, alignment: .leading)
      .tickrCard(radius: Tokens.Notifications.cardRadius)
  }
}
