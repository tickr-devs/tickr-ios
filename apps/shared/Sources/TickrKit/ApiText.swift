import Foundation
import os

/// The bot's codes in the person's language (ApiCodes.swift, with the catalog of this package):
/// a known code reads translated, an unknown one falls back to the bot's own English text, so a
/// newer bot never shows a blank. Both apps use these, so they say the same thing.
public enum ApiText {
  /// Shown wherever a value is missing: the one placeholder of both apps and TickrKit.
  public static let missing = "—"
  /// Joins a fence's kind and its key ("Foreign position · EFGH").
  static let keySeparator = " · "
  /// Between a fence's title and the bot's detail.
  static let detailSeparator = ": "

  /// The value a block's sentence can name (`EntryBlock.params`), and how the sentence writes it.
  static let symbolsParam = "symbols"
  static let symbolsToken = "\(ReasonParam.tokenStart)\(symbolsParam)\(ReasonParam.tokenEnd)"

  /// Why entries are blocked.
  public static func entryBlock(_ block: EntryBlock) -> String {
    block.stopsRefusedText ?? blockCause(block.cause, params: block.params) ?? block.text
  }

  /// An entry block's cause code (`EntryBlock.cause`: a block code or the fence that blocks) in
  /// words; nil only for a code this app does not know. Without the symbols its sentence names
  /// (a Live Activity carries the code alone) the sentence leaves them out.
  public static func blockCause(_ cause: String, params: [String: String] = [:]) -> String? {
    if let code = BlockCode(rawValue: cause) {
      let words = String(localized: code.title)
      guard words.contains(symbolsToken) else { return words }
      guard let symbols = params[symbolsParam] else { return String(localized: L10n.waitingOtherTrades) }
      return words.replacing(symbolsToken, with: symbols)
    }
    if let kind = FenceKind(rawValue: cause) { return String(localized: kind.title) }
    return nil
  }

  /// A fence's kind with its key, if any; the bot's detail stays in `Fence.text`.
  public static func fence(_ fence: Fence) -> String {
    fenceTitle(fence.kind)
  }

  /// A fence's kind as the bot names it ("foreign-position:EFGH") in words. The key follows only
  /// when it is a symbol (a foreign position); every other key is the bot's trade or order id,
  /// which means nothing to a person. A kind this app does not know reads as "Other block".
  public static func fenceTitle(_ fenceKind: String) -> String {
    let parts = fenceKind.split(separator: Fence.keySeparator, maxSplits: 1).map(String.init)
    guard let kind = fenceKindCase(parts.first ?? fenceKind) else { return String(localized: L10n.fenceOther) }
    let title = String(localized: kind.title)
    return parts.count > 1 && symbolKeyed.contains(kind) ? title + keySeparator + parts[1] : title
  }

  /// Between two causes of a broker mismatch (`AccountV1.mismatch`), as the bot joins them.
  static let causeSeparator = "; "

  /// Why the broker differs from the bot's records, in the person's language: the title of each
  /// fence the bot names ("quantity-mismatch:t1: broker holds 0, …"), each once, never its code or
  /// its trade's id. A kind from a newer bot reads as "Other block". Nil when the bot names no
  /// fence, only its general sentence: that they differ is said beside it.
  public static func mismatch(_ causes: String) -> String? {
    var titles: [String] = []
    for cause in causes.split(separator: causeSeparator) {
      // A fence by its shape, "kind: …" or "kind:key: …", whether this app knows the kind or not.
      guard let named = cause.prefixMatch(of: #/([a-z]+(?:-[a-z]+)*(?::[^\s:]+)?): /#) else { continue }
      let kind = String(named.output.1)
      let title = fenceTitle(kind)
      if !titles.contains(title) { titles.append(title) }
    }
    return titles.isEmpty ? nil : titles.joined(separator: causeSeparator)
  }

  /// Fences keyed by a symbol rather than by the bot's trade or client order id
  /// (src/tickr/engine/core.py `_set_fence`).
  static let symbolKeyed: Set<FenceKind> = [.foreignPosition]

  /// A fence's name ("foreign-position") as its case.
  public static func fenceKindCase(_ name: String) -> FenceKind? {
    FenceKind(rawValue: name.replacing("-", with: "_"))
  }

  /// What the fence says, in the person's language when the bot sent its cause as a code with
  /// every value the sentence needs, else the bot's own words. It often says what to do ("close
  /// the position in the broker's app"), so it stays visible.
  public static func fenceDetail(_ fence: Fence) -> String {
    FenceReason(rawValue: fence.code)?.text(fence.params) ?? fence.text
  }

  /// The fence in words followed by what it says.
  public static func fenceWithDetail(_ fence: Fence) -> String {
    let title = Self.fence(fence)
    return joined(title, fenceDetail(fence), name: Self.fence(fence))
  }

  /// The fence's title about `symbol`, when the apps know which position it concerns: the
  /// symbol first, in place of the bot's internal key (a trade or order id). Without a symbol,
  /// `fence(_:)`.
  public static func fence(_ fence: Fence, symbol: String?) -> String {
    guard let symbol else { return Self.fence(fence) }
    let name = String(fence.kind.prefix { $0 != Fence.keySeparator })
    let title = String(localized: fenceKindCase(name)?.title ?? L10n.fenceOther)
    return symbol + keySeparator + title
  }

  /// `fence(_:symbol:)` followed by what the fence says, so the symbol survives a cut line.
  public static func fenceWithDetail(_ fence: Fence, symbol: String?) -> String {
    let title = Self.fence(fence, symbol: symbol)
    return joined(title, fenceDetail(fence), name: Self.fence(fence))
  }

  /// `title` followed by `detail`; the title alone where the detail only repeats its `name` ("Entries
  /// paused by you", which is both the block's name and its cause).
  private static func joined(_ title: String, _ detail: String, name: String) -> String {
    detail.isEmpty || detail == name ? title : title + detailSeparator + detail
  }

  /// The trading gate's cause in the person's language, else the bot's own words.
  public static func gate(_ gate: Gate) -> String {
    GateReason(rawValue: gate.code)?.text(gate.params) ?? gate.cause
  }

  /// The gate's own reason code inside a GATE_CLOSED refusal's params.
  static let gateKey = "gate"

  /// A refused entry's detail in the person's language, from its code and values; nil when this
  /// app has no sentence for it or the bot did not send every value (show the bot's words then).
  public static func refusalDetail(code: String, params: [String: String]) -> String? {
    if code == RefusalCode.gateClosed.rawValue {
      return params[gateKey].flatMap(GateReason.init(rawValue:))?.text(params)
    }
    return RefusalReason(rawValue: code)?.text(params)
  }

  /// A structured refusal's detail: the sentence, else the bot's message.
  public static func refusal(_ refusal: RefusalV1) -> String {
    refusalDetail(code: refusal.code, params: refusal.params) ?? refusal.message
  }

  /// A broker order's side, type and status in words; a value this app does not know reads as
  /// "Unknown side", "Unknown type" or "Unknown status", never as the broker's code.
  public static func orderSide(_ raw: String) -> String {
    String(localized: OrderSide(rawValue: raw)?.title ?? L10n.orderSideOther)
  }

  public static func orderType(_ raw: String) -> String {
    String(localized: OrderKind(rawValue: raw)?.title ?? L10n.orderTypeOther)
  }

  public static func orderStatus(_ raw: String) -> String {
    String(localized: OrderStatus(rawValue: raw)?.title ?? L10n.orderStatusOther)
  }

  /// Where the bot trades (`environment` of status and settings) in words. The three known
  /// environments read localized; any other is a name set in config/bot.toml, so it
  /// reads as written (like a strategy name), and only an empty one reads as "Unknown environment".
  public static func environment(_ raw: String) -> String {
    if let known = BotEnvironment(rawValue: raw) { return String(localized: known.title) }
    return raw.isEmpty ? String(localized: L10n.environmentUnknown) : raw
  }

  /// The environment badge's spoken name ("Environment: Paper trading"), the same on every screen.
  public static func environmentLabel(_ raw: String) -> String {
    String(localized: L10n.environmentLabel(environment(raw)))
  }

  /// A strategy check's rule; a rule this app does not know (a newer strategy) reads as
  /// "Other check", never as the strategy's key.
  public static func rule(_ raw: String) -> String {
    String(localized: CheckRule(rawValue: raw)?.title ?? L10n.ruleOther)
  }

  /// Where a code this app does not know is kept for diagnostics: the unified log (Console,
  /// subsystem and category below, debug level), never the screen.
  public static let diagnosticsSubsystem = "bot.tickr.kit"
  static let diagnosticsCategory = "unknown-code"

  /// A cause code this app does not know (why a symbol stopped, from a bot of another release):
  /// "Other reason" in the person's language; the code itself goes to the diagnostics log.
  public static func otherReason(_ code: String) -> String {
    Logger(subsystem: diagnosticsSubsystem, category: diagnosticsCategory)
      .debug("\(code, privacy: .public)")
    return String(localized: L10n.reasonOther)
  }
}

/// The environments the bot names in `environment`: the tables under [environments] in
/// config/bot.toml. Only for display; nothing in the apps behaves differently by environment.
public enum BotEnvironment: String, Sendable {
  case sandbox
  case production
  /// `tickr demo` (config/demo.toml).
  case demo

  public var title: LocalizedStringResource {
    switch self {
    case .sandbox: L10n.environmentSandbox
    case .production: L10n.environmentProduction
    case .demo: L10n.environmentDemo
    }
  }

  /// The side of paper | live this environment is on: the demo day trades no real money, so it is paper.
  public var tradingMode: BotEnvironment { self == .production ? .production : .sandbox }
}

extension Fence {
  /// Separates a fence's kind from its key in `kind` ("foreign-position:EFGH").
  public static let keySeparator: Character = ":"

  /// The kind without its key; nil for one the apps do not know.
  var kindCase: FenceKind? { ApiText.fenceKindCase(String(kind.prefix { $0 != Self.keySeparator })) }
}
