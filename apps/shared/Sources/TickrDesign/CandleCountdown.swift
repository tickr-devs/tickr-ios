import SwiftUI

/// The time left until the forming candle closes ("0:42", "4:05"), on a plate under the last
/// price's tag, as a broker's chart shows it. It ticks each second in its own small view so
/// nothing else of the chart redraws with it; "0:00" once the time has passed. The candle's end
/// is on the bot's clock, so the device's time is moved by `botClockOffset` (the app model's
/// measured difference) before counting.
public struct CandleCountdown: View {
  let closesAt: Date
  let botClockOffset: TimeInterval
  let fill: Color
  let width: CGFloat

  /// `fill` is the colour of the last price's tag; `width` is the value axis's width.
  public init(closesAt: Date, botClockOffset: TimeInterval, fill: Color, width: CGFloat) {
    self.closesAt = closesAt
    self.botClockOffset = botClockOffset
    self.fill = fill
    self.width = width
  }

  public var body: some View {
    let ticks = Self.tickStart(closesAt: closesAt, botClockOffset: botClockOffset, now: .now)
    TimelineView(.periodic(from: ticks, by: Tokens.Motion.clockTickSeconds)) { context in
      Text(verbatim: Self.text(closesAt: closesAt, now: context.date, botClockOffset: botClockOffset))
        .font(Tokens.Typography.annotation)
        .monospacedDigit()
        .foregroundStyle(Palette.surface)
        .padding(.horizontal, Tokens.Space.xxs)
        .frame(width: width, alignment: .leading)
        .background(fill.opacity(Tokens.Opacity.overlay), in: RoundedRectangle(cornerRadius: Tokens.Radius.small))
    }
  }

  /// Where the ticks start on this device's clock: a whole number of seconds before the close
  /// (moved off the bot's clock), at or before `now`, so every tick lands where the shown second
  /// changes and the plate never lags; a schedule starting in the future would not tick before.
  public static func tickStart(closesAt: Date, botClockOffset: TimeInterval, now: Date) -> Date {
    let close = closesAt.addingTimeInterval(-botClockOffset)
    let lead = max(close.timeIntervalSince(now), .zero).rounded(.up)
    return close.addingTimeInterval(-lead)
  }

  /// "m:ss" left from the device's `now`, moved to the bot's clock, until `closesAt`.
  public static func text(closesAt: Date, now: Date, botClockOffset: TimeInterval) -> String {
    text(closesAt.timeIntervalSince(now.addingTimeInterval(botClockOffset)))
  }

  /// "m:ss" of `seconds`, rounded up so the last second reads 0:01, never below 0:00.
  public static func text(_ seconds: TimeInterval) -> String {
    let whole = max(Int(seconds.rounded(.up)), .zero)
    return Duration.seconds(whole).formatted(.time(pattern: .minuteSecond))
  }
}
