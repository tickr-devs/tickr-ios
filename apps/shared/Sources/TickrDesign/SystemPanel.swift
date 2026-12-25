import SwiftUI
import TickrKit

// The System card's content on both apps (GET /system, mockup v134): the broker connection, the
// morning check and the next model version's training. A row says its value; a note under it
// appears only when the row needs a look (v134 "simple"), so an all-good card is a short list of
// values. Each app wraps it in its own card with `SystemText.title` and `SystemPill`; everything
// inside is this one view.

extension SystemCard.Health {
  /// The tone of a row in this health: red only for danger.
  public var tone: Tone {
    switch self {
    case .good: return .profit
    case .attention: return .warning
    case .danger: return .loss
    case .idle, .unknown: return .neutral
    }
  }
}

/// The card's summary: "All good", or how many rows need a look (red when one is dangerous).
public struct SystemPill: View {
  let system: SystemV1
  /// The bot is silent when it should answer (`StatusResponseV1.silentUnexpectedly`).
  let silent: Bool

  public init(_ system: SystemV1, silent: Bool) {
    self.system = system
    self.silent = silent
  }

  public var body: some View {
    let count = SystemCard.needingALook(system, silent: silent)
    let danger = SystemCard.all(system, silent: silent).contains(.danger)
    StatusPill(count == 0 ? SystemText.allGood : SystemText.needALook(count),
      tone: count == 0 ? .profit : danger ? .loss : .warning)
      .contentTransition(.opacity)
  }
}

public struct SystemPanel: View {
  /// Symbols of the rows' tiles.
  static let linkSymbol = "link"
  static let checkSymbol = "checkmark.seal.fill"
  static let trainingSymbol = "chart.bar.fill"

  @Environment(\.dynamicTypeSize) private var typeSize
  let system: SystemV1
  /// The bot is silent when it should answer (`StatusResponseV1.silentUnexpectedly`).
  let silent: Bool
  /// The bot's clock now, so ages tick between reads.
  let now: Date

  public init(_ system: SystemV1, silent: Bool, now: Date) {
    self.system = system
    self.silent = silent
    self.now = now
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      linkRow
      morningRow
      trainingRow
    }
  }

  // MARK: rows

  private var linkRow: some View {
    let link = system.brokerLink
    let health = SystemCard.link(system, silent: silent)
    let note = Self.linkNote(link, health, silent: silent)
    return SystemRow(SystemText.link, symbol: Self.linkSymbol, health: health, note: note) {
      VStack(alignment: typeSize.stacksRows ? .leading : .trailing, spacing: Tokens.Space.xxs) {
        if let read = link.lastReadAt {
          Text(SystemText.ago(SystemCard.Age(since: read.date, now: now)))
            .foregroundStyle(health.tone.text)
        } else {
          Text(SystemText.unknown).foregroundStyle(Palette.textQuaternary)
        }
        if let stream = link.stream, stream != .fresh {
          Text(Self.stream(stream)).font(Tokens.Typography.annotation).foregroundStyle(Palette.textQuaternary)
        }
      }
    }
  }

  /// Under the link only when it needs a look: why it is unknown, or the read age new entries need
  /// (blocked once the read is past it).
  static func linkNote(_ link: BrokerLinkV1, _ health: SystemCard.Health, silent: Bool) -> Text? {
    if let cause = link.causeText { return Text(verbatim: cause) }
    if silent { return Text(SystemText.linkSilent) }
    guard health == .attention else { return nil }
    let seconds = Money.plain(link.maxAgeSeconds.value, fractionDigits: 0)
    return Text(link.state == .stale ? SystemText.linkBlocked(seconds) : SystemText.linkNote(seconds))
  }

  static func stream(_ health: StreamHealth) -> LocalizedStringResource {
    switch health {
    case .fresh: return SystemText.streamFresh
    case .quiet: return SystemText.streamQuiet
    case .lost: return SystemText.streamLost
    case .off: return SystemText.streamOff
    }
  }

  private var morningRow: some View {
    let health = SystemCard.morningCheck(system)
    let check = system.morningCheck
    let notRunYet = SystemCard.notRunYet(system)
    let cause = notRunYet ? nil : system.morningCheckCauseText.map { Text(verbatim: $0) }
    return SystemRow(SystemText.morningCheck, symbol: Self.checkSymbol, health: health,
      note: Self.morningNote(check, health) ?? cause) {
      if let check {
        Text(Self.outcome(check)).foregroundStyle(health.tone.text)
      } else {
        Text(notRunYet ? SystemText.notRunYet : SystemText.unknown).foregroundStyle(Palette.textQuaternary)
      }
    }
  }

  /// Under the check: nothing on today's pass; today's failure names the check (and that the bot
  /// will not start on it); any other result says which job ran it and when.
  static func morningNote(_ check: MorningCheckV1?, _ health: SystemCard.Health) -> Text? {
    guard let check, health != .good else { return nil }
    // An earlier day's result is history (idle): its day matters more than its check.
    guard check.outcome == .failed, health != .idle else { return Text(ranBy(check)) }
    let name = String(localized: SystemText.check(check.failedCheck?.name ?? ""))
    return Text(check.blocksStart ? SystemText.willNotStart(name) : SystemText.checkFailed(name))
  }

  static func ranBy(_ check: MorningCheckV1) -> LocalizedStringResource {
    let day = DayText.day(check.day)
    let time = ClockText.minutes(check.startedAt.date)
    switch check.job {
    case .preflight: return SystemText.ranByMorningJob(day, time)
    case .botStart: return SystemText.ranByBotStart(day, time)
    case .other: return SystemText.ranByOtherJob(day, time)
    }
  }

  static func outcome(_ check: MorningCheckV1) -> LocalizedStringResource {
    switch check.outcome {
    case .ready: return SystemText.passed(ClockText.minutes(check.finishedAt.date))
    case .noSession: return SystemText.noSession
    case .configInvalid: return SystemText.configInvalid
    case .failed: return SystemText.failed(ClockText.minutes(check.finishedAt.date))
    }
  }

  private var trainingRow: some View {
    let health = SystemCard.training(system)
    let training = system.training
    let note = training == nil ? system.trainingCauseText.map { Text(verbatim: $0) } : nil
    return VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      SystemRow(SystemText.training, symbol: Self.trainingSymbol, health: health,
        tone: training?.state == .running ? .highlight : nil, note: note) {
        if let training {
          switch training.state {
          case .running:
            Text(SystemText.trainingPercent(Percent.plain(fraction: Decimal(training.fraction))))
              .foregroundStyle(Tone.highlight.text)
          case .done: Text(SystemText.trainingDone).foregroundStyle(Tone.profit.text)
          case .failed: Text(SystemText.trainingFailed).foregroundStyle(Tone.warning.text)
          }
        } else {
          Text(SystemText.notTraining).foregroundStyle(Palette.textQuaternary)
        }
      }
      if let training, training.state == .running {
        MeterBar(fraction: training.fraction, tone: .highlight)
      }
      if let cause = training?.causeText {
        InfoCaption(verbatim: cause, tone: .warning)
      }
    }
  }
}

/// The card before its first read: its rows' outline, never zeros or "unknown".
public struct SystemPanelLoading: View {
  /// Rows of the outline: as many as the card has.
  static let rows = 3

  public init() {}

  // The card's title names what loads, so the skeleton has no label of its own, but its bar runs.
  public var body: some View { Skeleton(nil, runs: true) { SkeletonRows(Self.rows) } }
}

/// A row of the card: a tile with the row's symbol in its tone, the title with a note under it,
/// and the value on the trailing edge; from `stacksRows` the value goes under the title, leading,
/// so the large title and value never squeeze each other into a few letters a line. Text wraps,
/// never cut. A row that opens something ends with a chevron at every size.
struct SystemRow<Value: View>: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  let title: LocalizedStringResource
  let symbol: String
  let tone: Tone
  let note: Text?
  let opens: Bool
  let value: Value

  /// `opens`: a press on the row opens something, so it ends with a chevron.
  init(
    _ title: LocalizedStringResource, symbol: String, health: SystemCard.Health, tone: Tone? = nil, note: Text?,
    opens: Bool = false, @ViewBuilder value: () -> Value
  ) {
    self.title = title
    self.symbol = symbol
    self.tone = tone ?? health.tone
    self.note = note
    self.opens = opens
    self.value = value()
  }

  var body: some View {
    // Beside the whole row where the value stands under the title, or the chevron would go there too.
    HStack(spacing: Tokens.Space.s) {
      row
      if opens, typeSize.stacksRows { chevron }
    }
    .accessibilityElement(children: .combine)
  }

  private var chevron: some View { Chevron().foregroundStyle(Palette.textQuaternary) }

  private var row: some View {
    // A row of one line stands on its tile's middle; one with more under its title starts at its top.
    HStack(alignment: note == nil && !typeSize.stacksRows ? .center : .top, spacing: Tokens.Space.m) {
      SymbolTile(symbol, ink: tone == .neutral ? Palette.textTertiary : tone.text,
        fill: tone.fill.opacity(Tokens.Opacity.wash))
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        Text(title).font(Tokens.Typography.body).foregroundStyle(Palette.textSecondary)
        if let note {
          note.font(Tokens.Typography.captionMono).foregroundStyle(Palette.textQuaternary)
            .fixedSize(horizontal: false, vertical: true)
        }
        if typeSize.stacksRows { styled(value, alignment: .leading) }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if !typeSize.stacksRows {
        if opens {
          HStack(spacing: Tokens.Space.s) {
            styled(value, alignment: .trailing)
            chevron
          }
        } else {
          styled(value, alignment: .trailing)
        }
      }
    }
  }

  private func styled(_ value: Value, alignment: TextAlignment) -> some View {
    value
      .font(Tokens.Typography.calloutMono)
      .multilineTextAlignment(alignment)
      .fixedSize(horizontal: false, vertical: true)
  }
}
