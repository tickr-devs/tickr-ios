import TickrDesign

/// When the command toasts leave: each once its time is up. A finger resting on a toast stops its
/// time, which starts again from the beginning when the finger lifts.
@MainActor
final class ToastTimers {
  /// How long a toast stays.
  private let time: Duration
  private var leaving: [String: @MainActor () -> Void] = [:]
  private var tasks: [String: Task<Void, Never>] = [:]
  /// The toast a finger rests on.
  private var held: String?

  init(time: Duration = .seconds(Tokens.Hold.noticeSeconds)) { self.time = time }

  /// The toast `id` appeared or says something new: `leave` runs when its time is up.
  func start(_ id: String, leave: @escaping @MainActor () -> Void) {
    leaving[id] = leave
    run(id)
  }

  /// A finger came down on the toast `id`, or left them all (nil).
  func hold(_ id: String?) {
    let before = held
    held = id
    if let id { tasks.removeValue(forKey: id)?.cancel() }
    if let before, before != id { run(before) }
  }

  /// The toast `id` is gone.
  func stop(_ id: String) {
    tasks.removeValue(forKey: id)?.cancel()
    leaving[id] = nil
  }

  private func run(_ id: String) {
    tasks.removeValue(forKey: id)?.cancel()
    guard held != id, leaving[id] != nil else { return }
    tasks[id] = Task { [weak self, time] in
      try? await Task.sleep(for: time)
      guard !Task.isCancelled, let leave = self?.leaving[id] else { return }
      self?.stop(id)
      leave()
    }
  }
}
