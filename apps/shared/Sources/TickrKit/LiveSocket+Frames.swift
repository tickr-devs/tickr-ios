import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The bot's frames as they come in, and the app's frames on their way out.
extension LiveSocket {
  func handle(_ text: String) {
    lastFrameAt = now()
    guard let frame = try? Wire.decoder().decode(LiveFrame.self, from: Data(text.utf8)) else { return }
    switch frame {
    case .hello(let hello):
      self.hello = hello
      sendWatches()
      for (_, waiter) in waiting { waiter.resume() }
      waiting = [:]
    case .reply(let reply):
      if reply.id == lastWatchId { settling = [] }
      replies.removeValue(forKey: reply.id)?.resume(returning: reply)
    case .doc(let doc):
      take(doc)
    case .patch(let patch):
      take(patch)
    case .beat(let beat):
      take(beat)
    case .unknown:
      return
    }
  }

  func take(_ beat: LiveBeatV1) {
    for item in beat.fresh where !settling.contains(item.watch) {
      // A fresh build the bot did not send matched the document held: it answers again.
      if docs[item.watch]?.epoch == hello?.epoch, confirmed.insert(item.watch).inserted {
        resumeReads(item.watch)
      }
      guard builds[item.watch].map({ item.builtAt.date > $0 }) ?? true else { continue }
      builds[item.watch] = item.builtAt.date
      notify(item.watch)
    }
  }

  func take(_ doc: LiveDocV1) {
    // The frames of one socket come in order, so each document is the watch's newest. Its `rev`
    // counts within one watch on one socket (it starts again on a new socket and when a pull sets
    // the watch anew), so it is never compared with a held document's.
    guard let epoch = hello?.epoch, !settling.contains(doc.watch),
      let watch = watched().first(where: { $0.name == doc.watch }) else { return }
    docs[doc.watch] = (epoch, watch.path, doc)
    confirmed.insert(doc.watch)
    builds[doc.watch] = doc.builtAt.date
    notify(doc.watch)
  }

  /// The held document with only what changed in it. After a patch of a document this app does not
  /// hold, or one it cannot apply, the held document is known to be old: it is dropped, and the bot
  /// is asked for the whole one. Frames of this watch still in flight are about the old state, so
  /// none is taken until the bot replied to that ask.
  func take(_ patch: LivePatchV1) {
    guard !settling.contains(patch.watch), let watch = watched().first(where: { $0.name == patch.watch }) else { return }
    guard let held = docs[patch.watch], held.epoch == hello?.epoch, held.path == watch.path,
      held.doc.sha256 == patch.base, let body = try? patch.change.applied(to: held.doc.body) else {
      docs[patch.watch] = nil
      settling.insert(patch.watch)
      askAgain([patch.watch])
      return
    }
    take(LiveDocV1(patch, body: body))
  }

  func notify(_ name: String) {
    for (_, listener) in listeners where owners[listener.owner]?.contains(where: { $0.name == name }) == true {
      listener.continuation.yield()
    }
    resumeReads(name)
  }

  func resumeReads(_ name: String) {
    for (_, waiter) in awaitingDoc.removeValue(forKey: name) ?? [:] { waiter.resume() }
  }

  /// The socket ended, so its documents no longer answer: reads waiting for one fail, and with
  /// `reread` every owner reads again. A socket the app stopped (it went to the background) asks
  /// no reads, which would fail and show an error until the next socket answers.
  func notifyAll(reread: Bool) {
    if reread {
      for (_, listener) in listeners { listener.continuation.yield() }
    }
    for (_, waiters) in awaitingDoc {
      for (_, waiter) in waiters { waiter.resume(throwing: URLError(.networkConnectionLost)) }
    }
    awaitingDoc = [:]
  }

  func nextId(_ prefix: String) -> String {
    counter += 1
    return "\(prefix)\(counter)"
  }

  /// Sends `text` on the current socket, or only on socket `socket` when named (a request goes
  /// out only on the socket it was asked on, never on the next one).
  func transmit(_ text: String, failing id: String?, socket: Int? = nil) async {
    do {
      guard let wire, socket.map({ $0 == sockets }) ?? true else { throw URLError(.networkConnectionLost) }
      try await wire.send(text)
    } catch {
      if let id { replies.removeValue(forKey: id)?.resume(throwing: URLError(.networkConnectionLost)) }
    }
  }
}
