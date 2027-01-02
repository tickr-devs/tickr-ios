import SwiftUI
import TickrKit

/// The message to the AI: typed or dictated, changed as long as needed, then sent.
struct BacktestComposer: View {
  @Bindable var chat: BacktestChat
  @FocusState private var typing: Bool
  @State private var choosing = false

  /// Symbols of the buttons beside the field.
  static let microphone = "mic"
  static let send = "arrow.up"
  static let stop = "stop.fill"
  /// Lines of the message before it scrolls.
  static let fieldLines = 1...6

  private var dictation: Dictation { chat.dictation }
  private var hears: Bool { dictation.state != .off }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      field
      foot
    }
    .padding(Tokens.Space.m)
  }

  private var field: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.large, style: .continuous)
    return HStack(alignment: .bottom, spacing: Tokens.Space.s) {
      TextField(text: $chat.draft, prompt: Text(BacktestText.aiPlaceholder), axis: .vertical) {
        Text(BacktestText.aiMessage)
      }
      .lineLimit(Self.fieldLines)
      .textFieldStyle(.plain)
      .font(Tokens.Typography.callout)
      .focused($typing)
      // What is heard replaces the last words, so nothing is typed between them.
      .disabled(hears)
      .onSubmit { Task { await chat.ask() } }
      .padding(.vertical, Tokens.Space.s)
      .accessibilityIdentifier(BacktestID.aiMessage)
      if dictation.isOffered { microphone }
      send
    }
    .padding(.leading, Tokens.Space.m)
    .padding([.vertical, .trailing], Tokens.Space.xs)
    .background(Palette.chipFill, in: shape)
    .overlay { shape.strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin).allowsHitTesting(false) }
    .contentShape(shape)
    .onTapGesture { typing = true }
  }

  private var microphone: some View {
    Button {
      if hears {
        Task { await dictation.finish() }
      } else {
        typing = false
        dictation.start(after: chat.draft) { chat.draft = $0 }
      }
    } label: {
      Label { Text(hears ? BacktestText.dictateDone : BacktestText.dictate) } icon: {
        Image(systemName: hears ? Self.stop : Self.microphone)
      }
    }
    .buttonStyle(IconButtonStyle(hears ? .loss : .neutral))
    .accessibilityIdentifier(BacktestID.aiDictate)
  }

  @ViewBuilder private var send: some View {
    if chat.answering {
      Button { Task { await chat.stop() } } label: {
        Label { Text(BacktestText.aiStop) } icon: { Image(systemName: Self.stop) }
      }
      .buttonStyle(IconButtonStyle())
    } else {
      Button { Task { await chat.ask() } } label: {
        Label { Text(BacktestText.aiSend) } icon: { Image(systemName: Self.send) }
      }
      .buttonStyle(IconButtonStyle(filled: true))
      .disabled(!chat.takesQuestions || chat.overLimit > 0 || chat.draft.allSatisfy(\.isWhitespace))
      .accessibilityIdentifier(BacktestID.aiSend)
    }
  }

  // MARK: Under the field

  private var foot: some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
      note
      Spacer(minLength: .zero)
      if dictation.isOffered, let language = dictation.language { languages(language) }
    }
    .font(Tokens.Typography.caption)
  }

  @ViewBuilder private var note: some View {
    if chat.overLimit > 0 {
      Text(BacktestText.aiTooLong("\(chat.overLimit)")).foregroundStyle(Palette.warningText)
    } else if dictation.state == .preparing {
      words(BacktestText.dictatePreparing)
    } else if hears {
      words(BacktestText.dictateListening)
    } else if let refusal = dictation.refusal {
      Text(refusal == .microphone ? BacktestText.dictateRefused : BacktestText.dictateNoMicrophone)
        .foregroundStyle(Palette.warningText)
    } else if let failure = dictation.failure {
      ReadFailureNote(BacktestText.dictateFailed, detail: failure, defersToConnection: false)
    } else {
      words(BacktestText.aiContext)
    }
  }

  private func words(_ text: LocalizedStringResource) -> some View {
    Text(text).foregroundStyle(Palette.textQuaternary).fixedSize(horizontal: false, vertical: true)
  }

  private func languages(_ language: Locale) -> some View {
    Button { choosing = true } label: {
      HStack(spacing: Tokens.Space.xs) {
        Text(verbatim: Self.name(language))
        Image(systemName: Symbols.next).font(Tokens.Typography.chevron)
      }
      .foregroundStyle(Palette.infoText)
    }
    .buttonStyle(.glyph)
    .disabled(hears)
    .accessibilityLabel(Text(BacktestText.dictateLanguage))
    .accessibilityValue(Text(verbatim: Self.name(language)))
    .choiceSheet(isPresented: $choosing, title: BacktestText.dictateLanguage,
      groups: [ChoiceGroup(nil, options: dictation.languages.map { ChoiceOption(id: $0.identifier, name: Self.name($0)) })],
      selected: language.identifier) { chosen in
      if let found = dictation.languages.first(where: { $0.identifier == chosen }) { dictation.choose(found) }
    }
  }

  /// The language's name in the app's language.
  static func name(_ language: Locale) -> String {
    Locale.current.localizedString(forIdentifier: language.identifier) ?? language.identifier
  }
}
