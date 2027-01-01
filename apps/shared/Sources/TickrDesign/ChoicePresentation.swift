import SwiftUI
import TickrKit

/// The title of the apps' own choice panels (`ChoiceSheet`, `ChartKindSheet`, `ChoicePanel`),
/// then a round X that closes the panel; at an accessibility text size the buttons stand on a row
/// above the title. VoiceOver reads the title first either way.
public struct ChoiceHeader: View {
  let title: LocalizedStringResource
  let close: @MainActor () -> Void
  /// A panel opened inside another: the way back, with its name for VoiceOver.
  let back: (label: LocalizedStringResource, action: @MainActor () -> Void)?
  /// False while the panel must stay open: the X is dimmed.
  let closes: Bool

  public init(
    title: LocalizedStringResource, close: @escaping @MainActor () -> Void,
    back: (label: LocalizedStringResource, action: @MainActor () -> Void)? = nil, closes: Bool = true
  ) {
    self.closes = closes
    self.title = title
    self.close = close
    self.back = back
  }

  @Environment(\.dynamicTypeSize) private var typeSize

  public var body: some View {
    if typeSize.isAccessibilitySize {
      // At the largest text sizes the buttons take a row of their own above the title, which
      // then has the whole width: beside them a word as long as "Indicators" broke mid-word.
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        HStack(spacing: Tokens.Space.s) {
          backButton
          Spacer(minLength: .zero)
          closeButton
        }
        titleText
      }
      // The title's sort priority orders the header's own elements only.
      .accessibilityElement(children: .contain)
    } else {
      HStack(alignment: .top, spacing: Tokens.Space.s) {
        backButton
        titleText
        closeButton
      }
      .accessibilityElement(children: .contain)
    }
  }

  @ViewBuilder private var backButton: some View {
    if let back {
      Button(action: back.action) {
        Image(systemName: Symbols.previous)
      }
      .buttonStyle(.icon(compact: true))
      .accessibilityLabel(Text(back.label))
    }
  }

  private var titleText: some View {
    Text(title)
      .font(Tokens.Typography.heading)
      .foregroundStyle(Palette.textPrimary)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityAddTraits(.isHeader)
      // Read before the buttons, also when they stand above it.
      .accessibilitySortPriority(Self.titleReadFirst)
  }

  /// VoiceOver's sort priority of the title: above the buttons' default of 0.
  static let titleReadFirst: Double = 1

  private var closeButton: some View {
    Button(action: close) {
      Image(systemName: ListCap.closeSymbol)
    }
    .buttonStyle(.icon(compact: true))
    .disabled(!closes)
    .keyboardShortcut(.cancelAction)
    .help(Text(ListWords.closeHelp))
    .accessibilityLabel(Text(ListWords.close))
    .accessibilityIdentifier(ListCap.closeID)
  }
}

/// Presents one of the apps' own choice panels (p-nomenus): a bottom sheet on the iPhone (a
/// compact width) held upright and at an accessibility text size anywhere, otherwise a popover from
/// the view it is attached to: on the iPad, the Mac and an iPhone on its side. The text size is the
/// panel's own: the whole-screen chart caps its text below the accessibility sizes
/// (`CandleChart.largestText` in the iPhone app), its panels take that cap with it and open as
/// popovers at every setting. The panel is told which one it is in, for its popover width and height
/// cap. A panel that is open while the screen turns from one form to the other closes: its button may
/// be gone from the turned screen, and a popover needs one to stand at.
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
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  @Environment(\.dynamicTypeSize) private var typeSize
  #endif
  /// Whether the open panel opened as a sheet; nil while none is open. It keeps that form until it has
  /// closed: a presentation handed over to the other form in the middle of a turn stayed on the screen.
  @State private var openedAsSheet: Bool?

  /// The form for the screen as it is now.
  private var sheet: Bool {
    #if os(iOS)
    ChoiceLook.opensAsSheet(
      narrow: sizeClass == .compact, short: verticalSizeClass == .compact, largeText: typeSize.isAccessibilitySize)
    #else
    false
    #endif
  }

  private var variant: String { UserDefaults.standard.string(forKey: "panelVariant") ?? "A" }

  func body(content: Content) -> some View {
    let sheetNow = openedAsSheet ?? sheet
    return content
      .sheet(isPresented: sheetNow ? $isPresented : .constant(false)) {
        sized(panel(false))
          .presentationSurface()
          .background(TurnCloser(variant: variant) { isPresented = false })
      }
      .popover(isPresented: sheetNow ? .constant(false) : $isPresented) {
        panel(true)
          .presentationCompactAdaptation(.popover)
      }
      .onChange(of: isPresented) { _, open in openedAsSheet = open ? sheet : nil }
      .onChange(of: sheet) {
        print("PANEL sheet now \(sheet), open \(isPresented)")
        isPresented = false
      }
      .onDisappear { print("PANEL button gone, open \(isPresented)") }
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

/// A panel of the apps' own (p-nomenus) for any content: the title with a round X, then the
/// content, scrolling when it is taller than the sheet; in a popover the popover's width and a cap
/// on its height. Presented with `choicePanel(isPresented:fitsContent:panel:)`.
public struct ChoicePanel<Content: View>: View {
  let title: LocalizedStringResource
  let popover: Bool
  let close: @MainActor () -> Void
  let back: (label: LocalizedStringResource, action: @MainActor () -> Void)?
  let closes: Bool
  let content: Content

  /// `back`, for a panel opened inside another, puts the way back before the title. `closes` false
  /// dims the X, for a sheet that stays while its command is on its way.
  public init(
    title: LocalizedStringResource, popover: Bool, close: @escaping @MainActor () -> Void,
    back: (label: LocalizedStringResource, action: @MainActor () -> Void)? = nil, closes: Bool = true,
    @ViewBuilder content: () -> Content
  ) {
    self.title = title
    self.popover = popover
    self.close = close
    self.back = back
    self.closes = closes
    self.content = content()
  }

  public var body: some View {
    ScrollView {
      content
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding([.horizontal, .bottom], Tokens.Space.l)
    }
    .scrollBounceBehavior(.basedOnSize)
    // Tells a fitted sheet its content's height (`sheetFitsContent`).
    .scrollEdgeHints()
    .sheetHead { ChoiceHeader(title: title, close: close, back: back, closes: closes) }
    .frame(width: popover ? Tokens.Size.popover : nil)
    .frame(maxHeight: popover ? ChoiceLook.popoverHeight : nil)
    .background(Palette.surface)
    .accessibilityElement(children: .contain)
  }
}

/// A row of a tools panel that turns something on or off: its name, with a line on what it does
/// when there is one, then the design's switch. The whole row turns it.
public struct SwitchRow: View {
  let title: LocalizedStringResource
  let detail: LocalizedStringResource?
  @Binding var isOn: Bool

  public init(_ title: LocalizedStringResource, detail: LocalizedStringResource? = nil, isOn: Binding<Bool>) {
    self.title = title
    self.detail = detail
    self._isOn = isOn
  }

  public var body: some View {
    Toggle(isOn: $isOn) {
      PanelRowLabel(title: title, detail: detail)
    }
    .toggleStyle(SwitchRowStyle())
  }
}

/// A row of a tools panel that does something or opens more: its name with a line under it,
/// then a symbol at the trailing edge.
public struct ActionRow: View {
  let title: LocalizedStringResource
  let detail: LocalizedStringResource
  let symbol: String
  let action: @MainActor () -> Void

  public init(
    _ title: LocalizedStringResource, detail: LocalizedStringResource, symbol: String,
    action: @escaping @MainActor () -> Void
  ) {
    self.title = title
    self.detail = detail
    self.symbol = symbol
    self.action = action
  }

  public var body: some View {
    Button(action: action) {
      HStack(spacing: Tokens.Space.s) {
        PanelRowLabel(title: title, detail: detail)
        Image(systemName: symbol)
          .foregroundStyle(Palette.textTertiary)
          .accessibilityHidden(true)
      }
      .frame(maxWidth: .infinity, minHeight: Tokens.Size.touchTarget, alignment: .leading)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

/// A panel row's name, and under it a line on what the row does; both wrap whole.
private struct PanelRowLabel: View {
  let title: LocalizedStringResource
  let detail: LocalizedStringResource?

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(title)
        .font(Tokens.Typography.body.weight(.semibold))
        .foregroundStyle(Palette.textPrimary)
      if let detail {
        Text(detail)
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textTertiary)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// A `SwitchRow`'s layout: the label, then the design's switch; a tap anywhere on the row turns it.
private struct SwitchRowStyle: ToggleStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: Tokens.Space.s) {
      configuration.label
      Toggle(isOn: configuration.$isOn) { configuration.label }
        .labelsHidden()
        .toggleStyle(.designSwitch(tint: Palette.accent))
        .accessibilityHidden(true)
    }
    .frame(minHeight: Tokens.Size.touchTarget)
    .contentShape(Rectangle())
    .onTapGesture { configuration.isOn.toggle() }
    .accessibilityElement(children: .ignore)
    .accessibilityRepresentation {
      Toggle(isOn: configuration.$isOn) { configuration.label }
    }
  }
}

public extension View {
  /// Opens a panel of the apps' own from this view while `isPresented`: a bottom sheet on an
  /// upright iPhone and at an accessibility text size, fitted to its content (`fitsContent`) or at
  /// the medium and large heights, otherwise a popover from this view on the iPad, the Mac and an
  /// iPhone on its side. `panel` gets whether it is in a popover.
  func choicePanel<Panel: View>(
    isPresented: Binding<Bool>, fitsContent: Bool = true,
    @ViewBuilder panel: @escaping @MainActor (_ popover: Bool) -> Panel
  ) -> some View {
    modifier(ChoicePresentation(isPresented: isPresented, height: fitsContent ? .fitted : .detents, panel: panel))
  }
}

#if os(iOS)
/// Probe: closes the sheet it stands in once a turn has ended (B), or as it begins (C).
private struct TurnCloser: UIViewControllerRepresentable {
  let variant: String
  let close: () -> Void

  final class Watcher: UIViewController {
    var variant = ""
    var close: () -> Void = {}
    override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
      super.viewWillTransition(to: size, with: coordinator)
      print("PANEL turn to \(size), variant \(variant)")
      if variant == "C" { dismiss(animated: false); close() }
      if variant == "B" {
        coordinator.animate(alongsideTransition: nil) { _ in
          MainActor.assumeIsolated { print("PANEL turned"); self.dismiss(animated: false); self.close() }
        }
      }
    }
  }

  func makeUIViewController(context: Context) -> Watcher { Watcher() }
  func updateUIViewController(_ watcher: Watcher, context: Context) { watcher.variant = variant; watcher.close = close }
}
#else
private struct TurnCloser: View {
  let variant: String
  let close: () -> Void
  var body: some View { EmptyView() }
}
#endif
