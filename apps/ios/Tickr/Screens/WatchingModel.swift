import Foundation
import Observation
import TickrDesign
import TickrKit

/// The symbols the strategy is watching closely today (GET /watching), read again every few
/// seconds while the Positions tab is on screen. Read-only; a failed read keeps the last rows and
/// says why, with when they were read (board CardStale).
@MainActor
@Observable
final class WatchingModel {
  /// The rows of `day`, once read.
  private(set) var watching: WatchingV1?
  /// When the rows were read, whether the latest read failed and when the next is due.
  private(set) var read = CardRead()
  /// Why the rows could not be read, if they could not.
  var failure: String? { read.failure }
  /// The card's strip, or nil while its reads answer.
  var stale: CardStale? { read.stale(.model, hasData: watching != nil) }
  /// The rows' bot and day, for Retry.
  @ObservationIgnored private var shownDay: WireDate?
  /// The bot the rows came from; another bot's rows are never shown.
  @ObservationIgnored private var source: URL?

  /// The bot's API at `url`, from the container, with the paired token only where it may go.
  private func client(_ url: URL) -> APIClient {
    Container.shared.apiClient(Container.shared.appModel().connection.endpoint(for: url))
  }

  /// Read the rows of `day` until cancelled.
  func follow(_ url: URL, day: WireDate) async {
    while !Task.isCancelled {
      await load(url, day: day)
      try? await Task.sleep(for: .seconds(ChartModel.liveReloadSeconds))
    }
  }

  /// Read the rows of `day` once. Another day's rows are never shown under this one.
  func load(_ url: URL, day: WireDate) async {
    if watching?.day != day || source != url || shownDay != day {
      watching = nil
      read = CardRead()
      source = url
      shownDay = day
    }
    do {
      let rows = try await client(url).watching(day: day)
      guard rows.day == day, source == url else { return }
      RowMotion.show(rows, over: watching) { watching = rows }
      read.answered()
    } catch is CancellationError {
      return
    } catch where ErrorText.isLinkFailure(error) {
      return  // the link's: the header speaks for it, the card keeps its rows
    } catch {
      read.failed(ErrorText.text(error))
    }
  }

  /// Retry on the card's strip: reads the rows again, at most `ReadFailures.tryLimitSeconds`. True
  /// when the read answered.
  func retry() async -> Bool {
    guard let source, let shownDay else { return false }
    let finished = await ManualRead.limited { await self.load(source, day: shownDay) }
    return finished && read.failure == nil
  }
}
