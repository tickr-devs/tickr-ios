#if canImport(Speech)
import AVFoundation
import Speech

/// The microphone written down by the system's dictation, on the device (Speech framework). From
/// iOS and macOS 27, where the framework brings the microphone's sound itself.
@available(iOS 27, macOS 27, *)
actor MicrophoneListener: SpeechListener {
  private var session: AVCaptureSession?
  /// Hands the sound to the recognizer until it is cancelled, then asks for the last words.
  private var hearing: Task<Void, any Error>?

  func languages() async -> [Locale] { await DictationTranscriber.supportedLocales }

  func listen(in language: Locale) async throws -> AsyncThrowingStream<SpokenPhrase, any Error> {
    guard await AVCaptureDevice.requestAccess(for: .audio) else { throw SpeechRefusal.microphone }
    guard let microphone = AVCaptureDevice.default(.microphone, for: .audio, position: .unspecified)
    else { throw SpeechRefusal.noMicrophone }
    let transcriber = DictationTranscriber(locale: language, preset: .progressiveLongDictation)
    if let download = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
      try await download.downloadAndInstall()
    }
    let analyzer = SpeechAnalyzer(modules: [transcriber])
    let provider = try await CaptureInputSequenceProvider.providerWithSession(
      from: microphone, compatibleWith: [transcriber], priority: nil)
    let sound = provider.analyzerInputs
    let session = provider.captureSession
    self.session = session
    session.startRunning()
    hearing = Task {
      if let end = try await analyzer.analyzeSequence(sound) {
        try await analyzer.finalizeAndFinish(through: end)
      } else {
        await analyzer.cancelAndFinishNow()
      }
    }
    let results = transcriber.results
    return AsyncThrowingStream { phrases in
      Task {
        do {
          for try await result in results {
            phrases.yield(SpokenPhrase(String(result.text.characters), isFinal: result.isFinal))
          }
          phrases.finish()
        } catch {
          phrases.finish(throwing: error)
        }
      }
    }
  }

  func stop() async {
    hearing?.cancel()
    _ = try? await hearing?.value
    hearing = nil
    session?.stopRunning()
    session = nil
  }
}
#endif
