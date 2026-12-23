import SwiftUI
import TickrKit

// MARK: - the bot's commands

/// A bot command that acts on a press (`ActionCard` is the held one with a line under it), on the
/// shared `ButtonFace`: `secondary` (pause, resume, cancel orders) with a tile in its tone,
/// `destructive` (close, stop, sign out) with a red one, `primary` (the one main action) solid in the
/// accent. Its second line is an optional short detail, why it is off (`commandOff`) or why its last
/// press was not carried out (`FollowedCard`).
///
/// Give it a `Label` (title and SF Symbol). A title never truncates: it wraps onto more lines.
public struct CommandButtonStyle: ButtonStyle {
  public enum Tier: Sendable, Hashable {
    case secondary(Tone), destructive, primary
  }

  /// `regular` fills its place in a card, a sheet or a panel; `small` hugs its title in a card's
  /// header.
  public enum Size: Sendable, Hashable, CaseIterable {
    case regular, small
  }

  let tier: Tier
  let size: Size
  let detail: Text?

  /// - Parameters:
  ///   - detail: a few words under the title (after it in a small button), as the number of
  ///     positions Close all closes.
  public init(_ tier: Tier, size: Size = .regular, detail: Text? = nil) {
    self.tier = tier
    self.size = size
    self.detail = detail
  }

  public func makeBody(configuration: Configuration) -> some View {
    CommandButtonBody(configuration: configuration, tier: tier, size: size, detail: detail)
  }
}

public extension ButtonStyle where Self == CommandButtonStyle {
  /// `.buttonStyle(.command(.destructive))`, `.buttonStyle(.command(.secondary(.warning)))`.
  static func command(
    _ tier: CommandButtonStyle.Tier, size: CommandButtonStyle.Size = .regular, detail: Text? = nil
  ) -> CommandButtonStyle {
    CommandButtonStyle(tier, size: size, detail: detail)
  }
}

private struct CommandButtonBody: View {
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.commandInFlight) private var inFlight
  @Environment(\.commandNote) private var note
  @Environment(\.commandRest) private var rest
  let configuration: ButtonStyleConfiguration
  let tier: CommandButtonStyle.Tier
  let size: CommandButtonStyle.Size
  let detail: Text?

  var body: some View {
    let small = size == .small
    // In flight a command is off but drawn as on: the spinner in it says why nothing answers.
    let enabled = isEnabled || inFlight != nil
    configuration.label
      .labelStyle(ButtonLabelStyle(look: look, tone: refused ? .warning : tone, small: small, enabled: enabled,
        inFlight: inFlight, line: line))
      .font(small ? Tokens.Typography.buttonCompact : Tokens.Buttons.title)
      .modifier(ButtonFace(look: look, pressed: configuration.isPressed, enabled: enabled,
        answers: inFlight == nil, small: small, fills: !small))
      .inFlightBehaviour(inFlight)
  }

  private var refused: Bool { size == .regular && inFlight == nil && note != nil }

  private var line: ButtonLine? {
    guard inFlight == nil else { return nil }
    if size == .regular {
      if let note { return .refused(Text(verbatim: note)) }
      if !isEnabled, let rest { return .plain(Text(rest.text)) }
    }
    return detail.map { .plain($0) }
  }

  private var tone: Tone {
    switch tier {
    case .secondary(let tone): tone
    case .destructive: .loss
    case .primary: .accent
    }
  }

  private var look: ButtonLook {
    tier == .primary ? .solid(fill: Palette.accentFill, ink: Palette.onAccent) : .glass(tone)
  }
}

// MARK: - rows of commands

/// Commands side by side in equal columns, as many as fit: up to `columns` when every title fits
/// on one line in its column, fewer otherwise, down to one under another (where a long title
/// wraps). Each row's commands share one height, and a short last row shares the full width.
public struct CommandColumns: Layout {
  let columns: Int
  let spacing: CGFloat

  public init(columns: Int, spacing: CGFloat = Tokens.Space.s) {
    self.columns = columns
    self.spacing = spacing
  }

  /// How many columns fit in `width`, given the widest command's one-line width.
  public static func fitting(_ columns: Int, widest: CGFloat, count: Int, in width: CGFloat, spacing: CGFloat) -> Int {
    var fit = max(min(columns, count), 1)
    while fit > 1 && CGFloat(fit) * widest + CGFloat(fit - 1) * spacing > width {
      fit -= 1
    }
    return fit
  }

  public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    guard !subviews.isEmpty else { return .zero }
    let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
    let count = max(min(columns, subviews.count), 1)
    let width = proposal.width ?? (CGFloat(count) * widest + CGFloat(count - 1) * spacing)
    let rows = layoutRows(width: width, subviews: subviews)
    let height = rows.reduce(0) { $0 + $1.height } + CGFloat(max(rows.count - 1, 0)) * spacing
    return CGSize(width: width, height: height)
  }

  public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var y = bounds.minY
    for row in layoutRows(width: bounds.width, subviews: subviews) {
      var x = bounds.minX
      for index in row.indices {
        subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: row.cellWidth,
          height: row.height))
        x += row.cellWidth + spacing
      }
      y += row.height + spacing
    }
  }

  private struct Row {
    let indices: Range<Int>
    let cellWidth: CGFloat
    let height: CGFloat
  }

  private func layoutRows(width: CGFloat, subviews: Subviews) -> [Row] {
    let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
    let fit = Self.fitting(columns, widest: widest, count: subviews.count, in: width, spacing: spacing)
    return stride(from: 0, to: subviews.count, by: fit).map { start in
      let indices = start..<min(start + fit, subviews.count)
      let cellWidth = max((width - CGFloat(indices.count - 1) * spacing) / CGFloat(indices.count), 0)
      let height = indices.map { subviews[$0].sizeThatFits(ProposedViewSize(width: cellWidth, height: nil)).height }
        .max() ?? 0
      return Row(indices: indices, cellWidth: cellWidth, height: height)
    }
  }
}
