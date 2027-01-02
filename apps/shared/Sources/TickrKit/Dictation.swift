import Foundation
import Observation

/// Words heard so far: `isFinal` ones stay, others are replaced by the next phrase.
public struct SpokenPhrase: Hashable, Sendable {
  public let text: String
  public let isFinal: Bool

  public init(_ text: String, isFinal: Bool) {
    self.text = text
    self.isFinal = isFinal
  }
}

/// Why nothing is being heard.
public enum SpeechRefusal: Error, Hashable {
  /// The person has not allowed the microphone.
  case microphone
  case noMicrophone
}

/// The device's own recognition of speech. Nothing heard leaves the device.
public protocol SpeechListener: Sendable {
  /// The languages it can write, also those the device still has to download.
  func languages() async -> [Locale]
  /// Starts listening. The phrases end after `stop()`, once the last words are final.
  func listen(in language: Locale) async throws -> AsyncThrowingStream<SpokenPhrase, any Error>
  func stop() async
}

/// Dictation into a message field: the words appear as they are said, after what was already there,
/// and stay there to be changed before they are sent.
@MainActor
@Observable
public final class Dictation {
  public enum State: Hashable, Sendable { case off, preparing, listening, finishing }

  /// Where the chosen language is kept.
  static let languageKey = "backtest.dictation.language"
  /// Between what was there and what is said.
  static let gap = " "

  public private(set) var state = State.off
  /// Why the last dictation ended by itself.
  public private(set) var refusal: SpeechRefusal?
  public private(set) var failure: String?
  /// The languages to choose from, the person's own first.
  public private(set) var languages: [Locale] = []
  public private(set) var language: Locale?

  @ObservationIgnored private let listener: (any SpeechListener)?
  @ObservationIgnored private let store: UserDefaults
  @ObservationIgnored private let preferred: [String]
  @ObservationIgnored private var hearing: Task<Void, Never>?

  public init(
    listener: (any SpeechListener)?, store: UserDefaults = .standard, preferred: [String] = Locale.preferredLanguages
  ) {
    self.listener = listener
    self.store = store
    self.preferred = preferred
  }

  /// This system can dictate here; without it the keyboard's own dictation is still there.
  public var isOffered: Bool { language != nil }

  /// Reads which languages there are.
  public func prepare() async {
    guard let listener, languages.isEmpty else { return }
    let found = await listener.languages()
    let own = preferred.map { Locale(identifier: $0) }.compactMap { wanted in
      // "en" alone means the country where most speak it, not the first English of the list.
      let region = wanted.region ?? Locale(identifier: wanted.language.maximalIdentifier).region
      return found.first { $0.language.languageCode == wanted.language.languageCode && $0.region == region }
        ?? found.first { $0.language.languageCode == wanted.language.languageCode }
    }
    var seen = Set<String>()
    languages = (own + found.sorted { $0.identifier < $1.identifier }).filter { seen.insert($0.identifier).inserted }
    let kept = store.string(forKey: Self.languageKey)
    language = languages.first { $0.identifier == kept } ?? languages.first
  }

  public func choose(_ language: Locale) {
    self.language = language
    store.set(language.identifier, forKey: Self.languageKey)
  }

  /// Starts writing what is said after `before`; `write` gets the whole message each time.
  public func start(after before: String, write: @escaping @MainActor (String) -> Void) {
    guard state == .off, let listener, let language else { return }
    state = .preparing
    (refusal, failure) = (nil, nil)
    hearing = Task {
      do {
        let phrases = try await listener.listen(in: language)
        // Finished while the language was being prepared.
        if state == .finishing { await listener.stop() } else { state = .listening }
        var kept = before
        for try await phrase in phrases {
          let words = Self.join(kept, phrase.text)
          if phrase.isFinal { kept = words }
          write(words)
        }
      } catch let error as SpeechRefusal {
        refusal = error
      } catch {
        failure = ErrorText.describe(error)
      }
      await listener.stop()
      state = .off
    }
  }

  /// Stops listening and waits for the last words.
  public func finish() async {
    guard state != .off else { return }
    let listened = state == .listening
    state = .finishing
    if listened { await listener?.stop() }
    await hearing?.value
  }

  static func join(_ before: String, _ words: String) -> String {
    let words = words.trimmingCharacters(in: .whitespaces)
    guard !before.isEmpty, !words.isEmpty, before.last?.isWhitespace != true else { return before + words }
    return before + gap + words
  }
}
