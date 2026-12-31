import SwiftUI
import TickrDesign
import TickrKit

#if os(iOS)
public struct ProbeTables: View {
  struct Line: Identifiable { let id: Int; let time: String; let symbol: String; let exit: String; let money: String }
  static let lines = [Line(id: 0, time: "10:01:12", symbol: "KXTR", exit: "MUCHO TIEMPO SIN STOP", money: "-$50.49"),
    Line(id: 1, time: "10:24:09", symbol: "BRK.B", exit: "CERRADA", money: "+$1,105.28")]
  static let es = ["CERRADA", "SÍMBOLO", "SALIDA", "RESULTADO"]
  static let en = ["CLOSED", "SYMBOL", "EXIT", "RESULT"]
  let page: Int
  public init(page: Int) { self.page = page }

  public var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 6) {
        if page == 4 {
          HStack(alignment: .top) {
            ChartKindSheet(selected: .candles, popover: true, close: {}, choose: { _ in }).frame(width: 340, height: 330)
            ChoiceGrid(columns: 3) {
              ForEach(ChartDrawing.Kind.allCases, id: \.self) { kind in
                ChoiceCell(kind.title) {} drawing: { ChoiceSymbol(Image(systemName: kind.symbol)) }
              }
            }.frame(width: 300)
          }
        } else {
          ForEach([0, 20, 40, 80, 200], id: \.self) { extra in
            ForEach([Self.es, Self.en], id: \.self) { words in
              one(words, CGFloat(extra))
            }
          }
        }
      }.padding(.horizontal, 30)
    }
    .background(Palette.background)
  }

  @ViewBuilder func one(_ words: [String], _ extra: CGFloat) -> some View {
    let g: CGFloat = 16.0 / 12
    let width = 442 * g + 17 * 3 + 32 + extra
    Text(verbatim: "page \(page) \(words[0]) least+\(Int(extra)) = \(Int(width))").font(.caption2)
    Group {
      if page == 0 { table(words, g) }
      if page == 1 { table(words, g).contentMargins(.horizontal, 0, for: .scrollContent) }
      if page == 2 { fixed(words, g) }
      if page == 3 { table(words, g).listStyle(.plain) }
    }
    .font(.callout.monospaced())
    .scrollContentBackground(.hidden).scrollDisabled(true)
    .frame(width: width, height: 170)
    .border(Color.red.opacity(0.5))
  }

  func head(_ word: String) -> Text { Text(verbatim: word).font(Tokens.Typography.label) }

  func table(_ w: [String], _ g: CGFloat) -> some View {
    Table(Self.lines) {
      TableColumn(head(w[0])) { l in cell(l.time) }.width(min: 60 * g, ideal: 76 * g)
      TableColumn(head(w[1])) { l in cell(l.symbol) }.width(min: 46 * g, ideal: 56 * g)
      TableColumn(head(w[2])) { l in cell(l.exit) }.width(min: 260 * g, ideal: 300 * g)
      TableColumn(head(w[3])) { l in cell(l.money) }.width(min: 76 * g, ideal: 88 * g)
    }
  }

  func fixed(_ w: [String], _ g: CGFloat) -> some View {
    Table(Self.lines) {
      TableColumn(head(w[0])) { l in cell(l.time) }.width(60 * g)
      TableColumn(head(w[1])) { l in cell(l.symbol) }.width(56 * g)
      TableColumn(head(w[2])) { l in cell(l.exit) }.width(min: 240 * g)
      TableColumn(head(w[3])) { l in cell(l.money) }.width(76 * g)
    }
  }

  func cell(_ text: String) -> some View {
    Text(verbatim: text).frame(maxWidth: .infinity, alignment: .leading).background(Color.blue.opacity(0.2))
  }
}
#endif
