/// What the bot answers about one trading day.
public protocol DayDocument {
  /// The day the answer is about; for a span of days its last one.
  var documentDay: WireDate { get }
}

extension FlowV1: DayDocument { public var documentDay: WireDate { day } }
extension WatchingV1: DayDocument { public var documentDay: WireDate { day } }
extension SymbolsV1: DayDocument { public var documentDay: WireDate { day } }
extension MoversV1: DayDocument { public var documentDay: WireDate { day } }
extension SkippedV1: DayDocument { public var documentDay: WireDate { day } }
extension DayEventsV1: DayDocument { public var documentDay: WireDate { day } }
extension PerformanceV1: DayDocument { public var documentDay: WireDate { toDay } }
