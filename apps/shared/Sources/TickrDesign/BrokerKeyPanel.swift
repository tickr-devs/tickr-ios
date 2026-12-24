import SwiftUI
import TickrKit

// The broker keys as both apps' Settings draw them (GET /broker): the content of the broker keys
// card. Everything it says comes from `BrokerKeyCard`.

extension BrokerKeyCard.State {
  var tone: Tone {
    switch self {
    case .working: .profit
    case .noAnswer, .removing, .removingNow, .atRestart: .warning
    case .checked, .notChecked, .other: .neutral
    case .refused, .missing: .loss
    }
  }
}

extension BrokerKeyCard.Row {
  /// A missing key alarms only where the bot trades; elsewhere it is a plain fact.
  var tone: Tone { state == .missing && !trades ? .neutral : state.tone }

  /// Symbol of the state in the explanation.
  var stateSymbol: String {
    switch state {
    case .working: Symbols.passed
    case .noAnswer, .removing, .removingNow, .atRestart: Self.waitingSymbol
    case .checked: Symbols.gateClosed
    case .notChecked, .other: Self.unknownSymbol
    case .refused, .missing: Symbols.failure
    }
  }

  /// Symbol of a state that will change by itself.
  static let waitingSymbol = "clock.fill"
  /// Symbol of a key the bot can say nothing about.
  static let unknownSymbol = "questionmark.circle.fill"
}

/// The broker keys card's content: a row per key with its last four characters and its state. A
/// press on a row explains the state, in a sheet on iOS and a popover on the Mac.
public struct BrokerKeyPanel: View {
  /// Symbol of a key's row.
  static let keySymbol = "key.fill"
  /// Start of a row's accessibility id, for the UI tests; the row's place follows it.
  public static let rowID = "settings-broker-key-"

  let card: BrokerKeyCard
  @State private var explained: BrokerKeyCard.Row.ID?

  public init(_ card: BrokerKeyCard) { self.card = card }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      ForEach(Array(card.rows.enumerated()), id: \.element.id) { place, row in
        if place > 0 { Divider().overlay(Palette.separator) }
        Button { explained = row.id } label: { face(row) }
          .buttonStyle(.plain)
          .accessibilityIdentifier(Self.rowID + String(place))
          #if os(macOS)
          .popover(isPresented: explains(row), arrowEdge: .bottom) { sheet(row).inPopover() }
          #else
          .sheet(isPresented: explains(row)) { sheet(row) }
          #endif
      }
    }
  }

  private func face(_ row: BrokerKeyCard.Row) -> some View {
    SystemRow(row.title, symbol: Self.keySymbol, health: .unknown, tone: row.alarms ? .loss : .accent,
      note: row.masked.map { Text(verbatim: $0) }) {
      HStack(spacing: Tokens.Space.s) {
        Badge(row.badge, tone: row.tone)
        Image(systemName: Symbols.next)
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textQuaternary)
          .accessibilityHidden(true)
      }
    }
    .contentShape(Rectangle())
  }

  /// Read from the card at hand, so an open explanation follows the key's state.
  private func sheet(_ row: BrokerKeyCard.Row) -> CardSheet<TitledNotice> {
    CardSheet(title: row.title, subtitle: row.masked.map { BrokerKeyText.verbatim($0) }, close: { explained = nil },
      rows: { TitledNotice(row.badge, line: row.explanation, systemImage: row.stateSymbol, tone: row.tone) })
  }

  private func explains(_ row: BrokerKeyCard.Row) -> Binding<Bool> {
    Binding(get: { explained == row.id }, set: { if !$0 { explained = nil } })
  }
}
