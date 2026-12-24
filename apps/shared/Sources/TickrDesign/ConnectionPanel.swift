import SwiftUI
import TickrKit

/// The Connection sheet's content (board ConnState): what happened in plain words, the chain from
/// this device to the broker with where it breaks, "Your trades are safe" when the last answer
/// showed it, one main button, the tries so far, and the raw failure only behind "Show technical
/// details".
struct ConnectionPanel: View {
  let message: ConnectionMessage
  let recovered: Bool
  let tryNow: @MainActor () async -> Bool
  let signIn: @MainActor () async -> Void
  let openSettings: (@MainActor () -> Void)?
  let close: @MainActor () -> Void
  @State private var technical = false
  @State private var signingIn = false

  var body: some View {
    TimelineView(.periodic(from: .now, by: ConnectionLook.tickSeconds)) { context in
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        hero(now: context.date)
        ConnectionChain(nodes: message.chain(now: context.date))
        if let safe = message.safeLine { safeCard(safe) }
        actions(now: context.date)
        if let footer = message.footer(now: context.date), !recovered {
          Text(footer)
            .font(Tokens.Typography.captionMono)
            .monospacedDigit()
            .foregroundStyle(Palette.textTertiary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
        }
        if let reason = message.reason { technicalDetails(reason) }
      }
    }
  }

  private func hero(now: Date) -> some View {
    let tint = message.health.tint
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
    return HStack(spacing: Tokens.Space.m) {
      Image(systemName: message.heroSymbol)
        .font(Tokens.Typography.headerSymbol)
        .foregroundStyle(Palette.onAccent)
        .frame(width: ConnectionLook.heroSide, height: ConnectionLook.heroSide)
        .background(tint, in: RoundedRectangle(cornerRadius: ConnectionLook.heroRadius, style: .continuous))
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        Text(message.title)
          .font(ConnectionLook.heroTitle)
          .foregroundStyle(Palette.textPrimary)
        Text(message.line(now: now))
          .font(ConnectionLook.heroLine)
          .monospacedDigit()
          .foregroundStyle(Palette.textSecondary)
      }
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityElement(children: .combine)
    }
    .padding(Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(tint.opacity(Tokens.Opacity.wash), in: shape)
    .overlay(shape.strokeBorder(tint.opacity(Tokens.Opacity.border), lineWidth: Tokens.Stroke.thin))
  }

  private func safeCard(_ line: LocalizedStringResource) -> some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
    return HStack(alignment: .top, spacing: Tokens.Space.s) {
      Image(systemName: ConnectionLook.safeSymbol)
        .font(Tokens.Typography.headerSymbol)
        .foregroundStyle(Palette.profitText)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        Text(ConnectionMessage.safeTitle)
          .font(Tokens.Typography.button)
          .foregroundStyle(Palette.profitText)
        Text(line)
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textSecondary)
      }
      .fixedSize(horizontal: false, vertical: true)
    }
    .padding(Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Palette.profit.opacity(Tokens.Opacity.wash), in: shape)
    .overlay(shape.strokeBorder(Palette.profit.opacity(Tokens.Opacity.border), lineWidth: Tokens.Stroke.thin))
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder private func actions(now: Date) -> some View {
    if recovered {
      TryNowButton(words: words(now: now), now: now, recovered: true, tryNow: tryNow, connected: close)
    } else {
      switch message.action {
      case .tryNow:
        TryNowButton(words: words(now: now), now: now, recovered: false, tryNow: tryNow, connected: close)
      case .signIn:
        Button {
          signingIn = true
          Task {
            await signIn()
            signingIn = false
          }
        } label: {
          Text(ConnectionMessage.signIn).frame(maxWidth: .infinity)
        }
        .buttonStyle(.action(.primary, size: .large))
        .inFlight(signingIn ? Text(ConnectionMessage.signIn) : nil)
      case nil:
        EmptyView()
      }
      if message.kind == .offline, let openSettings {
        Button { openSettings() } label: {
          Label { Text(ConnectionMessage.openSettings) } icon: { Image(systemName: ConnectionLook.settingsSymbol) }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.action(.secondary, size: .large))
      }
    }
  }

  private func words(now: Date) -> TryNowButton.Words {
    TryNowButton.Words(label: ConnectionMessage.tryNow, trying: ConnectionMessage.trying,
      done: ConnectionMessage.connected, doneLine: ConnectionMessage.backOnline, failed: message.stillNoAnswer(now: now))
  }

  private func technicalDetails(_ reason: String) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      Button {
        withAnimation(Tokens.Motion.quick) { technical.toggle() }
      } label: {
        Text(ConnectionMessage.technicalDetails)
      }
      .buttonStyle(.action(.ghost, size: .compact))
      .frame(maxWidth: .infinity)
      if technical {
        Text(verbatim: reason)
          .font(Tokens.Typography.captionMono)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled)
      }
    }
  }
}

/// Try now's whole cycle (board ConnState): a press shrinks it a little, then the same-width
/// button turns its spinner and "Trying…" (no second tap) for at most
/// `ReadFailures.tryLimitSeconds`. An answer turns it green "Connected" over "Back online · data
/// is live again", and the sheet closes a moment later; no answer shows a pink line with the next
/// automatic try, shakes it once, and the button is ready again at once. Never a bare disabled
/// look.
struct TryNowButton: View {
  enum Phase {
    case ready, trying, connected, failed
  }

  /// What the button and its lines say: Try now's words, or a card's Try again (`CardStalePanel`).
  struct Words {
    let label: LocalizedStringResource
    let trying: LocalizedStringResource
    let done: LocalizedStringResource
    let doneLine: LocalizedStringResource
    /// The pink line of a try that got no answer.
    let failed: LocalizedStringResource
  }

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let words: Words
  let now: Date
  /// The link came back by itself while the sheet was open.
  let recovered: Bool
  let tryNow: @MainActor () async -> Bool
  let connected: @MainActor () -> Void
  @State private var phase = Phase.ready
  @State private var failures = 0
  @State private var answers = 0

  var body: some View {
    let done = recovered || phase == .connected
    VStack(spacing: Tokens.Space.s) {
      if done {
        outcome(Text(words.doneLine), tone: Palette.profit, text: Palette.profitText)
      } else if phase == .failed {
        failedLine
      }
      Button(action: press) {
        Group {
          if done {
            Label { Text(words.done) } icon: { Image(systemName: ConnectionLook.connectedSymbol) }
          } else {
            Label { Text(words.label) } icon: { Image(systemName: ConnectionLook.tryNowSymbol) }
          }
        }
        .frame(maxWidth: .infinity)
      }
      .buttonStyle(.action(done ? .success : .primary, size: .large))
      .inFlight(phase == .trying && !done ? Text(words.trying) : nil)
      .allowsHitTesting(!done)
    }
    .sensoryFeedback(.success, trigger: answers)
    .sensoryFeedback(.error, trigger: failures)
  }

  /// The pink line of a try that got no answer, shaken once as it comes (none with Reduce Motion).
  private var failedLine: some View {
    let still = reduceMotion
    return outcome(Text(words.failed), tone: Palette.loss, text: Palette.lossText)
      .keyframeAnimator(initialValue: CGFloat.zero, trigger: failures) { view, x in
        view.offset(x: still ? 0 : x)
      } keyframes: { _ in
        let step = Tokens.Hold.refuseSeconds / Double(Tokens.Hold.refuseShake.count)
        let shake = Tokens.Hold.refuseShake
        KeyframeTrack {
          LinearKeyframe(shake[0], duration: step)
          LinearKeyframe(shake[1], duration: step)
          LinearKeyframe(shake[2], duration: step)
          LinearKeyframe(shake[3], duration: step)
          LinearKeyframe(shake[4], duration: step)
        }
      }
  }

  private func outcome(_ words: Text, tone: Color, text: Color) -> some View {
    words
      .font(Tokens.Typography.buttonCompact)
      .monospacedDigit()
      .foregroundStyle(text)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.vertical, Tokens.Space.s)
      .padding(.horizontal, Tokens.Space.m)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(tone.opacity(Tokens.Opacity.wash), in: RoundedRectangle(cornerRadius: Tokens.Radius.medium))
      .transition(.opacity)
  }

  private func press() {
    guard phase != .trying, phase != .connected else { return }
    phase = .trying
    Task {
      let answered = await tryNow()
      withAnimation(Tokens.Motion.quick) { phase = answered ? .connected : .failed }
      guard answered else {
        failures += 1
        return
      }
      answers += 1
      try? await Task.sleep(for: .seconds(ConnectionLook.connectedSeconds))
      connected()
    }
  }
}

/// The chain This iPhone → api.tickr.bot → Bot → Broker (board ConnState): each node a tile with its
/// symbol and a badge for how it stands, its name and its state under it; the link after a node
/// solid while it holds, dashed where it breaks or cannot be told.
struct ConnectionChain: View {
  let nodes: [ConnectionMessage.Node]

  var body: some View {
    HStack(alignment: .top, spacing: 0) {
      ForEach(nodes.indices, id: \.self) { index in
        if index > 0 { link(after: nodes[index - 1].health) }
        node(nodes[index])
      }
    }
    .frame(maxWidth: .infinity)
  }

  private func node(_ node: ConnectionMessage.Node) -> some View {
    let failing = node.health == .failing
    return VStack(spacing: Tokens.Space.xs) {
      Image(systemName: node.symbol)
        .font(Tokens.Typography.symbol)
        .foregroundStyle(failing ? Palette.lossText : Palette.textSecondary)
        .frame(width: ConnectionLook.nodeSide, height: ConnectionLook.nodeSide)
        .background(failing ? Palette.loss.opacity(Tokens.Opacity.wash) : Palette.surfaceSunken,
          in: RoundedRectangle(cornerRadius: ConnectionLook.nodeRadius, style: .continuous))
        .overlay(alignment: .bottomTrailing) { badge(node.health) }
      Text(verbatim: node.name)
        .font(ConnectionLook.nodeName)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize()
      Text(verbatim: node.value)
        .font(ConnectionLook.nodeValue)
        .foregroundStyle(Palette.textTertiary)
        .multilineTextAlignment(.center)
        .frame(width: ConnectionLook.nodeWidth)
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }

  private func badge(_ health: ConnectionMessage.Health) -> some View {
    Image(systemName: health.badge)
      .font(Tokens.Typography.badgeSymbol)
      .foregroundStyle(Palette.onAccent)
      .frame(width: ConnectionLook.badgeSide, height: ConnectionLook.badgeSide)
      .background(health.tint, in: Circle())
      .overlay(Circle().strokeBorder(Palette.surface, lineWidth: Tokens.Stroke.bold))
      .offset(x: ConnectionLook.badgeOutset, y: ConnectionLook.badgeOutset)
      .accessibilityHidden(true)
  }

  private func link(after health: ConnectionMessage.Health) -> some View {
    let solid = health == .ok || health == .warning
    return LinkLine()
      .stroke(health == .unknown ? Palette.separatorStrong : health.tint,
        style: StrokeStyle(lineWidth: Tokens.Stroke.bold, lineCap: .round, dash: solid ? [] : Tokens.Stroke.dashFine))
      .frame(minWidth: Tokens.Space.s, maxWidth: .infinity)
      .frame(height: ConnectionLook.nodeSide)
      .accessibilityHidden(true)
  }
}

/// A horizontal line across the middle of its frame.
private struct LinkLine: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: rect.minX, y: rect.midY))
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
    return path
  }
}
