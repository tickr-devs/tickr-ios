import SwiftUI
import TickrKit

/// The shown day's control on an iPhone screen (board PCalHome): the header's calendar button, or
/// any other face the app draws (`face`, told whether it opens). A tap opens the trading day
/// calendar in a sheet (`TradingDayPicker`, p-daypick); a pick closes it. A sideways swipe on the
/// page still steps the day (`daySwipe`). With nowhere to go (the demo day, or today with no other
/// recorded day) the face is shown dimmed, never a button that does nothing. The app passes the
/// day's texts and what each step does.
public struct DaySwitch<Face: View>: View {
  /// The day in full, for VoiceOver ("Mon Nov 16 · today").
  let day: String
  /// Another day than the live one is shown: the way back to today leads somewhere.
  let away: Bool
  let steps: DayArrows
  /// What the calendar shows (`TradingDayPicker`): the recorded days, today, the shown day and the
  /// next session's day; `pick` shows a day (nil: today, live).
  let days: [DaySummary]
  let today: WireDate
  let shown: WireDate
  let next: WireDate?
  /// The control's face; its argument says whether a tap opens the calendar.
  let face: (Bool) -> Face
  let pick: @MainActor (WireDate?) -> Void
  /// The calendar is open.
  @Binding var open: Bool
  @State private var places = Container.shared.openPlaces()

  public init(
    day: String, away: Bool, steps: DayArrows, days: [DaySummary], today: WireDate,
    shown: WireDate, next: WireDate?, open: Binding<Bool>, @ViewBuilder face: @escaping (_ opens: Bool) -> Face,
    pick: @escaping @MainActor (WireDate?) -> Void
  ) {
    self.day = day
    self.away = away
    self.steps = steps
    self.days = days
    self.today = today
    self.shown = shown
    self.next = next
    _open = open
    self.face = face
    self.pick = pick
  }

  /// Somewhere to go from the shown day: an older or newer day, or back to today.
  private var opens: Bool { steps.visible || away }

  public var body: some View {
    if opens {
      Button { open = true } label: { face(true) }
      .buttonStyle(.plain)
      .accessibilityLabel(Text(DayWords.label(day)))
      .sheet(isPresented: $open) {
        let shown = $open
        CardSheet(title: DayWords.title, subtitle: nil, close: { shown.wrappedValue = false }, rows: { picker })
          .onAppear { places.calendarIs(up: true, in: .phone) }
          .onDisappear { places.calendarIs(up: false, in: .phone) }
      }
    } else {
      face(false)
        .accessibilityLabel(Text(DayWords.label(day)))
    }
  }

  /// The trading day calendar (p-daypick); a pick closes the sheet.
  private var picker: some View {
    TradingDayPicker(days: days, today: today, shown: shown, next: next,
      marked: places.calendarDay, mark: { places.markCalendar($0) }, pick: { picked in
        open = false
        pick(picked)
      })
  }
}

/// A day capsule button (the board's `.daycap`, the Chart tab's day): the chip fill under a strong
/// outline, the label in `Typography.button`, pressed in while held; `Size.dayButton` tall, a
/// `touchTarget`. On a `Menu`, with `.menuStyle(.button)`.
public struct DayButtonStyle: ButtonStyle {
  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(Tokens.Typography.button)
      .foregroundStyle(Palette.textPrimary)
      .padding(.leading, Tokens.Space.m + Tokens.Space.xxs)
      .padding(.trailing, Tokens.Space.m)
      .frame(minHeight: Tokens.Size.dayButton)
      .background(Palette.chipFill, in: Capsule())
      .overlay(Capsule().strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin))
      .touchTarget()
      .scaleEffect(configuration.isPressed ? Tokens.Motion.pressScale : 1)
      .animation(Tokens.Motion.quick, value: configuration.isPressed)
  }
}

public extension View {
  /// A sideways swipe across the page changes the shown day, as on the IOS2 boards: to the right
  /// the day before (`back`), to the left the day after (`forward`), each only where `steps` leads
  /// somewhere. The page follows the finger 1:1 (and stretches less and less toward a day that
  /// does not exist); a swipe past a quarter of the page, or a fling, slides it out and the new day
  /// in, with a light tick; anything shorter springs back. Only a move mostly sideways and
  /// `Motion.daySwipeDistance` long counts, so a scroll never changes the day.
  func daySwipe(
    _ steps: DayArrows, back: @escaping @MainActor () -> Void, forward: @escaping @MainActor () -> Void
  ) -> some View {
    modifier(DaySwipe(steps: steps, back: back, forward: forward))
  }
}

/// The gesture and the page's motion of `daySwipe`.
private struct DaySwipe: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let steps: DayArrows
  let back: @MainActor () -> Void
  let forward: @MainActor () -> Void
  /// How far the page is moved sideways.
  @State private var offset: CGFloat = 0
  @State private var width: CGFloat = 0
  /// The drag in progress is a day swipe (true), a scroll (false), or not decided yet (nil).
  @State private var sideways: Bool?
  /// Counts the day changes made by a swipe, for the haptic tick.
  @State private var changes = 0

  func body(content: Content) -> some View {
    content
      .offset(x: offset)
      .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
      .simultaneousGesture(drag, including: steps.visible ? .all : .subviews)
      .sensoryFeedback(.selection, trigger: changes)
  }

  private var drag: some Gesture {
    DragGesture(minimumDistance: Tokens.Motion.daySwipeDistance)
      .onChanged { drag in
        if sideways == nil {
          sideways = abs(drag.translation.width) > abs(drag.translation.height) * Tokens.Motion.daySwipeDominance
        }
        guard sideways == true else { return }
        // From where the swipe was recognised, so the page does not jump by the start distance.
        let dx = drag.translation.width - (drag.translation.width > 0 ? 1 : -1) * Tokens.Motion.daySwipeDistance
        let open = dx > 0 ? steps.canGoBack : steps.canGoForward
        let stretch = Tokens.Motion.daySwipeStretch
        offset = open ? dx : dx * stretch / (abs(dx) + stretch)
      }
      .onEnded { drag in
        defer { sideways = nil }
        guard sideways == true else { return }
        let reach = width * Tokens.Motion.daySwipeCommitShare
        let dx = drag.translation.width
        let fling = drag.predictedEndTranslation.width
        if dx > 0, steps.canGoBack, max(dx, fling) > reach {
          change(towards: 1, step: back)
        } else if dx < 0, steps.canGoForward, min(dx, fling) < -reach {
          change(towards: -1, step: forward)
        } else {
          withAnimation(Tokens.Motion.quick) { offset = 0 }
        }
      }
  }

  /// Slides the page out towards `direction` (1 right, -1 left), changes the day, and slides the
  /// new day in from the other side. With Reduce Motion the day changes in place.
  private func change(towards direction: CGFloat, step: @escaping @MainActor () -> Void) {
    changes += 1
    guard !reduceMotion else {
      offset = 0
      step()
      return
    }
    withAnimation(Tokens.Motion.daySlide) {
      offset = direction * width
    } completion: {
      step()
      offset = -direction * width
      withAnimation(Tokens.Motion.daySlide) { offset = 0 }
    }
  }
}
