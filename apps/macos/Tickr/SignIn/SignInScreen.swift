import Network
import SwiftUI
import TickrDesign
import TickrKit

/// Sizes of the sign-in screens (mockup v174, boards MacSignIn, IOSSignIn and IPadSignIn).
enum SignInLayout {
  /// The Mac's and iPad's brand column.
  static let brandColumn: CGFloat = 400
  /// The form's width beside it.
  static let formWidth: CGFloat = 380
  /// The form's distance from the window's top beside the brand column.
  static let formTop: CGFloat = 56
  /// One code cell's height (the metric tiles of the code steps).
  static let codeCell: CGFloat = 52
  /// The least size of a tickr.bot page's sheet on the Mac (`SiteSheet`), wide enough for the
  /// site's narrow layout.
  static let siteWidth: CGFloat = 520
  static let siteHeight: CGFloat = 640
  /// The least height of a field, a button and a footer row: the Mac's icon button; the iPhone's
  /// and iPad's touch target (Apple HIG: 44 pt, on iPad too).
  #if os(macOS)
  static let control: CGFloat = Tokens.Size.iconButton
  #else
  static let control: CGFloat = Tokens.Size.touchTarget
  #endif
}

/// The sign-in with the owner's tickr.bot account, shown while this device has no sign-in with
/// the bot (`SignInState`). One screen for the three devices, laid out as each one's board: the
/// iPhone's single column with the wordmark over the title; the Mac's and iPad's two columns,
/// the wordmark alone in the left panel and the form on the right (mockup v191, boards MacSignIn,
/// IPadSignIn). The status pill says whether this device has a network path to api.tickr.bot.
/// `markShown` hides the wordmark while the launch's opening flies its own there; `markMoved`
/// reports where it is (global coordinates).
public struct SignInScreen: View {
  @State private var model: SignInModel
  @State private var online = true
  /// The bottom of two empty views behind the screen, one keeping to the keyboard's region and
  /// one reaching under it (`keyboardProbes`).
  @State private var kept = ProbeEdge()
  @State private var underKeyboard = ProbeEdge()
  /// The height the screen gives the step and the status line under it (`OverStatus`).
  @State private var room: CGFloat = .zero
  let markShown: Bool
  let markMoved: (CGPoint) -> Void

  public init(
    device: SignInDevice, ended: SignInEnd?, markShown: Bool = true, markMoved: @escaping (CGPoint) -> Void = { _ in }
  ) {
    _model = State(initialValue: SignInModel(device: device, ended: ended))
    self.markShown = markShown
    self.markMoved = markMoved
  }

  /// The height of the wordmark the launch's opening lands on, for `device`.
  public static func markHeight(on device: SignInDevice) -> CGFloat {
    device == .iPhone ? Tokens.Size.wordmark : Tokens.Size.wordmarkLaunch
  }

  public var body: some View {
    Group {
      if model.device == .iPhone {
        column
      } else {
        columns
      }
    }
    .background(background)
    .background { keyboardProbes }
    .keepsContentOffline()
    // Once per screen, outside the step's identity (`SignInStep`), which swaps the card whole.
    .task { await model.readMethods() }
    .sheet(item: $model.opened) { link in SiteSheet(link: link) }
    .environment(model)
    .task {
      for await path in NWPathMonitor() {
        online = path.status == .satisfied
      }
    }
  }

  /// Two empty views behind the screen that read their bottom edge and bottom inset, one keeping
  /// to the keyboard's region and one reaching under it (`keyboardUp`). The reader stands inside
  /// `ignoresSafeArea`, so it sees the view that reaches under the keyboard, not the frame the
  /// modifier reports to its parent. The Mac has no on-screen keyboard: both stay zero there.
  @ViewBuilder private var keyboardProbes: some View {
    #if os(iOS)
    Color.clear
      .onGeometryChange(for: ProbeEdge.self) { ProbeEdge($0) } action: { kept = $0 }
    Color.clear
      .onGeometryChange(for: ProbeEdge.self) { ProbeEdge($0) } action: { underKeyboard = $0 }
      .ignoresSafeArea(.keyboard)
    #endif
  }

  /// A probe's bottom edge (global coordinates) and bottom safe-area inset.
  struct ProbeEdge: Equatable {
    var bottom: CGFloat = .zero
    var inset: CGFloat = .zero

    init() {}

    init(_ proxy: GeometryProxy) {
      bottom = proxy.frame(in: .global).maxY
      inset = proxy.safeAreaInsets.bottom
    }
  }

  /// The screen's background: on iPhone and iPad also under the status bar and the home
  /// indicator. On the Mac it stays inside the content area under the title bar, as every screen's
  /// root does: the window's least size is worked out from that area (`WindowFit.room`).
  @ViewBuilder private var background: some View {
    #if os(macOS)
    Palette.background
    #else
    Palette.background.ignoresSafeArea()
    #endif
  }

  // MARK: Layouts

  private var column: some View {
    ScrollViewReader { reader in
      ScrollView {
        VStack(alignment: .leading, spacing: Tokens.Space.l) {
          if model.step != .twoStep {
            mark(height: Self.markHeight(on: .iPhone))
          }
          SignInStep()
        }
        .padding(.horizontal, Tokens.Space.l)
        .padding(.vertical, Tokens.Space.xl)
        .modifier(overStatus)
      }
      .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
      .scrollEdgeHints()
      // When the keyboard rises, the field with the cursor goes to the top of what is left, so the
      // rows under it (Sign In, "Can't sign in?", "Forgot password?") stand above the
      // keyboard as far as they fit, and the field itself always stays in view. Only on rising:
      // an interactive dismissal is left alone.
      .onChange(of: keyboardUp) { _, up in
        guard up, let field = model.focusedField else { return }
        withAnimation(Tokens.Motion.standard) { reader.scrollTo(field, anchor: .top) }
      }
      .scrollDismissesKeyboard(.interactively)
    }
  }

  private var columns: some View {
    HStack(spacing: .zero) {
      mark(height: Self.markHeight(on: model.device))
        .frame(width: SignInLayout.brandColumn)
        .frame(maxHeight: .infinity)
        .background(Palette.surface)
        .overlay(alignment: .trailing) { Rectangle().fill(Palette.separator).frame(width: Tokens.Stroke.thin) }
      ScrollView {
        SignInStep()
          .frame(maxWidth: SignInLayout.formWidth)
          .padding(.top, SignInLayout.formTop)
          .padding(.horizontal, Tokens.Space.l)
          .frame(maxWidth: .infinity)
          .modifier(overStatus)
      }
      .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
      .scrollEdgeHints()
      // Up to the window's top edge, as the brand column beside it: on the Mac no strip of the
      // title bar's own colour stands over the form.
      .background(Palette.background)
    }
  }

  // MARK: Pieces

  private func mark(height: CGFloat) -> some View {
    Wordmark(height: height)
      .accessibilityAddTraits(.isHeader)
      .opacity(markShown ? 1 : 0)
      .onGeometryChange(for: CGPoint.self) { proxy in
        let frame = proxy.frame(in: .global)
        return CGPoint(x: frame.midX, y: frame.midY)
      } action: { centre in
        if !markShown { markMoved(centre) }
      }
  }

  /// The on-screen keyboard is up: the view keeping to its region ends higher, or has a larger
  /// bottom inset, than the one reaching under it (which of the two the keyboard changes depends
  /// on whether the screen above is shortened or only inset). A hardware keyboard takes no room,
  /// so it leaves the strip on.
  private var keyboardUp: Bool {
    underKeyboard.bottom > kept.bottom || kept.inset > underKeyboard.inset
  }

  private var overStatus: OverStatus<some View> {
    OverStatus(room: room, status: keyboardUp ? nil : statusPill)
  }

  private var statusPill: some View {
    let state = String(localized: online ? L10n.SignIn.online : L10n.SignIn.offline)
    return StatusPill(keepingCase: Text(L10n.SignIn.status(BotAddress.url.host() ?? "", state)),
      tone: online ? .profit : .warning)
      .frame(maxWidth: .infinity)
  }
}

/// The step over the line that says whether the service answers: at the foot of the screen, and
/// under the step where that is taller than the screen, so it never lies over the cards.
private struct OverStatus<Status: View>: ViewModifier {
  /// The height the screen gives the step and the line.
  let room: CGFloat
  /// Nil while the keyboard stands there.
  let status: Status?

  func body(content: Content) -> some View {
    VStack(spacing: .zero) {
      content
      Spacer(minLength: .zero)
      status.padding(.bottom, Tokens.Space.l)
    }
    .frame(minHeight: room, alignment: .top)
  }
}

/// The title and line over a step.
struct SignInHeading: View {
  /// Accessibility id of the title (the UI tests find the sign-in by it).
  static let titleID = "sign-in-title"
  let title: Text
  let line: Text

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      title
        .font(Tokens.Typography.title)
        .foregroundStyle(Palette.textPrimary)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(Self.titleID)
      line
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textSecondary)
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  /// The heading of a step without a back capsule: the sign-in, or finishing the setup.
  static func ofStep(_ step: SignInModel.Step) -> SignInHeading {
    step == .finish
      ? SignInHeading(title: Text(L10n.SignIn.finishTitle), line: Text(L10n.SignIn.finishLine))
      : SignInHeading(title: Text(L10n.SignIn.title), line: Text(L10n.SignIn.line))
  }
}

/// A step under the sign-in: our back capsule (never the system's), then the step's title and line.
struct SignInStepHeading: View {
  @Environment(SignInModel.self) private var model

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.l) {
      Button { model.back() } label: {
        BackCapsule(L10n.SignIn.backSignIn)
      }
      .buttonStyle(.backCapsule)
      .keyboardShortcut(.cancelAction)
      SignInHeading(title: Text(L10n.SignIn.twoTitle), line: Text(L10n.SignIn.twoPrompt(model.address)))
    }
  }
}

/// A step's heading, banner and card, swapped as one: the new step fades in where the old one
/// was, so a card never slides over the next step's heading while the layout moves.
struct SignInStep: View {
  @Environment(SignInModel.self) private var model

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.l) {
      if model.step != .twoStep {
        SignInHeading.ofStep(model.step)
      } else {
        SignInStepHeading()
      }
      SignInForm()
    }
    .id(model.step)
    .transition(.asymmetric(insertion: .opacity, removal: .identity))
    .animation(Tokens.Motion.standard, value: model.step)
  }
}

/// The banner of the last problem, if any, then the step's card, and under the first step's what the
/// app offers without an account.
struct SignInForm: View {
  @Environment(SignInModel.self) private var model
  @Environment(\.withoutAccount) private var withoutAccount

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.l) {
      if let problem = model.problem {
        WarningBanner(problem.title(on: model.device), detail: problem.detail(on: model.device), systemImage: problem.symbol,
          tone: problem.tone)
          .transition(.opacity)
      }
      SignInCard()
      if model.step == .main, let withoutAccount { GuestCard(offers: withoutAccount) }
    }
    .animation(Tokens.Motion.quick, value: model.problem)
  }
}

#Preview {
  SignInScreen(device: .iPhone, ended: .revoked)
}
