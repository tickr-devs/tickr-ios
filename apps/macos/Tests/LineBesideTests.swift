import AppKit
import Observation
import SwiftUI
import Testing
import TickrDesign
@testable import TickrScreens

/// A command's line stands beside its button only where it gets room for its words; else it goes under
/// the button, and the page is no taller than it has to be.
@MainActor
@Suite struct LineBesideTests {
  /// A command as wide as the longest sign-out in Spanish, and its height, in points.
  static let command = CGSize(width: 300, height: 44)
  static let words = "Tendrán que iniciar sesión de nuevo. Este dispositivo sigue conectado."

  private static func height(width: CGFloat) -> CGFloat {
    let row = LineBesidePlace {
      Color.clear.frame(width: command.width, height: command.height)
      Text(verbatim: words).font(Tokens.Typography.callout).fixedSize(horizontal: false, vertical: true)
    }
    return NSHostingView(rootView: row.frame(width: width)).fittingSize.height
  }

  /// Where the line stands in its row, once measured.
  @Observable final class Measured { var line: CGRect? }

  /// A command and a line shorter than `lineBesideLeast` in a row that is given no width.
  private struct Unsized: View {
    static let space = "row"
    let measured: Measured

    var body: some View {
      LineBesidePlace {
        Color.clear.frame(width: LineBesideTests.command.width, height: LineBesideTests.command.height)
        Text(verbatim: "Short").onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: {
          measured.line = $0
        }
      }
      .coordinateSpace(.named(Self.space))
      .fixedSize()
    }
  }

  @Test("In a row given no width a short line stands beside the command, inside the row")
  func noWidth() async throws {
    let measured = Measured()
    let view = NSHostingView(rootView: Unsized(measured: measured))
    let size = view.fittingSize
    #expect(size.height == Self.command.height)
    view.frame = CGRect(origin: .zero, size: size)
    view.layoutSubtreeIfNeeded()
    await Task.yield()
    let line = try #require(measured.line)
    #expect(line.width < Tokens.Buttons.lineBesideLeast)
    #expect(line.minX >= Self.command.width)
    #expect(line.maxY <= size.height)
  }

  @Test("The line goes under the command one point before it gets too narrow")
  func goesUnder() {
    let least = Self.command.width + Tokens.Space.m + Tokens.Buttons.lineBesideLeast
    #expect(LineBesidePlace.beside(command: Self.command.width, width: least))
    #expect(!LineBesidePlace.beside(command: Self.command.width, width: least - 1))
    #expect(Self.height(width: least - 1) > Self.command.height + Tokens.Buttons.lineGap)
  }

  @Test("On the unfolded iPhone's page the long command's line takes two lines at most, not a column of words")
  func noColumn() {
    // The width inside the card there.
    let page: CGFloat = 350
    let two = NSHostingView(rootView: Text(verbatim: "A\nB").font(Tokens.Typography.callout)).fittingSize.height
    #expect(Self.height(width: page) <= Self.command.height + Tokens.Buttons.lineGap + two + 1)
  }

  @Test("With room the line stands beside: the row is as tall as the command")
  func beside() {
    #expect(Self.height(width: 1_000) == Self.command.height)
  }
}
