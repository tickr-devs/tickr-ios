import SwiftUI
import TickrKit

/// The chat with the AI: what was asked, what it did and answered, the rules it proposes, and the
/// message field. Beside the Backtest on a wide screen, in a sheet elsewhere.
public struct BacktestAiPanel: View {
  @Bindable var chat: BacktestChat
  /// Shows over the screen: opening proposed rules closes it, so their result is seen.
  let covers: Bool
  @State private var renewing = false

  /// Before the title and on the button that opens the chat.
  static let symbol = "sparkles"
  static let close = "xmark"

  public init(chat: BacktestChat, covers: Bool) {
    self.chat = chat
    self.covers = covers
  }

  public var body: some View {
    VStack(spacing: .zero) {
      head
      Divider().overlay(Palette.separator)
      ScrollView {
        messages
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(Tokens.Space.l)
      }
      .defaultScrollAnchor(chat.answers.isEmpty ? .top : .bottom)
      .scrollDismissesKeyboard(.interactively)
      .scrollEdgeHints()
      Divider().overlay(Palette.separator)
      BacktestComposer(chat: chat)
    }
    .task(id: chat.answering) { await chat.read() }
    .task { await chat.dictation.prepare() }
    .onDisappear { Task { await chat.dictation.finish() } }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(BacktestID.ai)
  }

  private var head: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      HStack(spacing: Tokens.Space.s) {
        Image(systemName: Self.symbol).foregroundStyle(Palette.highlightText).accessibilityHidden(true)
        Text(BacktestText.askAI)
          .font(Tokens.Typography.callout.weight(.bold))
          .foregroundStyle(Palette.textPrimary)
          .accessibilityAddTraits(.isHeader)
        Spacer(minLength: Tokens.Space.s)
        if chat.chat?.renewable == true, !renewing {
          Button { renewing = true } label: { Text(BacktestText.aiNewChat) }
            .buttonStyle(.action(.ghost, size: .compact))
        }
        Button { chat.shown = false } label: {
          Label { Text(ListWords.close) } icon: { Image(systemName: Self.close) }
        }
        .buttonStyle(IconButtonStyle(compact: true))
      }
      if renewing {
        Text(BacktestText.aiNewChatWhy)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
        ViewThatFits(in: .horizontal) {
          HStack(spacing: Tokens.Space.s) { renewal }
          VStack(alignment: .leading, spacing: Tokens.Space.s) { renewal }
        }
      }
    }
    .padding(.horizontal, Tokens.Space.l)
    .padding(.vertical, Tokens.Space.m)
  }

  @ViewBuilder private var renewal: some View {
    Button(role: .destructive) {
      renewing = false
      Task { await chat.startNew() }
    } label: { Text(BacktestText.aiNewChat) }
      .buttonStyle(.action(size: .compact))
    Button { renewing = false } label: { Text(BacktestText.aiKeepChat) }
      .buttonStyle(.action(.ghost, size: .compact))
  }

  // MARK: Messages

  @ViewBuilder private var messages: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.l) {
      if let read = chat.chat {
        if read.answers.isEmpty { BacktestAiHello(chat: chat, workedPercent: read.workedPercent) }
        ForEach(read.answers, id: \.id) { answer in
          BacktestAiAnswer(chat: chat, answer: answer) { if covers { chat.shown = false } }
        }
        if let cause = read.cause {
          InfoCaption(verbatim: ApiText.prose(read.causeCodes, text: cause), tone: .warning)
        }
      } else if let failure = chat.failure {
        ReadFailureNote(BacktestText.aiUnread, detail: failure)
      } else {
        Skeleton(nil) { SkeletonLines(Tokens.Loading.lines) }
      }
      if let refusal = chat.refusal {
        ReadFailureNote(BacktestText.aiNotSent, detail: refusal, defersToConnection: false)
      }
    }
  }
}

/// An empty chat: what the AI does, and questions to start with.
private struct BacktestAiHello: View {
  let chat: BacktestChat
  let workedPercent: Int

  private var questions: [LocalizedStringResource] {
    let usual = [BacktestText.aiSuggestLoss, BacktestText.aiSuggestFewer, BacktestText.aiSuggestStop]
    return (chat.stock.map { [BacktestText.aiSuggestTrade($0.symbol)] } ?? []) + usual
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      Text(BacktestText.aiHello("\(workedPercent)"))
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
      ForEach(questions, id: \.key) { question in
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.large, style: .continuous)
        Button { Task { await chat.ask(String(localized: question)) } } label: {
          Text(question)
            .font(Tokens.Typography.callout)
            .foregroundStyle(Palette.textPrimary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(Tokens.Space.m)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.touchTarget, alignment: .leading)
            .overlay(shape.strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin))
            .contentShape(shape)
        }
        .buttonStyle(.glyph)
        .disabled(!chat.takesQuestions)
        .accessibilityIdentifier(BacktestID.aiQuestion)
      }
    }
  }
}

/// One question with its answer so far.
private struct BacktestAiAnswer: View {
  let chat: BacktestChat
  let answer: BacktestAnswerV1
  let opened: @MainActor () -> Void

  /// The corner of a question at the side of the one who asked.
  static let tail: CGFloat = 4

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      question
      ForEach(Array(answer.steps.enumerated()), id: \.offset) { step($0.element) }
      if answer.state == .working, answer.steps.allSatisfy(\.done) { line(BacktestText.aiThinking, done: false) }
      if !answer.text.isEmpty {
        Text(verbatim: answer.text)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textSecondary)
          .textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
      }
      ForEach(Array(answer.proposals.enumerated()), id: \.offset) { proposal in
        BacktestProposalCard(chat: chat, proposal: proposal.element, asked: answer.rules, opened: opened)
      }
      end
    }
  }

  private var question: some View {
    Text(verbatim: answer.question)
      .font(Tokens.Typography.callout)
      .foregroundStyle(Palette.textPrimary)
      .textSelection(.enabled)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, Tokens.Space.m)
      .padding(.vertical, Tokens.Space.s)
      .background(Palette.selection, in: UnevenRoundedRectangle(
        topLeadingRadius: Tokens.Radius.large, bottomLeadingRadius: Tokens.Radius.large,
        bottomTrailingRadius: Self.tail, topTrailingRadius: Tokens.Radius.large, style: .continuous))
      .frame(maxWidth: .infinity, alignment: .trailing)
      .padding(.leading, Tokens.Space.xxl)
  }

  private func step(_ step: BacktestAnswerStepV1) -> some View {
    line(Self.name(step), done: step.done || answer.state != .working)
  }

  private func line(_ words: LocalizedStringResource, done: Bool) -> some View {
    HStack(spacing: Tokens.Space.s) {
      if done {
        Image(systemName: Symbols.done).foregroundStyle(Palette.profitText)
      } else {
        ProgressView().controlSize(.mini)
      }
      Text(words)
    }
    .font(Tokens.Typography.caption)
    .foregroundStyle(Palette.textTertiary)
    .accessibilityElement(children: .combine)
  }

  /// Why the answer ended before its end.
  @ViewBuilder private var end: some View {
    switch answer.state {
    case .working: EmptyView()
    case .stopped: InfoCaption(BacktestText.aiStopped)
    case .failed:
      ReadFailureNote(BacktestText.aiFailed, detail: ApiText.prose(answer.causeCodes, text: answer.cause),
        defersToConnection: false)
    case .done:
      if let cause = answer.cause { InfoCaption(verbatim: ApiText.prose(answer.causeCodes, text: cause), tone: .warning) }
    }
  }

  static func name(_ step: BacktestAnswerStepV1) -> LocalizedStringResource {
    switch step.step {
    case .tryRules: step.count > 0 ? BacktestText.aiTried(step.count) : BacktestText.aiTrying
    case .seeTrades: step.done ? BacktestText.aiSawTrades : BacktestText.aiSeeingTrades
    case .seeStock: step.done ? BacktestText.aiSawStock : BacktestText.aiSeeingStock
    case .proposeRules: step.done ? BacktestText.aiProposed : BacktestText.aiProposing
    }
  }
}
