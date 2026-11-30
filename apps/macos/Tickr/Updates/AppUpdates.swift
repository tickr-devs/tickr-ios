import Foundation
import TickrKit

/// What the app knows of newer versions (mockup v233, boards MacUpdates, IOSUpdates,
/// IPadUpdates): the App Store's newest version for an App Store build ("Version X is available"
/// on Overview and in Settings), and the answer of the Mac's "Check for Updates…". Only advisory:
/// whether the bot still serves this build is `AppUpdateGate`. One per app run
/// (`Container.appUpdates`).
@MainActor
@Observable
public final class AppUpdates {
  /// The Mac's "Check for Updates…" sheet.
  public enum Check: Sendable, Equatable {
    case checking
    case upToDate
    case available(StoreRelease)
    /// A TestFlight build: TestFlight brings its updates.
    case testFlight
    /// A build the App Store did not sign (from Xcode or a local archive): its updates
    /// come with the next install.
    case direct
    /// No source of updates could be read.
    case failed
  }

  /// UserDefaults key: the version whose Overview card was closed; a newer one shows it again.
  static let dismissedKey = "updateCardDismissedVersion"

  /// Where this build was installed from; nil until read.
  public private(set) var channel: UpdateChannel?
  /// A newer App Store version, nil when there is none or it is unknown.
  public private(set) var available: StoreRelease?
  /// The manual check's sheet shows while this is set.
  public var check: Check?
  @ObservationIgnored private let build: AppBuild?
  @ObservationIgnored private let defaults: UserDefaults
  /// The version whose card was closed.
  private var dismissed: String?

  public init(build: AppBuild?, defaults: UserDefaults = .standard) {
    self.build = build
    self.defaults = defaults
    dismissed = defaults.string(forKey: Self.dismissedKey)
  }

  /// This build: "0.1 (12)" in Settings.
  public var shownBuild: String? { build?.shown }

  /// Whether Overview shows "Version X is available": a newer version whose card was not closed.
  public var showsCard: Bool {
    guard let available else { return false }
    return available.version != dismissed
  }

  /// Where "Update" goes: the App Store page of an App Store build, else the TestFlight app.
  public var installAddress: URL? {
    StoreLookup.installAddress(channel ?? .unknown, platform: build?.platform)
  }

  /// Reads the channel and, for an App Store build, the store's newest version. Quiet: a failure
  /// shows nothing and leaves what was known.
  public func refresh() async {
    _ = await lookUp()
  }

  /// "Check for Updates…": the sheet shows checking, then the answer. A sheet closed while it
  /// checks stays closed.
  public func checkNow() async {
    check = .checking
    let answer: Check
    switch await readChannel() {
    case .testFlight:
      answer = .testFlight
    case .direct:
      answer = .direct
    case .unknown:
      answer = .failed
    case .appStore:
      switch await lookUp() {
      case .newer(let release): answer = .available(release)
      case .current: answer = .upToDate
      case .unknown: answer = .failed
      }
    }
    if check == .checking { check = answer }
  }

  /// Closes the Overview card until a newer version.
  public func dismissCard() {
    guard let version = available?.version else { return }
    dismissed = version
    defaults.set(version, forKey: Self.dismissedKey)
  }

  /// The channel, read once per run; an unknown one is read again next time.
  private func readChannel() async -> UpdateChannel {
    if let channel { return channel }
    let read = await UpdateChannel.current()
    if read != .unknown { channel = read }
    return read
  }

  /// What the App Store's record says of this build.
  private enum Lookup {
    case newer(StoreRelease)
    case current
    /// Not an App Store build, no public record, or no readable answer.
    case unknown
  }

  /// Reads the App Store's newest version; a readable answer sets `available`, any other keeps it.
  private func lookUp() async -> Lookup {
    guard let build, await readChannel() == .appStore,
      let release = await StoreLookup.newest(of: build, bundleID: Bundle.main.bundleIdentifier)
    else { return .unknown }
    guard build.isOlder(than: release.version) else {
      available = nil
      return .current
    }
    available = release
    return .newer(release)
  }
}
