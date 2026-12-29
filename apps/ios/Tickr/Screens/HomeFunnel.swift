import SwiftUI
import TickrDesign
import TickrKit

/// Home's funnel as on the IOS2Home board (mockup v155): the card's label, then one row that is a
/// single button: the nine stages as rings on one line (`FunnelRings`, the Mac's colours and
/// glyphs), and under them the day's buys and their stops (`FunnelStopLine`, PFunnelStops A). A tap
/// opens "Today's funnel" (IOS2Funnel): the same summary, each stage as a bar with its count and
/// what it dropped (a tap on a stage opens its symbols, the Risk screen for Risk, or the broker
/// check's detail), and "Symbols at each stage ›". While Home's ornaments move, ticker dots fall
/// through the bars (`FunnelDrops`, IOSFunnel board, mockup v159). A status that is stale, failed or from an
/// earlier session shows faint rings and says so, but for the Risk of a bot that said it stopped, which
/// stays red; a recorded day shows that day's flow.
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
    .padding(Tokens.Space.l)
    .tickrCard()
    .sheet(isPresented: $sheetOpen, onDismiss: openPicked) {
      let shown = $sheetOpen
      CardSheet(title: recorded ? L10n.Flow.titleRecorded : L10n.Flow.title, subtitle: nil,
        close: { shown.wrappedValue = false }, rows: { sheet })
    }
  }

  /// The day's buys and the open positions' stops: "11 bought · 1 open, protected" over a chip per
  /// kind of stop and "from 1,695 found today"; a stop that does not protect its position takes the
  /// headline's place in its colour, its chip first. Before any buy, one line:
  /// "0 bought today from 1,695 found".
  private var summary: some View {
    let found = figure(counts.count(.screeners))
    let pending = (current || recorded) && flowPending
    return VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      if let stops = stopLine {
        FunnelStopLine(stops, footnote: Text(recorded ? FunnelStopText.fromFound(found) : FunnelStopText.fromFoundToday(found)),
          pending: pending)
      } else {
        let boughtFigure = figure(bought)
        Text(recorded ? L10n.Flow.boughtFrom(boughtFigure, found) : L10n.Flow.boughtToday(boughtFigure, found))
          .font(Tokens.Typography.subheadline)
          .foregroundStyle(Palette.textPrimary)
          .fixedSize(horizontal: false, vertical: true)
          .skeleton(pending)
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
      .funnelDrops(moving: moving && current)
      CardFooterLink(L10n.Flow.symbolsAtEachStage) { pick(.symbols(.stage(.screeners))) }
    }
  }

  /// A stage's bar as a button: its symbols on the Symbols screen, or the broker check's detail.
  @ViewBuilder
  private func bar(_ stage: FunnelStage, in stages: [FunnelStage]) -> some View {
    let row = FunnelBarRow(stage, in: stages).contentShape(Rectangle())
    if stage.stage == .risk && !recorded {
      // The Risk screen's way in on iPhone; a recorded day's opens the symbols that got there, as
      // the room is today's.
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
        // Over its row: the last one stands at the sheet's end, with no room under it.
        .popover(isPresented: $checkOpen, attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) {
          StageDetailView(name: stage.stage.title, color: stage.color, stage: stage.stage, sources: sources)
            .presentationCompactAdaptation(.popover)
            .presentationSurface()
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
  /// current: no counts, no colours but a stopped bot's red Risk.
  fileprivate var stages: [FunnelStage] {
    guard current || recorded else {
      return Self.notCurrent(risk: Tone.risk(model.response, readFailed: model.fetchError != nil, run: model.botRun))
    }
    let positions = recorded ? [] : status.positions
    // A position the bot is selling counts as looked after: its stop is off on purpose.
    let verified = positions.filter { status.isCovered($0) }.count
    let dayStops = flow?.stops ?? []
    let dayVerified = dayStops.filter { StopState($0.state).isProtected }.count
    // An open position waiting for its stop shows first; then the day's stops from the flow.
    let openFirst = verified < positions.count || dayStops.isEmpty
    let stops: String? = openFirst
      ? (positions.isEmpty ? nil : Self.stops(verified, of: positions.count))
      : Self.stops(dayVerified, of: dayStops.count)
    let stopTone = recorded ? StopState.stageTone(open: [], day: dayStops.map(\.state))
      : status.stopStageTone(day: dayStops.map(\.state), current: current)
    // With a flow every count comes from it; the status's stand in only when /flow failed, and
    // never for a recorded day.
    let fromStatus = flow == nil && !recorded
    return [
      plain(.screeners, counts.count(.screeners)),
      plain(.universe, counts.count(.universe)),
      plain(.quote, counts.count(.quote)),
      plain(.bars, counts.count(.bars)),
      plain(.strategy, counts.count(.strategy), value: fromStatus ? status.strategy.version : nil),
      plain(.risk, counts.count(.risk), tone: recorded ? nil : status.riskTone,
        value: fromStatus && status.entriesAllowed ? RiskFormat.amount(status.dailyRoomUsd?.value) : nil),
      plain(.order, counts.count(.order) ?? bought),
      FunnelStage(stage: .stop, color: stopTone.fill, text: stopTone.text,
        count: openFirst ? (positions.isEmpty ? nil : verified) : dayVerified, value: stops ?? Format.missing),
      checkStage,
    ]
  }

  /// The stages of a status that is not current: faint, without a value. A bot that said it stopped
  /// stays stopped, however old its last status: its Risk (`risk`, see `Tone.risk`) is red, lit by
  /// the dash that stands for its missing count.
  static func notCurrent(risk: Tone?) -> [FunnelStage] {
    PipelineStage.allCases.map { stage in
      let alarm = stage == .risk && risk == .loss
      return FunnelStage(stage: stage, color: alarm ? Tone.loss.fill : Palette.textQuaternary,
        text: alarm ? Tone.loss.text : Palette.textQuaternary, count: nil, value: alarm ? Format.missing : nil)
    }
  }

  /// A stage in its own colour (or `tone`'s), drawn to `count`; `value` stands in for a missing count.
  private func plain(_ stage: PipelineStage, _ count: Int?, tone: Tone? = nil, value: String? = nil) -> FunnelStage {
    let here = SymbolStage(rawValue: stage.rawValue)
    return FunnelStage(stage: stage, color: tone?.fill ?? stage.fill, text: tone?.text ?? stage.text, count: count,
      value: count.map { $0.formatted() } ?? value, note: here.flatMap { counts.note($0) },
      drops: here.flatMap { counts.dropped($0) } != nil)
  }

  /// Live fences first (the status is newer than any reconciliation), then the latest
  /// reconciliation's match or mismatch; without one, no value (never read as fine). No bar: the
  /// check has no count of its own.
  private var checkStage: FunnelStage {
    let fences = liveFences
    // A recorded day's check comes from its own verdict: its flow has no reconciliation.
    let check = recorded ? BrokerCheck(recorded: sources.clean)
      : BrokerCheck(fencesOn: !fences.isEmpty, calm: status.fencesRaiseNoAlarm, agreement: flow?.reconcile.agreement,
        current: current)
    let value: LocalizedStringResource? = if !fences.isEmpty {
      L10n.FlowStages.fences(fences.count)
    } else {
      switch check.agrees {
      case true?: L10n.FlowStages.match
      case false?: L10n.FlowStages.mismatch
      case nil: nil
      }
    }
    let tone = check.tone
    return FunnelStage(stage: .reconcile, color: tone?.fill ?? PipelineStage.reconcile.fill,
      text: tone?.text ?? PipelineStage.reconcile.text, count: nil, value: value.map { String(localized: $0) })
  }

  /// The stop line's figures: the trades bought and the open positions' stops; nil before any buy
  /// and while the status is not current.
  fileprivate var stopLine: FunnelStops? {
    guard current || recorded else { return nil }
    return FunnelStops(status: recorded ? nil : status, flow: flow, bought: bought)
  }

  /// The day's buys: the flow's, else (only when /flow failed) the status's trades today.
  fileprivate var bought: Int? {
    flow?.stages.first { $0.stage == .order }?.count ?? (flow == nil && !recorded ? status.tradesToday.count : nil)
  }

  /// Today's fences from the status; none on a recorded day.
  fileprivate var liveFences: [Fence] { recorded ? [] : status.fences.blocks }

  /// "2/2 ✓" only when every stop is verified; otherwise the bare count, never a check mark.
  private static func stops(_ verified: Int, of total: Int) -> String {
    String(localized: verified == total ? L10n.Flow.stopsVerified(verified, total) : L10n.Flow.stopsCount(verified, total))
  }

  /// A count as the summary shows it; a dash until known.
  fileprivate func figure(_ count: Int?) -> String {
    count.map { $0.formatted() } ?? Format.missing
  }

  fileprivate var counts: FunnelCounts { FunnelCounts(flow: flow, symbols: symbols) }
}
