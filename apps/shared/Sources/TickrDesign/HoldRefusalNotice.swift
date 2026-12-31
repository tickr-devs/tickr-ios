import SwiftUI
import TickrKit

/// The notice after a hold held to its end sent nothing, or after a press a small card did not count
/// (button library, board HoldRefuse):
/// bottom centre where the window's other notices are, a warning glyph and an amber edge, the
/// reason in a line, read out by VoiceOver, gone after `Tokens.Hold.refuseNoticeSeconds` or a tap.
/// The windows place it; it shows the latest refusal of `Container.holdRefusals`.
public struct HoldRefusalNotice: View {
  @State private var refusals = Container.shared.holdRefusals()
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// The finger on the screen's notices (iPhone and iPad); nil on the Mac, where a click on the
  /// notice dismisses it.
  private let touch: Binding<NoticeTouch>?

  public init(_ touch: Binding<NoticeTouch>? = nil) { self.touch = touch }

  public var body: some View {
    ZStack {
      if let refusal = refusals.shown {
        face(refusal)
          .id(refusal.id)
          .transition(.moving(from: .bottom, reduceMotion: reduceMotion))
          .task(id: NoticeTimer(notice: refusal.id.uuidString, touching: touches(refusal))) {
            guard !touches(refusal) else { return }
            try? await Task.sleep(for: .seconds(Tokens.Hold.refuseNoticeSeconds))
            if !Task.isCancelled { refusals.dismiss(refusal) }
          }
      }
    }
    .animation(Tokens.Motion.standard, value: refusals.shown)
    // VoiceOver reads a new refusal out, wherever the focus is.
    .onChange(of: refusals.shown) { _, new in
      if let new { AccessibilityNotification.Announcement(String(localized: ButtonText.refused(new.cause))).post() }
    }
  }

  private func touches(_ refusal: HoldRefusal) -> Bool {
    touch?.wrappedValue.held == refusal.id.uuidString
  }

  private func face(_ refusal: HoldRefusal) -> some View {
    HStack(spacing: Tokens.Space.s) {
      Image(systemName: Symbols.failure)
        .foregroundStyle(Palette.warningText)
        .accessibilityHidden(true)
      Text(ButtonText.refused(refusal.cause))
        .font(Tokens.Typography.subheadlineStrong)
        .foregroundStyle(Palette.textPrimary)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, Tokens.Space.l)
    .padding(.vertical, Tokens.Space.m)
    .glassEffect(.regular, in: .notice)
    .overlay(RoundedRectangle.notice.strokeBorder(Palette.warning.opacity(Tokens.Opacity.border), lineWidth: Tokens.Stroke.thin))
    .floatingNotice(touch, id: refusal.id.uuidString)
    .padding(.horizontal, Tokens.Space.xl)
    .onTapGesture { refusals.dismiss(refusal) }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isButton)
    .accessibilityAction { refusals.dismiss(refusal) }
  }
}

extension EnvironmentValues {
  /// Where the screen's commands go now: true while they go to the demo day (its switch on, or
  /// the tour running), false while they go to the bot. Set at the root of every scene that
  /// shows hold cards; a hold card lets go when it changes. Unset (nil), a hold card never acts:
  /// there is no default destination.
  @Entry public var commandsOnDemo: Bool?
}
