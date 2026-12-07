import SwiftUI
import TickrDesign
import TickrKit

/// Home's funnel as on the IOS2Home board (mockup v155): the card's label, then one row that is a
/// single button: the nine stages as rings on one line (`FunnelRings`, the Mac's colours and
/// glyphs), and under them one sentence on the day's buys and their stops (PFunnelSum 3). A tap
/// opens "Today's funnel" (IOS2Funnel): the same summary, each stage as a bar with its count and
/// what it dropped (a tap on a stage opens its symbols, the Risk screen for Risk, or the broker
/// check's detail), and "Symbols at each stage ›". While Home's ornaments move, ticker dots fall
/// through the bars (`FunnelDrops`, IOSFunnel board, mockup v159). A status that is stale, failed or from an
/// earlier session shows faint rings and says so; a recorded day shows that day's flow.
struct FunnelCard: View {
  let status: StatusV1
  /// The shown day's flow: stage counts and the day's stops; nil until read.
  let flow: FlowV1?
  /// The first /flow read has not answered yet: the figures stand as skeleton.
  let flowPending: Bool
  /// The strip of a failed /flow read (board CardStale); nil while the reads answer.
  let stale: CardStale?
  /// The status is fresh and describes today's session.
  let current: Bool
  /// A recorded past day: every value comes from that day's flow and symbols, nothing is live.
  let recorded: Bool
  /// What the broker check's detail is built from (`StageDetail`).
  let sources: StageSources
  /// The shown day's symbols by the stage they got to: the Priced and Liquid counts; nil until read.
  let symbols: SymbolsV1?
  /// Home's ornaments move (`OrnamentGate`): a status update cascades along the rings.
  let moving: Bool
  /// Pushes the Risk screen, once the sheet has closed.
  let openRisk: () -> Void
  /// Pushes the Symbols screen on a tab, once the sheet has closed.
  let openSymbols: (SymbolsTab) -> Void

  /// Where a pick in the sheet goes once the sheet is gone.
  enum Pick: Hashable {
    case symbols(SymbolsTab)
    case risk
  }

  @Environment(AppModel.self) private var model
  @State private var sheetOpen = false
  /// What a pick in the sheet opens once the sheet is gone.
  @State private var picked: Pick?
  /// The broker check's detail, open in a popover over its bar.
  @State private var checkOpen = false

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      // The title alone (board IOSHome): a stale status is said once, by the headline and the age
      // line, never again on each card. Risk opens from its row in the sheet.
      CardLabel(L10n.Flow.funnel)
      Button { sheetOpen = true } label: {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          FunnelRings(stages, moving: moving && current)
          HStack(spacing: Tokens.Space.s) {
            summary.frame(maxWidth: .infinity, alignment: .leading)
            FooterChevronChip()
          }
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.washPress(Palette.info))
      .accessibilityElement(children: .combine)
      .accessibilityHint(Text(L10n.Flow.funnelHint))
      .accessibilityIdentifier(AccessibilityID.funnel)
      .staleDimmed(stale)
      CardStaleStrip(stale) { [model] in await model.retry(.funnel) }
    }
    .padding(.horizontal, Tokens.Space.l)
    .padding(.vertical, Tokens.Space.m)
    .tickrCard()
    .sheet(isPresented: $sheetOpen, onDismiss: openPicked) {
      let shown = $sheetOpen
      CardSheet(title: recorded ? L10n.Flow.titleRecorded : L10n.Flow.title, subtitle: nil,
        close: { shown.wrappedValue = false }, rows: { sheet })
    }
  }

  /// One sentence on the day's buys and their stops (PFunnelSum 3), and a small grey line under
  /// it: "9 bought, every stop at the broker" over "from 1,695 found today"; a stop not at the
  /// broker turns the sentence into its warning ("1 of 9 positions has no stop") over "9 bought
  /// today from 1,695 found"; before any buy, that line alone.
  private var summary: some View {
    let found = figure(count(.screeners))
    let boughtFigure = figure(bought)
    let line = recorded ? L10n.Flow.boughtFrom(boughtFigure, found) : L10n.Flow.boughtToday(boughtFigure, found)
    return VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      if let protection {
        Label {
          Text(protection.warning ?? Self.everyStop(protection.states, bought: boughtFigure))
        } icon: {
          Image(systemName: protection.symbol)
        }
        .font(Tokens.Typography.subheadline.weight(.semibold))
        .foregroundStyle(protection.warning == nil ? Palette.textPrimary : protection.tone.text)
        .fixedSize(horizontal: false, vertical: true)
        Text(protection.warning == nil ? (recorded ? L10n.Flow.fromFound(found) : L10n.Flow.fromFoundToday(found)) : line)
          .font(Tokens.Typography.footnote)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
          .skeleton((current || recorded) && flowPending)
      } else {
        Text(line)
          .font(Tokens.Typography.subheadline)
          .foregroundStyle(Palette.textPrimary)
          .fixedSize(horizontal: false, vertical: true)
          .skeleton((current || recorded) && flowPending)
      }
    }
  }

  /// The sheet: the summary, a bar per stage, and the way to every symbol by stage.
  private var sheet: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      summary
      let all = stages
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        ForEach(all) { stage in
          bar(stage, in: all)
        }
      }
      // decorative: funnel sheet dots (mockup v159)
      .overlay { FunnelDrops(moving: moving && current) }
      CardFooterLink(L10n.Flow.symbolsAtEachStage) { pick(.symbols(.stage(.screeners))) }
    }
  }

  /// A stage's bar as a button: its symbols on the Symbols screen, or the broker check's detail.
  @ViewBuilder
  private func bar(_ stage: FunnelStage, in stages: [FunnelStage]) -> some View {
    let row = FunnelBarRow(stage, in: stages).contentShape(Rectangle())
    if stage.stage == .risk {
      // The Risk screen's way in on iPhone.
      Button { pick(.risk) } label: { row }
        .buttonStyle(.washPress(stage.color))
        .accessibilityHint(Text(L10n.Flow.riskHint))
        .accessibilityIdentifier(AccessibilityID.risk)
    } else if let tab = SymbolsTab(stage.stage) {
      Button { pick(.symbols(tab)) } label: { row }
        .buttonStyle(.washPress(stage.color))
        .accessibilityHint(Text(L10n.FlowStages.symbolsHint))
        .accessibilityIdentifier(AccessibilityID.funnelStage)
    } else {
      Button { checkOpen = true } label: { row }
        .buttonStyle(.washPress(stage.color))
        .accessibilityHint(Text(L10n.Flow.stageDetailsHint))
        .accessibilityIdentifier(AccessibilityID.funnelStage)
        .popover(isPresented: $checkOpen, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
          StageDetailView(name: stage.stage.title, color: stage.color, stage: stage.stage, sources: sources)
            .presentationCompactAdaptation(.popover)
            .presentationBackground(Palette.surface)
        }
    }
  }

  /// Once the sheet has closed, pushes what was picked in it.
  private func openPicked() {
    guard let pick = picked else { return }
    picked = nil
    switch pick {
    case .symbols(let tab): openSymbols(tab)
    case .risk: openRisk()
    }
  }

  private func pick(_ pick: Pick) {
    picked = pick
    sheetOpen = false
  }
}

extension FunnelCard {
  /// The nine stages as the rings and bars draw them. Nothing live while the status is not
  /// current: no counts, no colours.
  fileprivate var stages: [FunnelStage] {
    guard current || recorded else {
      return PipelineStage.allCases.map {
        FunnelStage(stage: $0, color: Palette.textQuaternary, text: Palette.textQuaternary, count: nil, value: nil)
      }
    }
    let positions = recorded ? [] : status.positions
    let verified = positions.filter { $0.stop.state.isProtected }.count
    let dayStops = flow?.stops ?? []
    let dayVerified = dayStops.filter { StopState($0.state).isProtected }.count
    // An open position waiting for its stop shows first; then the day's stops from the flow.
    let openFirst = verified < positions.count || dayStops.isEmpty
    let stops: String? = openFirst
      ? (positions.isEmpty ? nil : Self.stops(verified, of: positions.count))
      : Self.stops(dayVerified, of: dayStops.count)
    let stopTone = StopState.stageTone(open: positions.map(\.stop.state), day: dayStops.map(\.state))
    // With a flow every count comes from it; the status's stand in only when /flow failed, and
    // never for a recorded day.
    let fromStatus = flow == nil && !recorded
    let allowed = recorded || status.entriesAllowed
    let blocked = !recorded && !status.entriesAllowed && !status.entriesCalm
    let riskTone: Tone? = allowed ? nil : blocked ? .loss : .neutral
    return [
      plain(.screeners, count(.screeners)),
      plain(.universe, count(.universe)),
      plain(.quote, reached(.quote)),
      plain(.bars, reached(.bars)),
      plain(.strategy, count(.strategy), value: fromStatus ? status.strategy.version : nil),
      plain(.risk, count(.risk), tone: riskTone,
        value: fromStatus && status.entriesAllowed ? RiskFormat.amount(status.dailyRoomUsd?.value) : nil),
      plain(.order, bought),
      FunnelStage(stage: .stop, color: stopTone.fill, text: stopTone.text,
        count: openFirst ? (positions.isEmpty ? nil : verified) : dayVerified, value: stops ?? Format.missing),
      checkStage,
    ]
  }

  /// A stage in its own colour (or `tone`'s), drawn to `count`; `value` stands in for a missing count.
  private func plain(_ stage: PipelineStage, _ count: Int?, tone: Tone? = nil, value: String? = nil) -> FunnelStage {
    FunnelStage(stage: stage, color: tone?.fill ?? stage.fill, text: tone?.text ?? stage.text, count: count,
      value: count.map { $0.formatted() } ?? value, dropped: dropped(stage))
  }

  /// Live fences first (the status is newer than any reconciliation), then the latest
  /// reconciliation's match or mismatch; without one, no value (never read as fine). No bar: the
  /// check has no count of its own.
  private var checkStage: FunnelStage {
    let fences = liveFences
    let agreement = flow?.reconcile.agreement
    let value: LocalizedStringResource? = if !fences.isEmpty {
      L10n.FlowStages.fences(fences.count)
    } else {
      switch agreement {
      case .match: L10n.FlowStages.match
      case .mismatch: L10n.FlowStages.mismatch
      case nil: nil
      }
    }
    let agrees = fences.isEmpty && agreement == .match
    let tone: Tone? = value == nil ? .neutral : agrees ? nil : .loss
    return FunnelStage(stage: .reconcile, color: tone?.fill ?? PipelineStage.reconcile.fill,
      text: tone?.text ?? PipelineStage.reconcile.text, count: nil, value: value.map { String(localized: $0) })
  }

  /// The day's stops for the summary: their glyph and tone, the warning when a stop does not
  /// protect its position (nil when every one does), and the states the calm sentence counts;
  /// nothing before a buy.
  fileprivate var protection: FunnelProtection? {
    guard current || recorded else { return nil }
    let open = recorded ? [] : status.positions.map(\.stop.state)
    let day = (flow?.stops ?? []).map(\.state)
    let states = day.isEmpty ? open : day.map(StopState.init)
    guard !states.isEmpty else { return nil }
    let tone = StopState.stageTone(open: open, day: day)
    let symbol = StopState.combinedSymbol(open + day.map(StopState.init))
    return FunnelProtection(warning: Self.stopWarning(open: open, all: states), symbol: symbol, tone: tone, states: states)
  }

  /// The summary while every stop protects its position: all at the broker ("9 bought, every stop
  /// at the broker"), all watched by the bot, or both, counted ("3 bought, every one under a stop:
  /// 2 at the broker, 1 by the bot").
  static func everyStop(_ states: [StopState], bought: String) -> LocalizedStringResource {
    let watched = states.filter { $0 == .watched }.count
    let broker = states.count - watched
    if watched == 0 { return L10n.Flow.everyStop(bought) }
    if broker == 0 { return L10n.Flow.everyStopBot(bought) }
    return L10n.Flow.everyStopSplit(bought, broker, watched)
  }

  /// The warning for stops not at the broker, the worst state winning, counted against `all` the
  /// day's stops: an open position's stop missing or unknown ("1 of 9 positions has no stop")
  /// before one still pending ("1 of 9 stops pending"), then any of the day's stops never
  /// confirmed; nil when every stop protects its position (verified, or watched by the bot).
  static func stopWarning(open: [StopState], all: [StopState]) -> LocalizedStringResource? {
    let missing = open.filter { $0 == .missing || $0 == .unknown }.count
    let pending = open.filter { $0 == .pending }.count
    let unconfirmed = all.filter { !$0.isProtected }.count
    let total = max(all.count, open.count)
    if missing > 0 { return missing == 1 ? L10n.Flow.noStopOne(total) : L10n.Flow.noStopMany(missing, total) }
    if pending > 0 { return pending == 1 ? L10n.Flow.pendingOne(total) : L10n.Flow.pendingMany(pending, total) }
    if unconfirmed > 0 { return unconfirmed == 1 ? L10n.Flow.noStopOne(total) : L10n.Flow.noStopMany(unconfirmed, total) }
    return nil
  }

  /// The order stage's count: the flow's, else (only when /flow failed) the status's trades today.
  fileprivate var bought: Int? {
    count(.order) ?? (flow == nil && !recorded ? status.tradesToday.count : nil)
  }

  /// Today's fences from the status; none on a recorded day.
  fileprivate var liveFences: [Fence] { recorded ? [] : status.fences }

  /// "2/2 ✓" only when every stop is verified; otherwise the bare count, never a check mark.
  private static func stops(_ verified: Int, of total: Int) -> String {
    String(localized: verified == total ? L10n.Flow.stopsVerified(verified, total) : L10n.Flow.stopsCount(verified, total))
  }

  /// A count as the summary shows it; a dash until known.
  fileprivate func figure(_ count: Int?) -> String {
    count.map { $0.formatted() } ?? Format.missing
  }

  /// How many symbols reached `stage` (GET /flow); nil until the flow is read.
  fileprivate func count(_ stage: FlowStage) -> Int? {
    flow?.stages.first { $0.stage == stage }?.count
  }

  /// How many symbols got to `stage` (GET /symbols); nil until the symbols are read.
  private func reached(_ stage: SymbolStage) -> Int? {
    symbols?.stages.first { $0.stage == stage }?.count
  }

  /// How many symbols `stage` dropped (the Symbols screen's "dropped here" rows); nil when none.
  private func dropped(_ stage: PipelineStage) -> Int? {
    guard let symbols, let here = SymbolStage(rawValue: stage.rawValue) else { return nil }
    let count = symbols.rows.filter { $0.stage == here && $0.state == .dropped }.count
    return count > 0 ? count : nil
  }
}

/// The funnel summary's stops: the warning when a stop does not protect its position (nil when
/// every one does), their glyph and tone, and the states the calm sentence counts.
private struct FunnelProtection {
  let warning: LocalizedStringResource?
  let symbol: String
  let tone: Tone
  let states: [StopState]
}
