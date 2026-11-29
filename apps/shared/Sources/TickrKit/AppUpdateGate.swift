import Foundation

/// Whether the bot still serves this build (docs/api.md, "App builds"). It closes when the bot
/// refuses a request with 409 `app_update_required`, and a read of GET /app-support (at launch,
/// "Check again") opens or closes it by the bot's minimum for this platform. A read that fails
/// changes nothing: it neither closes an open gate nor opens a closed one, and no command is ever
/// sent to find out. One per app run (`Container.appUpdateGate`), for every screen.
@MainActor
@Observable
public final class AppUpdateGate {
  public enum State: Sendable, Equatable {
    /// Not read yet: the screens show.
    case unknown
    case served
    /// Every screen gives way to "Update required".
    case tooOld
  }

  public private(set) var state = State.unknown
  /// A read of the minimum is on its way.
  public private(set) var checking = false
  @ObservationIgnored private let build: AppBuild?

  /// `build` nil (a test host): nothing is ever read, the gate stays open.
  public init(build: AppBuild?) {
    self.build = build
  }

  /// Whether "Update required" replaces the screens.
  public var blocks: Bool { state == .tooOld }

  /// The bot refused a request of this build as too old.
  public func refused() {
    state = .tooOld
  }

  /// Reads the bot's minimum at `endpoint` and compares this build with it. Returns whether it
  /// was read; a failure keeps the state as it was.
  @discardableResult
  public func check(_ endpoint: APIClient.Endpoint) async -> Bool {
    guard let build, !checking else { return false }
    checking = true
    defer { checking = false }
    guard let support = try? await Container.shared.appSupportClient(endpoint).appSupport() else { return false }
    state = build.isServed(by: support) ? .served : .tooOld
    return true
  }
}
