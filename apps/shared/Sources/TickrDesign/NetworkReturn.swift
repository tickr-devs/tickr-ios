import Network
import SwiftUI

public extension View {
  /// Runs `action` each time this device's network comes back: a path that was not satisfied
  /// becomes satisfied, or a satisfied path moves to another interface (Wi-Fi to mobile data).
  /// A link to the bot that is down then tries at once instead of waiting for its next scheduled
  /// try, which comes only every `ReadFailures.quietPollSeconds` once the server stopped answering.
  func onNetworkReturn(_ action: @escaping @MainActor @Sendable () async -> Void) -> some View {
    task {
      var last: NWPath?
      for await path in NWPathMonitor() {
        defer { last = path }
        guard path.status == .satisfied, let last else { continue }
        let cameBack = last.status != .satisfied
        let moved = last.availableInterfaces.first?.type != path.availableInterfaces.first?.type
        if cameBack || moved { await action() }
      }
    }
  }
}
