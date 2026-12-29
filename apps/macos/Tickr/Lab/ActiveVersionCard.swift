import SwiftUI
import TickrDesign
import TickrKit

/// "Which version trades" (MacLab board, mockup v159): the active version's name with the Active
/// badge, the shown day's result big with its trades under it and the day's curve beside it, then
/// the version's latest replay over past days when the Lab has one. On a card edged in the accent.
/// A recorded day's is "Traded that day": the versions its own trades name, without the badge and
/// the replay, which are about the version of now.
struct ActiveVersionCard: View {
  @Environment(AppModel.self) private var model

  /// Size of the day's curve, in points (the board's 140 × 40).
  static let curveWidth: CGFloat = 140
  static let curveHeight: CGFloat = 40

  private var name: String { model.status?.strategy.name ?? model.settings?.activeStrategy ?? Format.missing }

  var body: some View {
    Card(model.isLive ? L10n.Lab.active : L10n.Lab.tradedThatDay, tint: Palette.accent) {
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        if model.isLive {
          HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
            title(name, model.status?.strategy.version)
            Badge(L10n.Lab.tagActive, tone: .accent)
            Spacer(minLength: 0)
          }
        } else {
          ForEach(model.dayDocument?.strategies ?? [], id: \.self) { title($0.name, $0.version) }
        }
        // The curve beside the result, or under it where the card is too narrow for both: the
        // figure is never broken over lines.
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .bottom, spacing: Tokens.Space.l) {
            result
            curve
          }
          VStack(alignment: .leading, spacing: Tokens.Space.s) {
            result
            curve
          }
        }
        if model.isLive, let test = LabFigures.activeTest(model.labReplay) {
          Divider()
          HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
            Text(L10n.Lab.testedOn(test.sessions))
              .font(Tokens.Typography.callout)
              .foregroundStyle(Palette.textTertiary)
              .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Tokens.Space.s)
            MoneyText(value: test.botTotalUsd.value, font: Tokens.Typography.calloutMono.bold())
          }
          .accessibilityElement(children: .combine)
        }
      }
    }
  }

  private func title(_ name: String, _ version: String?) -> some View {
    Text(verbatim: LabFigures.versionTitle(name, version))
      .font(Tokens.Typography.quote)
      .foregroundStyle(Palette.textPrimary)
      .fixedSize(horizontal: false, vertical: true)
  }

  /// The day's result over what it counts.
  private var result: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      Group {
        if let total = model.shownDayTotal {
          MoneyText(value: total, font: Tokens.Typography.hero)
            .contentTransition(.numericText())
        } else {
          // An open position has no current price yet: "—", never the closed trades alone.
          Text(verbatim: Format.missing)
            .font(Tokens.Typography.hero)
            .foregroundStyle(Palette.textQuaternary)
        }
      }
      .fixedSize()
      PartsText(verbatim: summary)
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
        // It wraps beside the curve, so only the figure decides whether both fit.
        .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
    }
  }

  /// Nothing without a closed trade: the line would be flat and say nothing.
  @ViewBuilder private var curve: some View {
    let values = model.cumulativeResults
    if values.count > 1 {
      DrawnSparkline(values: values, color: model.shownDayTotal.map(Palette.result) ?? Palette.textQuaternary)
        .frame(width: Self.curveWidth, height: Self.curveHeight)
        .accessibilityHidden(true)
    }
  }

  private var summary: String {
    let day = model.isLive ? String(localized: L10n.Common.today) : DayText.day(model.shownDay)
    guard model.dayKnown else { return day }
    return Self.summary(
      closed: L10n.Lab.daySummary(day, model.shownTradeCount, model.shownWins, model.shownLosses),
      open: model.isLive ? model.positionSymbols.count : nil, beforeFees: model.shownResultBeforeFees)
  }

  /// "Today · 3 closed, 2 won, 1 lost · 1 open": the result counts the open positions too. Or a
  /// recorded day's "Nov 13 · 3 closed, …", which has none (`open` nil). Then "before broker fees"
  /// while the result does not count them yet.
  static func summary(closed: LocalizedStringResource, open: Int?, beforeFees: Bool) -> String {
    var parts = [closed]
    if let open { parts.append(L10n.Overview.openCount(open)) }
    if beforeFees { parts.append(L10n.Overview.beforeFees) }
    return parts.map { String(localized: $0) }.joined(separator: Format.itemSeparator)
  }
}

/// A card title's "i" (the boards' `.info`): a click opens what the card counts or how it runs in
/// a popover; its tooltip names it.
struct LabInfoButton: View {
  let label: LocalizedStringResource
  let texts: [LocalizedStringResource]
  @State private var open = false

  var body: some View {
    Button { open = true } label: {
      Image(systemName: InfoCaption.infoSymbol)
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
        .frame(minWidth: Tokens.Size.headerLink, minHeight: Tokens.Size.headerLink)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .linkPointer()
    .tip(Text(label))
    .accessibilityLabel(Text(label))
    .popover(isPresented: $open, arrowEdge: .bottom) {
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        CardLabel(label)
        ForEach(texts.indices, id: \.self) { index in
          Text(texts[index])
            .font(Tokens.Typography.callout)
            .foregroundStyle(Palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .padding(Tokens.Space.l)
      .frame(idealWidth: Tokens.Size.popover, maxWidth: Tokens.Size.popover, alignment: .leading)
      .background(Palette.surface)
    }
  }
}
