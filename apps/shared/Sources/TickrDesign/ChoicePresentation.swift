import SwiftUI
import TickrKit

/// The title of the apps' own choice panels (`ChoiceSheet`, `ChartKindSheet`), then a round X
/// that closes the panel.
struct ChoiceHeader: View {
  let title: LocalizedStringResource
  let close: @MainActor () -> Void

  var body: some View {
    HStack(alignment: .top, spacing: Tokens.Space.s) {
      Text(title)
        .font(Tokens.Typography.heading)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
      Button(action: close) {
        Image(systemName: ListCap.closeSymbol)
      }
      .buttonStyle(.icon(compact: true))
      .keyboardShortcut(.cancelAction)
      .help(Text(ListWords.closeHelp))
      .accessibilityLabel(Text(ListWords.close))
    }
  }
}

/// Presents one of the apps' own choice panels (p-nomenus): a bottom sheet on the iPhone (a
/// compact width), a popover from the view it is attached to on the iPad and the Mac. The panel
/// is told which one it is in, for its popover width and height cap.
struct ChoicePresentation<Panel: View>: ViewModifier {
  /// How tall the bottom sheet is.
  enum Height {
    /// The system's medium and large heights, for a list that may be long.
    case detents
    /// Its content's height (`sheetFitsContent`).
    case fitted
  }

  @Binding var isPresented: Bool
  let height: Height
  let panel: @MainActor (_ popover: Bool) -> Panel
  #if os(iOS)
  @Environment(\.horizontalSizeClass) private var sizeClass
  #endif

  /// The width is compact: a bottom sheet rather than a popover.
  private var sheet: Bool {
    #if os(iOS)
    sizeClass == .compact
    #else
    false
    #endif
  }

  func body(content: Content) -> some View {
    content
      .sheet(isPresented: sheet ? $isPresented : .constant(false)) {
        sized(panel(false))
          .presentationBackground(Palette.surface)
      }
      .popover(isPresented: sheet ? .constant(false) : $isPresented) {
        panel(true)
          .presentationCompactAdaptation(.popover)
      }
  }

  @ViewBuilder
  private func sized(_ panel: Panel) -> some View {
    switch height {
    case .fitted:
      panel.sheetFitsContent()
    case .detents:
      #if os(iOS)
      panel.presentationDetents([.medium, .large])
      #else
      panel
      #endif
    }
  }
}
