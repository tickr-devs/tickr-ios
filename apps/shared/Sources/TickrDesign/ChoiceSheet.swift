import SwiftUI
import TickrKit

/// One option of a `ChoiceSheet`: its name, the line under it, its result where known and its
/// role's label.
public struct ChoiceOption<ID: Hashable>: Identifiable {
  public let id: ID
  /// Shown in bold mono; it wraps whole, never cut.
  public let name: String
  /// The line under the name (a version), if any.
  public let detail: String?
  /// The option's result today, where known.
  public let result: Decimal?
  /// The coloured label at the row's end, if any.
  public let role: (title: LocalizedStringResource, tone: Tone)?

  public init(
    id: ID, name: String, detail: String? = nil, result: Decimal? = nil,
    role: (title: LocalizedStringResource, tone: Tone)? = nil
  ) {
    self.id = id
    self.name = name
    self.detail = detail
    self.result = result
    self.role = role
  }
}

/// A group of a `ChoiceSheet`'s options under a small heading (none for a group without a title).
public struct ChoiceGroup<ID: Hashable> {
  public let title: LocalizedStringResource?
  public let options: [ChoiceOption<ID>]

  public init(_ title: LocalizedStringResource?, options: [ChoiceOption<ID>]) {
    self.title = title
    self.options = options
  }
}

/// The apps' own list of choices (p-nomenus), never a system menu or picker: a title with a round
/// X, then the options in groups, each a row with a ring that is filled with a check on the chosen
/// one. A list longer than `ChoiceLook.searchFrom` options gets a search field. A tap on a row
/// chooses it and closes. Presented with `choiceSheet(isPresented:…)`: a bottom sheet on the
/// iPhone, a popover from its chip on the iPad and the Mac.
public struct ChoiceSheet<ID: Hashable>: View {
  let title: LocalizedStringResource
  let groups: [ChoiceGroup<ID>]
  let selected: ID?
  /// In a popover: a fixed width and a cap on the height.
  let popover: Bool
  let close: @MainActor () -> Void
  let choose: @MainActor (ID) -> Void
  @State private var query = ""

  public init(
    title: LocalizedStringResource, groups: [ChoiceGroup<ID>], selected: ID?, popover: Bool,
    close: @escaping @MainActor () -> Void, choose: @escaping @MainActor (ID) -> Void
  ) {
    self.title = title
    self.groups = groups
    self.selected = selected
    self.popover = popover
    self.close = close
    self.choose = choose
  }

  private var searches: Bool { groups.map(\.options.count).reduce(0, +) > ChoiceLook.searchFrom }

  /// The groups with only the options the search matches, empty groups left out.
  private var shown: [ChoiceGroup<ID>] {
    let words = query.trimmingCharacters(in: .whitespaces)
    guard searches, !words.isEmpty else { return groups }
    return groups.compactMap { group in
      let options = group.options.filter {
        $0.name.localizedCaseInsensitiveContains(words) || ($0.detail?.localizedCaseInsensitiveContains(words) ?? false)
      }
      return options.isEmpty ? nil : ChoiceGroup(group.title, options: options)
    }
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      header
      if searches { searchField }
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: Tokens.Space.m) {
            ChoiceList(groups: shown, selected: selected, choose: choose)
            if shown.isEmpty {
              Text(ChoiceWords.noMatch)
                .font(Tokens.Typography.caption)
                .foregroundStyle(Palette.textTertiary)
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.bottom, Tokens.Space.l)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgeHints()
        .onAppear {
          if let selected { proxy.scrollTo(selected, anchor: .center) }
        }
      }
    }
    .padding([.horizontal, .top], Tokens.Space.l)
    .frame(width: popover ? Tokens.Size.popover : nil)
    .frame(maxHeight: popover ? ChoiceLook.popoverHeight : nil)
    .background(Palette.surface)
    .accessibilityElement(children: .contain)
  }

  /// The title, then a round X.
  private var header: some View {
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

  private var searchField: some View {
    HStack(spacing: Tokens.Space.s) {
      Image(systemName: ChoiceLook.searchSymbol)
        .foregroundStyle(Palette.textQuaternary)
        .accessibilityHidden(true)
      // The prompt is drawn under the field, so it wraps at the largest text sizes where a
      // field's own prompt would end in "…"; the label stays for VoiceOver.
      ZStack(alignment: .leading) {
        if query.isEmpty {
          Text(ChoiceWords.search)
            .foregroundStyle(Palette.textQuaternary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityHidden(true)
        }
        TextField(text: $query, prompt: Text(verbatim: ChoiceLook.noPrompt)) { Text(ChoiceWords.search) }
          .accessibilityLabel(Text(ChoiceWords.search))
          .autocorrectionDisabled()
          .textFieldStyle(.plain)
      }
      .font(Tokens.Typography.calloutMono)
    }
    .padding(.horizontal, Tokens.Space.m)
    .frame(minHeight: Tokens.Size.touchTarget)
    .background(Palette.chipFill, in: Capsule())
    .overlay { Capsule().strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin) }
  }
}

/// A `ChoiceSheet`'s groups of rows, also shown in place inside a popover that is already open
/// (the Mac Trades' "Another strategy"): each group's heading, then its rows on one panel, a
/// hairline between them; a tap chooses a row.
public struct ChoiceList<ID: Hashable>: View {
  let groups: [ChoiceGroup<ID>]
  let selected: ID?
  let choose: @MainActor (ID) -> Void
  @Environment(\.dynamicTypeSize) private var typeSize

  public init(groups: [ChoiceGroup<ID>], selected: ID?, choose: @escaping @MainActor (ID) -> Void) {
    self.groups = groups
    self.selected = selected
    self.choose = choose
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
        section(group)
      }
    }
  }

  /// A group's heading, then its rows on one panel, a hairline between them.
  private func section(_ group: ChoiceGroup<ID>) -> some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
    return VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      if let heading = group.title {
        Text(heading)
          .font(Tokens.Typography.label)
          .textCase(.uppercase)
          .foregroundStyle(Palette.textQuaternary)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
      }
      VStack(spacing: 0) {
        ForEach(Array(group.options.enumerated()), id: \.offset) { index, option in
          if index > 0 {
            Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin)
          }
          row(option)
            .id(option.id)
        }
      }
      .background(Palette.surfaceSunken, in: shape)
      .overlay(shape.strokeBorder(Palette.separator, lineWidth: Tokens.Stroke.thin))
    }
  }

  /// One option: the ring, the name over its line, then its result and role (under the line at
  /// accessibility text sizes, where they would squeeze the name).
  private func row(_ option: ChoiceOption<ID>) -> some View {
    let chosen = option.id == selected
    return Button {
      choose(option.id)
    } label: {
      HStack(alignment: .center, spacing: Tokens.Space.s) {
        mark(chosen)
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          Text(verbatim: option.name)
            .font(Tokens.Typography.calloutMono.bold())
            .foregroundStyle(Palette.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
          if let detail = option.detail {
            Text(verbatim: detail)
              .font(Tokens.Typography.captionMono)
              .foregroundStyle(Palette.textTertiary)
              .fixedSize(horizontal: false, vertical: true)
          }
          if typeSize.isAccessibilitySize { trailing(option) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if !typeSize.isAccessibilitySize { trailing(option) }
      }
      .padding(.horizontal, Tokens.Space.m)
      .padding(.vertical, Tokens.Space.s)
      .frame(minHeight: Tokens.Size.touchTarget)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }

  @ViewBuilder
  private func trailing(_ option: ChoiceOption<ID>) -> some View {
    if option.result != nil || option.role != nil {
      HStack(spacing: Tokens.Space.s) {
        if let result = option.result {
          Text(verbatim: Money.signedUSD(result))
            .font(Tokens.Typography.captionMono)
            .foregroundStyle(Palette.result(result))
        }
        if let role = option.role {
          Badge(role.title, tone: role.tone)
        }
      }
      .fixedSize()
    }
  }

  /// The chosen option's ring, filled with a check; the others' empty ring.
  @ViewBuilder
  private func mark(_ chosen: Bool) -> some View {
    if chosen {
      Image(systemName: ChoiceLook.checkSymbol)
        .font(Tokens.Typography.annotationBold)
        .foregroundStyle(Palette.onTile)
        .frame(width: ChoiceLook.mark, height: ChoiceLook.mark)
        .background(Palette.info, in: Circle())
        .accessibilityHidden(true)
    } else {
      Circle()
        .strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.regular)
        .frame(width: ChoiceLook.mark, height: ChoiceLook.mark)
        .accessibilityHidden(true)
    }
  }
}

/// `ChoiceSheet`'s constants (a generic type cannot keep static stored properties).
enum ChoiceLook {
  /// Lists with more options than this get a search field.
  static let searchFrom = 12
  /// Tallest the popover gets before its list scrolls, in points (the iPad's and the Mac's).
  static let popoverHeight: CGFloat = 560
  /// Side of a row's ring, in points.
  static let mark: CGFloat = 20
  /// Symbols of the chosen ring's check and of the search field.
  static let checkSymbol = "checkmark"
  static let searchSymbol = "magnifyingglass"
  /// The field's own prompt: none, as the wrapping prompt is drawn under it (without one the
  /// field would draw its label there too).
  static let noPrompt = ""
}

/// Presents a `ChoiceSheet` (p-nomenus): a bottom sheet on the iPhone (a compact width), a popover
/// from the view it is attached to on the iPad and the Mac. A choice closes it.
struct ChoicePresenter<ID: Hashable>: ViewModifier {
  @Binding var isPresented: Bool
  let title: LocalizedStringResource
  let groups: [ChoiceGroup<ID>]
  let selected: ID?
  let choose: @MainActor (ID) -> Void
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
        choices(popover: false)
          #if os(iOS)
          .presentationDetents([.medium, .large])
          #endif
          .presentationBackground(Palette.surface)
      }
      .popover(isPresented: sheet ? .constant(false) : $isPresented) {
        choices(popover: true)
          .presentationCompactAdaptation(.popover)
      }
  }

  private func choices(popover: Bool) -> some View {
    ChoiceSheet(title: title, groups: groups, selected: selected, popover: popover) {
      isPresented = false
    } choose: { id in
      isPresented = false
      choose(id)
    }
  }
}

public extension View {
  /// Opens the apps' list of choices from this view (its chip) while `isPresented`: a bottom sheet
  /// on the iPhone, a popover on the iPad and the Mac (`ChoiceSheet`). `choose` gets the option
  /// picked, after the list closes.
  func choiceSheet<ID: Hashable>(
    isPresented: Binding<Bool>, title: LocalizedStringResource, groups: [ChoiceGroup<ID>], selected: ID?,
    choose: @escaping @MainActor (ID) -> Void
  ) -> some View {
    modifier(ChoicePresenter(isPresented: isPresented, title: title, groups: groups, selected: selected,
      choose: choose))
  }
}
