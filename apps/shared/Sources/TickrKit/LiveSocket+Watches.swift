import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The routes each owner watches and the ticks that tell it of their changes.
extension LiveSocket {
  /// Watch `watches` for `owner` (a screen's model), replacing what it watched before. The socket
  /// watches every owner's routes; each new document or newer build is told on `updates()` by name.
  public func watch(owner: String, _ watches: [Watch]) {
    launch()
    guard owners[owner] != watches else { return }
    owners[owner] = watches.isEmpty ? nil : watches
    let names = Set(watched().map(\.name))
    docs = docs.filter { names.contains($0.key) }
    confirmed.formIntersection(names)
    builds = builds.filter { names.contains($0.key) }
    sendWatches()
  }

  /// Ticks once whenever one of `owner`'s watches got a new document or a newer build, or the
  /// socket ended (then every read of the owner fails until it is back). Ticks that come while
  /// the owner is still reading collapse into one.
  public func changes(owner: String) -> AsyncStream<Void> {
    let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let id = UUID()
    listeners[id] = (owner, continuation)
    continuation.onTermination = { _ in Task { await self.dropListener(id) } }
    return stream
  }

  /// When the bot last built watch `name`'s document; nil before the first.
  public func builtAt(_ name: String) -> Date? { builds[name] }

  private func dropListener(_ id: UUID) {
    listeners[id] = nil
  }

  func watched() -> [Watch] {
    var seen: Set<String> = []
    return owners.keys.sorted().flatMap { owners[$0] ?? [] }.filter { seen.insert($0.name).inserted }
  }

  func sendWatches() {
    guard let frame = watchFrame() else { return }
    Task { await self.transmit(frame, failing: nil) }
  }

  /// The watch frame of every owner's watches but `dropped`, naming no held document for those
  /// `asking` (the bot sends them even when unchanged); nil before the hello.
  func watchFrame(without dropped: Set<String> = [], asking: Set<String> = []) -> String? {
    guard let epoch = hello?.epoch, wire != nil else { return nil }
    let items = watched().filter { !dropped.contains($0.name) }.map { watch in
      let have = asking.contains(watch.name) ? nil : docs[watch.name].flatMap { held in
        held.epoch == epoch && held.doc.status == APIClient.ok
          ? LiveHaveV1(epoch: epoch, sha256: held.doc.sha256) : nil
      }
      return LiveWatchItemV1(watch: watch.name, path: watch.path, have: have)
    }
    guard let data = try? Wire.encoder().encode(LiveWatchV1(id: nextId(Self.watchPrefix), watches: items)) else {
      return nil
    }
    return String(bytes: data, encoding: .utf8)
  }
}
