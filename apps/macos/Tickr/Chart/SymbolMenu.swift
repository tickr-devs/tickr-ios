import SwiftUI
import TickrDesign
import TickrKit

/// The chart header's symbol and the list that picks another: a tap opens the apps' own
/// `ChoiceSheet` in a popover from the symbol, with search when the day has many symbols
/// (p-nomenus, never a system menu). Equatable on what it shows, so the chart's refreshes leave an
/// open list alone (`ChartView.symbolMenu`).
struct SymbolMenu: View {
  let symbol: String?
  let symbols: [String]
  let pick: (String) -> Void
  @State private var open = false

  var body: some View {
    Button { open = true } label: {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xs) {
        Text(verbatim: symbol ?? Format.missing)
          .font(Tokens.Typography.metric)
          .foregroundStyle(Palette.textPrimary)
        // The chevron only while there is a symbol to pick: no promise of a list that would not
        // open.
        if !symbols.isEmpty {
          Image(systemName: ChartView.menuSymbol)
            .font(Tokens.Typography.chevron)
            .foregroundStyle(Palette.textQuaternary)
        }
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .fixedSize()
    .disabled(symbols.isEmpty)
    .tip(Text(L10n.Chart.symbolHelp))
    .accessibilityLabel(Text(L10n.Chart.symbol))
    .accessibilityValue(Text(verbatim: symbol ?? Format.missing))
    .choiceSheet(isPresented: $open, title: L10n.Chart.symbol,
      groups: [ChoiceGroup(nil, options: symbols.map { ChoiceOption(id: $0, name: $0) })], selected: symbol) { item in
      pick(item)
    }
  }
}

extension SymbolMenu: @MainActor Equatable {
  static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.symbol == rhs.symbol && lhs.symbols == rhs.symbols
  }
}
