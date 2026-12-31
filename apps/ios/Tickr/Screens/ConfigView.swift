import SwiftUI
import TickrDesign
import TickrKit

/// The bot's configuration file as it is on disk now (GET /config), read-only: whether the next
/// start would load it, whether it changed since the API loaded it, and every key with its value
/// and comment, table by table. Editing comes later, behind a backup and a restart.
struct ConfigView: View {
  /// Symbols of the file states (valid and invalid draw `Symbols.passed` and `Symbols.failed`).
  static let changedSymbol = "arrow.triangle.2.circlepath"
  static let editSymbol = "pencil"

  /// Order in which the blocks rise in (`rise(step:)`): the file's state, then its tables.
  private enum Order: Int { case file = 1, tables }

  @Environment(AppModel.self) private var model
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.titleInBarRow) private var titleInBarRow
  /// The page's width, once it is laid out.
  @State private var width: CGFloat?

  var body: some View {
    let titleWraps = ScreenBarMetrics.titleWraps(L10n.Settings.configuration, page: width, at: typeSize, inRow: titleInBarRow)
    Form {
      if titleWraps { FormTitle(L10n.Settings.configuration) }
      FormLinkMessage()
      if let config = model.config {
        Section {
          Group {
            LabeledContent {
              if config.valid {
                StatusPill(L10n.Settings.configValid, systemImage: Symbols.passed, tone: .profit)
              } else {
                StatusPill(L10n.Settings.configInvalid, systemImage: Symbols.failed, tone: .loss)
              }
            } label: {
              Text(verbatim: config.file).font(Tokens.Typography.bodyMono)
            }
            if let error = config.error {
              InfoCaption(verbatim: error, tone: .loss)
            }
            if config.changedSinceStart {
              InfoCaption(L10n.Settings.configChangedHint, systemImage: Self.changedSymbol, tone: .warning)
            }
            SettingsRow(L10n.Settings.configEdit, systemImage: Self.editSymbol, tone: .neutral) {
              Badge(L10n.Settings.notYet, tone: .highlight, planned: true)
            }
          }
          .rise(step: Order.file.rawValue)
        } footer: {
          Text(L10n.Settings.configFooter)
        }
        .listRowBackground(Palette.surface)
        ForEach(config.sections, id: \.name) { section in
          Section {
            ForEach(section.keys, id: \.key) { key in
              VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                Text(verbatim: key.key).font(Tokens.Typography.bodyMono)
                Text(verbatim: key.value)
                  .font(Tokens.Typography.captionMono)
                  .foregroundStyle(Palette.warningText)
                  .textSelection(.enabled)
                if !key.comment.isEmpty {
                  Text(verbatim: key.comment)
                    .font(Tokens.Typography.caption)
                    .foregroundStyle(Palette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                }
              }
              .accessibilityElement(children: .combine)
              .rise(step: Order.tables.rawValue)
            }
          } header: {
            Text(verbatim: section.name.isEmpty ? String(localized: L10n.Settings.configTop) : section.name)
              .font(Tokens.Typography.captionMono)
          }
          .listRowBackground(Palette.surface)
        }
      } else if let error = model.configError {
        ReadFailureNote(L10n.ReadFailed.config, detail: error, standsAlone: true)
          .listRowBackground(Palette.surface)
      } else {
        Skeleton(L10n.Common.loading) { SkeletonLines(Tokens.Loading.manyLines) }
          .listRowBackground(Palette.surface)
      }
    }
    // The tables take the skeleton's place without rising in (design-system "Loading").
    .loadsInPlace(model.config != nil || model.configError != nil)
    .formMargins()
    .scrollEdgeFades()
    // The ground and the cards of every other Settings page (`SettingsForm`), not the system form's.
    .scrollContentBackground(.hidden)
    .background(TickrBackground())
    .listSectionSpacing(Tokens.Space.m)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    .pullRefreshRing()
    .pushedScreen(L10n.Settings.configuration)
    .formBar(back: L10n.Settings.advanced, titleInContent: titleWraps)
    .task(id: model.connection.url) { await model.refreshConfig() }
    .refreshable { await model.refreshConfig() }
  }
}
