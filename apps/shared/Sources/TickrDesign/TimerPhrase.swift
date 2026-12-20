import SwiftUI

/// A word and a running timer read as one phrase ("in 0:09"): the gap between them grows with the
/// text size, as a space would. A fixed gap read as no space at all beside accessibility-size
/// digits ("in0:09").
public struct TimerPhrase: View {
  private let lead: LocalizedStringResource
  private let interval: ClosedRange<Date>
  @ScaledMetric(relativeTo: .body) private var gap = Tokens.Space.xs

  public init(_ lead: LocalizedStringResource, timerInterval interval: ClosedRange<Date>) {
    self.lead = lead
    self.interval = interval
  }

  public var body: some View {
    HStack(spacing: gap) {
      Text(lead)
      Text(timerInterval: interval).monospacedDigit()
    }
  }
}
