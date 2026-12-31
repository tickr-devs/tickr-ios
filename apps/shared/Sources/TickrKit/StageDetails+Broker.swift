import Foundation

/// The broker check's stage: the bot's records against the broker, live and on a recorded day.
extension StageDetail {
  /// The latest reconciliation: agreement, when it read the broker, the mismatch, and the fences
  /// (live from the status, else the flow's), each missing part with the bot's cause. A match and
  /// "no fence" that no longer hold are amber, as the stage itself (`BrokerCheck.agreed`).
  static func reconcile(_ sources: StageSources) -> ([Fact], [Group]) {
    if let clean = sources.clean { return (recorded(clean), []) }
    guard let latest = sources.flow?.reconcile else {
      guard let status = sources.status, case let blocks = status.fences.blocks, !blocks.isEmpty else { return ([], []) }
      return ([fact(L10n.stageFences, String(blocks.count), .amber)], [fences(blocks, status: status)])
    }
    var facts: [Fact] = []
    let fine: Tone = sources.checkHolds ? .green : .amber
    switch latest.agreement {
    case .match?: facts.append(fact(L10n.stageRecords, String(localized: L10n.stageMatch), fine))
    case .mismatch?: facts.append(fact(L10n.stageRecords, String(localized: L10n.stageMismatch), .red))
    case nil: facts.append(fact(L10n.stageRecords, latest.agreementCauseText ?? missing))
    }
    if let read = latest.readAt { facts.append(fact(L10n.stageReadAt, FlowBoard.newYorkMinute(read.date))) }
    if let mismatch = latest.mismatch.flatMap(ApiText.mismatch) { facts.append(fact(L10n.stageMismatchDetail, mismatch, .red)) }
    let fences = (sources.status?.fences ?? latest.fences)?.blocks
    if let fences {
      facts.append(fact(L10n.stageFences, String(fences.count), fences.isEmpty ? fine : .amber))
    } else {
      facts.append(fact(L10n.stageFences, latest.fencesCauseText ?? missing))
    }
    return (facts, [Self.fences(fences ?? [], status: sources.status)])
  }

  /// A recorded day's broker check: what the day's checks said and when the last one ran.
  static func recorded(_ clean: CleanDay) -> [Fact] {
    let records = switch BrokerCheck(recorded: clean).agrees {
    case true?: fact(L10n.stageRecords, String(localized: L10n.stageMatch), .green)
    case false?: fact(L10n.stageRecords, String(localized: L10n.stageMismatch), .red)
    case nil: fact(L10n.stageRecords, ApiText.prose(clean.causeCodes, text: clean.cause) ?? missing)
    }
    let last = clean.lastReconcileAt.map { fact(L10n.stageReadAt, FlowBoard.newYorkMinute($0.date)) }
    return [records] + [last].compactMap { $0 }
  }

  /// Fences as rows: the symbol a fence is about when the live status ties it to one.
  static func fences(_ fences: [Fence], status: StatusV1?) -> Group {
    // Two fences may share a kind (one per position): the row's place keeps its id unique.
    group(L10n.stageFenceList, fences.enumerated().map { index, fence in
      let symbol = status.flatMap { Board.fenceSymbol(fence, status: $0) }
      return Row(id: "\(index)\(StageDetail.separator)\(fence.kind)", symbol: symbol,
        text: ApiText.fenceWithDetail(fence), tone: .amber)
    })
  }
}
