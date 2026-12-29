import SwiftUI
import TickrKit

/// The status headline, the first line a person reads (Mac Overview, the Mac menu-bar panel, iOS
/// Home), as mockup v108 draws it: a pill that hugs its text (a dot in the tone's fill that
/// pulses once per new headline, the title in bold and the detail muted, on the tone's 12 % tint
/// inside a 45 % border) and beside it one unsplittable group of facts, the session countdown and
/// the gate badge. The tone comes from `Headline.tone` (or `.highlight` for a recorded day), never
/// from the screen.
///
/// What fits decides the layout, never a count of characters (`ViewThatFits`): the pill and its
/// facts on one row; else the facts under the pill; else the pill takes the whole row and wraps,
/// its corners down to `Tokens.Headline.wrappedRadius`. Every tone hugs its text the same way; an
/// alarm only draws the full tone's border and its title in the tone, and hides the gate badge.
public struct HeadlineBanner: View {
  /// How the title and the detail share the pill.
  public enum Arrangement: Sendable {
    /// On one line, the detail after the title (Main and MacMenuBar).
    case inline
    /// The title over the detail (IOSHome), corners `Tokens.Headline.stackedRadius`.
    case stacked
  }

  /// The facts beside the pill, on the live day only.
  public struct Facts {
    /// The gate badge; nil hides it (no status).
    let gate: EntryGate?
    /// The countdown at a moment of this device's clock (the app turns it into the bot's), redrawn
    /// every minute; nil hides it.
    let countdown: @Sendable (Date) -> SessionCountdown?

    public init(gate: EntryGate?, countdown: @escaping @Sendable (Date) -> SessionCountdown?) {
      self.gate = gate
      self.countdown = countdown
    }
  }

  /// SF Symbol in front of the countdown (the boards' clock).
  static let clockSymbol = "clock"
  /// The full stop a title's sentence may end with, dropped when a detail follows it.
  static let fullStop: Character = "."
  /// Between the title and the detail of the inline pill (`joint`).
  static let separator = " · "
  static let space = " "

  let title: String
  let detail: String?
  let tone: Tone
  let alarm: Bool
  let pulse: AnyHashable?
  let arrangement: Arrangement
  let facts: Facts?
  /// The detail's tone when it is news of its own (a recorded day's "1 position open now"); nil: quiet.
  let detailTone: Tone?
  /// What the tour's tips point at here (`tourMarked()`): the pill and its facts as drawn, not
  /// the whole row the banner takes.
  private var tourTarget: TourTarget?
  /// What ends the pill's row at the trailing edge (iOS Home's environment badge, board
  /// PHomeHeader); with it the facts always take the row below.
  private var badge: AnyView?
  /// The pill ends in the disclosure chevron: a press on it leads somewhere (`leading()`).
  private var leads = false
  /// The name of where a press leads, on the pill's own end (`leading(to:)`).
  private var destination: LocalizedStringResource?
  @Environment(\.dynamicTypeSize) private var typeSize
  /// The narrowest a wrapped pill gets beside the badge before the badge moves under it.
  @ScaledMetric(relativeTo: .subheadline) private var besideBadge = Tokens.Headline.besideBadge

  /// `pulse`: what a new pulse marks (`Headline.pulse`); nil for a headline that never pulses (a
  /// recorded day, a past view). `alarm`: the headline's severity is `.alarm`.
  public init(
    _ title: String, detail: String? = nil, tone: Tone, alarm: Bool = false, pulse: AnyHashable? = nil,
    arrangement: Arrangement = .inline, facts: Facts? = nil, detailTone: Tone? = nil
  ) {
    self.title = title
    self.detail = detail
    self.tone = tone
    self.alarm = alarm
    self.pulse = pulse
    self.arrangement = arrangement
    self.facts = facts
    self.detailTone = detailTone
  }

  public var body: some View {
    Group {
      if let facts {
        // The countdown counts down while the screen is open.
        TimelineView(.everyMinute) { context in
          rows(countdown: facts.countdown(context.date), gate: Self.shownGate(facts.gate, alarm: alarm))
        }
      } else {
        rows(countdown: nil, gate: nil)
      }
    }
    // The colour follows the tone, so a change of severity animates even under the same words.
    .animation(Tokens.Motion.standard, value: tone)
    .accessibilityElement(children: .combine)
  }

  /// The gate badge as shown: never under an alarm, which takes the whole row.
  public static func shownGate(_ gate: EntryGate?, alarm: Bool) -> EntryGate? {
    alarm ? nil : gate
  }

  /// The title as the pill writes it: with a detail after it (the inline "·", or the stacked line
  /// under it) a sentence's full stop is dropped ("Outside the regular session · No open
  /// position"), as the boards write it; an alarm keeps its sentences whole.
  public static func shownTitle(_ title: String, alarm: Bool, hasDetail: Bool) -> String {
    guard !alarm, hasDetail, title.last == fullStop else { return title }
    return String(title.dropLast())
  }

  /// Between the title as shown and the detail on its line: a space after a whole sentence, else "·".
  public static func joint(after title: String) -> String {
    title.last == fullStop ? space : separator
  }

  @ViewBuilder
  private func rows(countdown: SessionCountdown?, gate: EntryGate?) -> some View {
    if let badge {
      badgeRows(badge, countdown: countdown, gate: gate)
    } else {
      plainRows(countdown: countdown, gate: gate)
    }
  }

  /// The pill with the badge at the row's end, the facts on their own row under them. A long
  /// status wraps inside its pill with the badge still beside it; when even a narrow pill leaves
  /// no room (the largest text sizes) the badge moves under the pill. Nothing is cut.
  private func badgeRows(_ badge: AnyView, countdown: SessionCountdown?, gate: EntryGate?) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Headline.lineGap) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Tokens.Headline.rowGap) {
          pill(wrapped: false).modifier(TourPartIf(target: tourTarget))
          Spacer(minLength: 0)
          badge.fixedSize()
        }
        HStack(alignment: .top, spacing: Tokens.Headline.rowGap) {
          pill(wrapped: true)
            .frame(minWidth: besideBadge, idealWidth: besideBadge)
            .modifier(TourPartIf(target: tourTarget))
          badge.fixedSize()
        }
        VStack(alignment: .leading, spacing: Tokens.Headline.lineGap) {
          pill(wrapped: true).modifier(TourPartIf(target: tourTarget))
          badge
        }
      }
      if countdown != nil || gate != nil {
        ViewThatFits(in: .horizontal) {
          factsRow(countdown: countdown, gate: gate)
          factsRow(countdown: countdown, gate: gate, wraps: true)
        }
        .modifier(TourPartIf(target: tourTarget))
      }
    }
    // The tour's headline tip rings the pill and its facts, never the badge (which has its own tip):
    // they mark themselves as parts, and the row carries the scroll id.
    .modifier(TourScrollIf(target: tourTarget))
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func plainRows(countdown: SessionCountdown?, gate: EntryGate?) -> some View {
    let hasFacts = countdown != nil || gate != nil
    // Every tone hugs its text while it fits on one line, an alarm too (the
    // red "Can't reach the bot" stretched across the whole window while the green one hugged).
    return ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Headline.rowGap) {
        pill(wrapped: false)
        if hasFacts { factsRow(countdown: countdown, gate: gate) }
      }
      if hasFacts {
        VStack(alignment: .leading, spacing: Tokens.Headline.lineGap) {
          pill(wrapped: false)
          factsRow(countdown: countdown, gate: gate)
        }
      }
      VStack(alignment: .leading, spacing: Tokens.Headline.lineGap) {
        pill(wrapped: true)
        if hasFacts { factsRow(countdown: countdown, gate: gate, wraps: true) }
      }
    }
    .modifier(TourMarkIf(target: tourTarget))
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// This banner is the headline the tour points at (`TourTarget.headline`).
  public func tourMarked() -> HeadlineBanner {
    var banner = self
    banner.tourTarget = .headline
    return banner
  }

  /// This banner with `view` at the end of the pill's row (iOS Home's environment badge).
  public func badge(_ view: some View) -> HeadlineBanner {
    var banner = self
    banner.badge = AnyView(view)
    return banner
  }

  /// This banner as a link's face: the pill ends in the chevron.
  public func leading() -> HeadlineBanner {
    var banner = self
    banner.leads = true
    return banner
  }

  /// This banner as a link's face that names where it leads: the pill takes the whole row and ends
  /// in `place` ("Today ›"), under the words at the large text sizes.
  public func leading(to place: LocalizedStringResource) -> HeadlineBanner {
    var banner = self
    banner.destination = place
    return banner
  }

  // MARK: pill

  /// The pill: on one line it hugs its text in a capsule; `wrapped`, it takes the whole row and
  /// its text wraps under smaller corners.
  @ViewBuilder private func pill(wrapped: Bool) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius(wrapped: wrapped), style: .continuous)
    let ends = destination != nil && typeSize.stacksRows
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Headline.lineGap))
      : AnyLayout(HStackLayout(spacing: Tokens.Headline.dotGap))
    let face = ends {
      HStack(alignment: wrapped ? .top : .center, spacing: Tokens.Headline.dotGap) {
        PulseDot(tone.fill, pulsing: pulse != nil, event: pulse)
          .padding(.top, wrapped ? Tokens.Headline.wrappedDotTop : 0)
        words
          .fixedSize(horizontal: !wrapped, vertical: true)
      }
      if leads { Chevron().foregroundStyle(tone.text) }
      if let destination {
        if !typeSize.stacksRows { Spacer(minLength: 0) }
        PlaceButton(name: destination)
      }
    }
    .padding(.vertical, vertical(wrapped: wrapped))
    .padding(.leading, leading(wrapped: wrapped))
    .padding(.trailing, wrapped ? Tokens.Headline.wrappedTrailing : Tokens.Headline.pillTrailing)
    if wrapped || destination != nil {
      face
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint, in: shape)
        .overlay(shape.strokeBorder(border, lineWidth: borderWidth))
    } else {
      face
        .background(tint, in: shape)
        .overlay(shape.strokeBorder(border, lineWidth: borderWidth))
        .fixedSize()
    }
  }

  private var tint: Color { tone.fill.opacity(alarm ? Tokens.Headline.alarmTint : Tokens.Headline.tint) }
  private var border: Color { alarm ? tone.fill : tone.fill.opacity(Tokens.Headline.border) }
  private var borderWidth: CGFloat { alarm ? Tokens.Headline.alarmBorderWidth : Tokens.Headline.borderWidth }

  @ViewBuilder private var words: some View {
    let shown = Self.shownTitle(title, alarm: alarm, hasDetail: detail != nil)
    let titleText = Text(verbatim: shown).font(Tokens.Headline.title)
      .foregroundStyle(alarm ? tone.text : Palette.textPrimary)
    switch arrangement {
    case .inline:
      if let detail {
        let separator = Text(verbatim: Self.joint(after: shown)).foregroundStyle(Palette.textQuaternary)
        Text("\(titleText)\(separator)\(detailText(detail))").font(Tokens.Headline.detail)
      } else {
        titleText
      }
    case .stacked:
      VStack(alignment: .leading, spacing: Tokens.Headline.stackedLineGap) {
        titleText
        if let detail {
          PartsText(verbatim: detail)
            .foregroundStyle(detailColor)
            .font(Tokens.Headline.detail)
        }
      }
    }
  }

  private func detailText(_ detail: String) -> Text {
    Text(verbatim: detail).foregroundStyle(detailColor)
  }

  private var detailColor: Color {
    detailTone?.text ?? (alarm ? Palette.textSecondary : Palette.textTertiary)
  }

  private func radius(wrapped: Bool) -> CGFloat {
    if arrangement == .stacked { return Tokens.Headline.stackedRadius }
    return wrapped ? Tokens.Headline.wrappedRadius : Tokens.Headline.pillRadius
  }

  private func vertical(wrapped: Bool) -> CGFloat {
    switch (arrangement, wrapped) {
    case (.stacked, false): return Tokens.Headline.stackedVertical
    case (.stacked, true): return Tokens.Headline.stackedWrappedVertical
    case (.inline, false): return Tokens.Headline.pillVertical
    case (.inline, true): return Tokens.Headline.wrappedVertical
    }
  }

  private func leading(wrapped: Bool) -> CGFloat {
    if arrangement == .stacked && !wrapped { return Tokens.Headline.stackedLeading }
    return wrapped ? Tokens.Headline.wrappedLeading : Tokens.Headline.pillLeading
  }

  // MARK: facts

  /// The countdown and the gate badge. On one line they are one group that never splits; `wraps`
  /// (the last fallback, the largest text sizes) they flow onto as many lines as the width needs,
  /// breaking between the clock with its label, the time left and the badge; a label or a badge
  /// wider than the row wraps between its own words too. Only the time left stays on one line.
  @ViewBuilder
  private func factsRow(countdown: SessionCountdown?, gate: EntryGate?, wraps: Bool = false) -> some View {
    let parts = wraps ? AnyLayout(ChipFlow(spacing: Tokens.Headline.factsGap))
      : AnyLayout(HStackLayout(spacing: Tokens.Headline.factsGap))
    let clock = wraps ? AnyLayout(ChipFlow(spacing: Tokens.Headline.countdownGap))
      : AnyLayout(HStackLayout(spacing: Tokens.Headline.countdownGap))
    let row = parts {
      if let countdown {
        clock {
          HStack(spacing: Tokens.Headline.countdownGap) {
            Image(systemName: Self.clockSymbol)
              .foregroundStyle(Palette.textQuaternary)
              .accessibilityHidden(true)
            Text(verbatim: countdown.label).foregroundStyle(Palette.textTertiary)
          }
          .fixedSize(horizontal: !wraps, vertical: true)
          Text(verbatim: countdown.value())
            .font(Tokens.Headline.countdownValue)
            .foregroundStyle(Palette.textPrimary)
            .fixedSize()
        }
        .font(Tokens.Headline.countdown)
      }
      // A badge wider than the whole row wraps between its words (`Badge` at the accessibility sizes).
      if let gate { Badge(gate.title, symbol: gate.symbol, tone: gate.tone).fixedSize(horizontal: !wraps, vertical: true) }
    }
    if wraps { row } else { row.fixedSize() }
  }
}

/// Where a press on the banner leads, as a small link button at the pill's end.
private struct PlaceButton: View {
  let name: LocalizedStringResource

  var body: some View {
    HStack(spacing: Tokens.Space.xs) {
      Text(name).font(Tokens.Headline.title)
      Chevron()
    }
    .foregroundStyle(Palette.infoText)
    .padding(.vertical, Tokens.Headline.pillVertical)
    .padding(.horizontal, Tokens.Headline.pillTrailing)
    .background(Palette.info.opacity(Tokens.Headline.tint), in: Capsule())
    .overlay(Capsule().strokeBorder(Palette.info.opacity(Tokens.Headline.border), lineWidth: Tokens.Headline.borderWidth))
    .fixedSize()
  }
}

/// `target`'s part (`tourTarget(_:part:)`) where there is a target.
private struct TourPartIf: ViewModifier {
  let target: TourTarget?

  func body(content: Content) -> some View {
    if let target { content.tourTarget(target, part: true) } else { content }
  }
}

/// `target`'s scroll id (`tourScrollID`) where there is a target.
private struct TourScrollIf: ViewModifier {
  let target: TourTarget?

  func body(content: Content) -> some View {
    if let target { content.tourScrollID(target) } else { content }
  }
}
