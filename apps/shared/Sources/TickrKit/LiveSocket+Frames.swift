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
      replies.removeValue(forKey: reply.id)?.resume(returning: reply)
    case .doc(let doc):
      take(doc)
    case .beat(let beat):
      for item in beat.fresh {
        // A fresh build the bot did not send matched the document held: it answers again.
        if docs[item.watch]?.epoch == hello?.epoch, confirmed.insert(item.watch).inserted {
          resumeReads(item.watch)
        }
        guard builds[item.watch].map({ item.builtAt.date > $0 }) ?? true else { continue }
        builds[item.watch] = item.builtAt.date
        notify(item.watch)
      }
    case .unknown:
      return
    }
  }

  func take(_ doc: LiveDocV1) {
    guard let epoch = hello?.epoch, watched().contains(where: { $0.name == doc.watch }) else { return }
    // The same revision comes again when a pull asked for it.
    if let held = docs[doc.watch], held.epoch == epoch, doc.rev < held.doc.rev { return }
    docs[doc.watch] = (epoch, doc)
    confirmed.insert(doc.watch)
    builds[doc.watch] = doc.builtAt.date
    notify(doc.watch)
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

  func transmit(_ text: String, failing id: String?) async {
    do {
      guard let wire else { throw URLError(.networkConnectionLost) }
      try await wire.send(text)
    } catch {
      if let id { replies.removeValue(forKey: id)?.resume(throwing: URLError(.networkConnectionLost)) }
    }
  }
}
