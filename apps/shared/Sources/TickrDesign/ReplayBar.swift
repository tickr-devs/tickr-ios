import SwiftUI
import TickrKit

/// The controls of a day's replay, in the place of the chart's period row: play and pause, the day
/// as a bar with the bot's purchases and sales marked on it, the minute shown, the next purchase or
/// sale, the speed and Done. On a wide screen also one minute back and on. It owns the clock: the
/// day moves on only while the bar is on screen.
public struct ReplayBar: View {
  @Binding var player: ReplayPlayer
  /// The screen has room for the minute steps.
  let wide: Bool
  let done: @MainActor () -> Void

  public init(player: Binding<ReplayPlayer>, wide: Bool, done: @escaping @MainActor () -> Void) {
    _player = player
    self.wide = wide
    self.done = done
  }

  /// The shortest time between two steps while it plays, in seconds: faster than one minute per
  /// this time, several minutes come at once.
  static let shortestStep = 0.1

  public var body: some View {
    // One line while everything fits whole; at large text the day's bar takes a line of its own.
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.xs) {
        playButton
        if wide { steps }
        rail
        minute
        endButtons
      }
      VStack(spacing: Tokens.Space.s) {
        HStack(spacing: Tokens.Space.xs) {
          rail
          minute
        }
        HStack(spacing: Tokens.Space.xs) {
          playButton
          if wide { steps }
          Spacer(minLength: .zero)
          endButtons
        }
      }
    }
    .task(id: player.playing ? player.speed : 0) { await run() }
    .sensoryFeedback(.selection, trigger: player.speed)
  }

  /// Wakes once for each minute of the day, so the chart is drawn again only when it changes.
  private func run() async {
    let step = Duration.seconds(max(1 / Double(player.speed), Self.shortestStep))
    let clock = ContinuousClock()
    var last = clock.now
    while player.playing, !Task.isCancelled {
      try? await Task.sleep(for: step)
      guard !Task.isCancelled else { return }
      let now = clock.now
      player.advance(last.duration(to: now) / .seconds(1))
      last = now
    }
  }

  private var playButton: some View {
    button(player.playing ? Symbols.pause : ReplaySymbols.play, player.playing ? ReplayWords.pause : ReplayWords.play) {
      player.toggle()
    }
  }

  private var steps: some View {
    HStack(spacing: .zero) {
      button(ReplaySymbols.back, ReplayWords.minuteBack) { player.step(-1) }
      button(ReplaySymbols.forward, ReplayWords.minuteForward) { player.step(1) }
    }
  }

  private var rail: some View {
    ReplayRail(player: $player)
      .frame(minWidth: Tokens.Replay.railLeast)
      .padding(.horizontal, Tokens.Space.xs)
  }

  private var minute: some View {
    Text(verbatim: ClockText.minutes(player.minute))
      .font(Tokens.Typography.captionMono.weight(.semibold))
      .foregroundStyle(Palette.textPrimary)
      .fixedSize()
      // The day's bar says it to VoiceOver.
      .accessibilityHidden(true)
  }

  private var endButtons: some View {
    HStack(spacing: Tokens.Space.xs) {
      button(ReplaySymbols.next, ReplayWords.nextTrade) { player.skipToNextFill() }
        .disabled(player.atEnd)
      Button { player.nextSpeed() } label: { Text(ReplayWords.speed(player.speed)) }
        .buttonStyle(.chip(selected: false))
        .accessibilityLabel(Text(ReplayWords.speedName))
        .accessibilityValue(Text(ReplayWords.speedValue(player.speed)))
      Button(action: done) { Text(ReplayWords.done) }
        .buttonStyle(.action(.primary, size: .compact))
        .accessibilityIdentifier(ReplayID.done)
    }
    .fixedSize()
  }

  private func button(
    _ symbol: String, _ name: LocalizedStringResource, action: @escaping @MainActor () -> Void
  ) -> some View {
    Button(action: action) { Image(systemName: symbol) }
      .buttonStyle(.icon(compact: true))
      .accessibilityLabel(Text(name))
      .help(Text(name))
  }
}

/// The day as a bar: the part shown filled, a tick where the bot bought or sold, a knob to drag.
struct ReplayRail: View {
  @Binding var player: ReplayPlayer

  var body: some View {
    GeometryReader { room in
      let width = room.size.width
      ZStack(alignment: .leading) {
        Capsule()
          .fill(Palette.separatorStrong)
          .frame(height: Tokens.Size.barThin)
        Capsule()
          .fill(Palette.info)
          .frame(width: width * player.share, height: Tokens.Size.barThin)
        ForEach(player.replay.fills, id: \.self) { fill in
          Capsule()
            .fill(fill.bought ? Palette.info : Palette.warning)
            .frame(width: Tokens.Replay.markWidth, height: Tokens.Replay.markHeight)
            .offset(x: width * player.share(of: fill.at) - Tokens.Replay.markWidth / 2, y: -Tokens.Replay.markRise)
        }
        Circle()
          .fill(Palette.surface)
          .overlay(Circle().strokeBorder(Palette.info, lineWidth: Tokens.Stroke.bold))
          .frame(width: Tokens.Replay.knob, height: Tokens.Replay.knob)
          .offset(x: width * player.share - Tokens.Replay.knob / 2)
      }
      .frame(maxHeight: .infinity)
      .contentShape(.rect)
      .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
        guard width > 0 else { return }
        player.seek(drag.location.x / width)
      })
    }
    .frame(height: Tokens.Replay.railHeight)
    .accessibilityElement()
    .accessibilityLabel(Text(ReplayWords.time))
    .accessibilityValue(Text(verbatim: ClockText.minutes(player.minute)))
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: player.step(Self.spokenStep)
      case .decrement: player.step(-Self.spokenStep)
      @unknown default: break
      }
    }
    .accessibilityIdentifier(ReplayID.time)
  }

  /// Minutes a VoiceOver swipe moves the day.
  static let spokenStep = 5
}

/// SF Symbols of the replay's controls.
public enum ReplaySymbols {
  /// The tool that opens it.
  public static let open = "gobackward"
  static let play = "play.fill"
  static let back = "backward.frame.fill"
  static let forward = "forward.frame.fill"
  static let next = "forward.end.fill"
}

/// Accessibility ids of the replay's controls, for the UI tests.
public enum ReplayID {
  /// The day's bar.
  static let time = "chart.replay.time"
  /// The button that ends the replay.
  static let done = "chart.replay.done"
}

public extension Tokens {
  /// Sizes of the replay's bar, in points.
  enum Replay {
    /// Least width of the day's bar.
    public static let railLeast: CGFloat = 60
    /// Height of its touch area: the chart's row keeps its height when the replay takes it over.
    public static let railHeight: CGFloat = 34
    /// The knob's diameter.
    public static let knob: CGFloat = 18
    /// A purchase's or sale's mark, and how far above the bar's middle it stands.
    public static let markWidth: CGFloat = 3
    public static let markHeight: CGFloat = 6
    public static let markRise: CGFloat = 7
  }
}
