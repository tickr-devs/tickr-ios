import SwiftUI
import TickrDesign
import TickrKit

/// The step's card, built from the screens' card, rows and commands (boards PSU*SignIn, PSU*Code,
/// PSU*Finish): the ways in the service lists; the authenticator code; finishing the setup on
/// tickr.bot. Recovery opens tickr.bot in a sheet (`SiteSheet`).
struct SignInCard: View {
  @Environment(SignInModel.self) private var model
  /// The field being typed in: a tap anywhere in a field's box puts the cursor there.
  @FocusState private var typing: SignInFieldID?

  /// SF Symbols of the card's commands and fields.
  static let passkeySymbol = "person.badge.key"
  static let signInSymbol = "arrow.right"
  static let emailSymbol = "envelope"
  static let passwordSymbol = "lock"
  static let shownSymbol = "eye"
  static let hiddenSymbol = "eye.slash"
  static let siteSymbol = "safari"
  static let backupSymbol = "key"

  var body: some View {
    @Bindable var model = model
    Card(title, tone: .accent) {
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        switch model.step {
        case .main: ways
        case .twoStep: secondStep
        case .finish: finish
        }
      }
    }
    .task { await model.readMethods() }
    .sheet(item: $model.opened) { link in SiteSheet(link: link) }
    .onChange(of: typing) { _, field in
      model.focusedField = field
      // The eye's swap passes through nil on its way back to the password: only another field
      // ends the guard.
      if let field, field != .password { model.dropKeptPassword() }
    }
    #if os(iOS)
    // The model's answer to the first key after the eye is written after the field's own update,
    // so the field shows it too (a change made inside the field's setter does not reach it).
    .onChange(of: model.password) { _, typed in
      guard let kept = model.keptPassword else { return }
      if model.passwordChanged(to: typed) == .waitForKey {
        Task { model.turnEnded(after: kept) }
      }
    }
    #endif
  }

  private var title: LocalizedStringResource {
    switch model.step {
    case .main: L10n.SignIn.card
    case .twoStep: L10n.SignIn.twoCard
    case .finish: L10n.SignIn.backupCard
    }
  }

  // MARK: Steps

  @ViewBuilder private var ways: some View {
    @Bindable var model = model
    if model.noWayIn {
      Text(L10n.SignIn.noWays)
        .font(Tokens.Typography.body)
        .foregroundStyle(Palette.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    if model.methods.passkey {
      command(L10n.SignIn.passkey, symbol: Self.passkeySymbol, tier: .primary, action: .passkey) {
        await model.signInWithPasskey()
      }
      .disabled(!model.canUsePasskey)
    }
    if model.methods.passkey && model.methods.password {
      OrDivider()
    }
    if model.methods.password {
      SignInField(symbol: Self.emailSymbol, tone: .info, field: .email, typing: $typing) {
        TextField(text: $model.email) { Text(L10n.SignIn.email) }
          .signInEmail()
          .focused($typing, equals: .email)
      }
      SignInField(symbol: Self.passwordSymbol, tone: .highlight, field: .password, typing: $typing) {
        Group {
          if model.showsPassword {
            TextField(text: $model.password) { Text(L10n.SignIn.password) }
          } else {
            SecureField(text: $model.password) { Text(L10n.SignIn.password) }
          }
        }
        .textContentType(.password)
        .focused($typing, equals: .password)
        .onSubmit { Task { await model.signInWithPassword() } }
        Button { showOrHidePassword() } label: {
          Image(systemName: model.showsPassword ? Self.hiddenSymbol : Self.shownSymbol)
            .foregroundStyle(Palette.textTertiary)
            .frame(minWidth: SignInLayout.control, minHeight: SignInLayout.control)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(model.showsPassword ? L10n.SignIn.hidePassword : L10n.SignIn.showPassword))
      }
      command(L10n.SignIn.signIn, symbol: Self.signInSymbol, tier: .secondary(.accent), action: .password) {
        await model.signInWithPassword()
      }
      .disabled(!model.canSignIn)
    }
    if model.methods.help || (model.methods.password && model.methods.passwordReset) {
      footer {
        if model.methods.help {
          CardFooterLink(L10n.SignIn.cantSignIn) { model.open(.help) }
            .footerLinkInline()
        }
        if model.methods.password && model.methods.passwordReset {
          CardFooterLink(L10n.SignIn.forgot) { model.open(.forgot) }
        }
      }
    }
  }

  @ViewBuilder private var secondStep: some View {
    @Bindable var model = model
    CodeCells(code: $model.code, typing: $typing) { Task { await model.verify() } }
    command(L10n.SignIn.verify, symbol: Self.signInSymbol, tier: .primary, action: .verify) {
      await model.verify()
    }
    .disabled(!model.canVerify)
    if model.methods.passkey || model.methods.accountRecovery {
      footer {
        if model.methods.passkey {
          CardFooterLink(L10n.SignIn.usePasskey) { Task { await model.usePasskeyInstead() } }
            .disabled(!model.canUsePasskey)
            .footerLinkInline()
        }
        if model.methods.accountRecovery {
          CardFooterLink(L10n.SignIn.noAuthenticator) { model.open(.recover) }
        }
      }
    }
  }

  @ViewBuilder private var finish: some View {
    WarningBanner(L10n.SignIn.finishSteps, detail: L10n.SignIn.finishWhy, systemImage: Self.backupSymbol,
      tone: .warning)
    Button { model.open(.setup) } label: {
      Label { Text(L10n.SignIn.openSite) } icon: { Image(systemName: Self.siteSymbol) }
        .frame(maxWidth: .infinity, minHeight: SignInLayout.control)
    }
    .buttonStyle(.command(.primary))
    Button { model.back() } label: {
      Text(L10n.SignIn.otherAccount)
        .frame(maxWidth: .infinity, minHeight: SignInLayout.control)
    }
    .buttonStyle(.command(.secondary(.accent)))
  }

  // MARK: Pieces

  /// A command of the card: full width, its spinner while its step is sent.
  private func command(
    _ title: LocalizedStringResource, symbol: String, tier: CommandButtonStyle.Tier, action: SignInModel.Action,
    run: @escaping () async -> Void
  ) -> some View {
    Button { Task { await run() } } label: {
      Label { Text(title) } icon: { Image(systemName: symbol) }
        .frame(maxWidth: .infinity, minHeight: SignInLayout.control)
    }
    .buttonStyle(.command(tier))
    .inFlight(model.busy == action ? Text(L10n.SignIn.signing) : nil)
    .disabled(model.busy != nil && model.busy != action)
  }

  /// Shows or hides the password. The two fields are different views, so the one that comes in
  /// takes the cursor back when the password was being typed, once it is on screen.
  private func showOrHidePassword() {
    let wasTyping = typing == .password
    model.showsPassword.toggle()
    guard wasTyping, !model.showsPassword else {
      model.dropKeptPassword()
      if wasTyping { Task { typing = .password } }
      return
    }
    #if os(iOS)
    model.passwordHidden()
    #endif
    Task { typing = .password }
  }

  /// The footer rows reach the card's edges, as every card's footer links do.
  private func footer(@ViewBuilder _ rows: () -> some View) -> some View {
    VStack(spacing: .zero) { rows() }
  }
}

/// "— or —" between the passkey and email and password.
struct OrDivider: View {
  var body: some View {
    HStack(spacing: Tokens.Space.s) {
      line
      Text(L10n.SignIn.or)
        .font(Tokens.Typography.label)
        .foregroundStyle(Palette.textLabel)
        .fixedSize()
      line
    }
    .accessibilityHidden(true)
  }

  private var line: some View {
    Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin)
  }
}

/// The card's text fields, for its focus.
enum SignInFieldID: Hashable {
  case email, password
  /// The code tiles' field (`CodeCells`).
  case code
}

/// A field row: a tile with the field's symbol in its tone, then the field. A plain field answers
/// taps in its own line of text only, so with `field` and `typing` given, the whole box starts typing
/// (the symbol tile and the padding too); a button inside the box keeps its own tap.
struct SignInField<Content: View>: View {
  let symbol: String
  let tone: Tone
  let field: SignInFieldID?
  let typing: FocusState<SignInFieldID?>.Binding?
  let content: Content

  init(
    symbol: String, tone: Tone, field: SignInFieldID? = nil, typing: FocusState<SignInFieldID?>.Binding? = nil,
    @ViewBuilder content: () -> Content
  ) {
    self.symbol = symbol
    self.tone = tone
    self.field = field
    self.typing = typing
    self.content = content()
  }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
    HStack(spacing: Tokens.Space.m) {
      SymbolTile(symbol, font: Tokens.Typography.symbol, ink: tone.text,
        fill: tone.fill.opacity(Tokens.Opacity.glow))
      content
        .textFieldStyle(.plain)
        .font(Tokens.Typography.body)
    }
    .padding(.horizontal, Tokens.Space.m)
    .frame(minHeight: SignInLayout.control)
    .background(Palette.surfaceSunken, in: shape)
    .overlay(shape.strokeBorder(Palette.separator, lineWidth: Tokens.Stroke.thin).allowsHitTesting(false))
    .contentShape(shape)
    .onTapGesture {
      if let field { typing?.wrappedValue = field }
    }
    .scrollID(field)
  }
}

extension View {
  /// The scroll id of a field's box, so the column can bring it into view; none without a field.
  @ViewBuilder fileprivate func scrollID(_ field: SignInFieldID?) -> some View {
    if let field { id(field) } else { self }
  }
}

extension View {
  /// An email field: the account's address, no capitals or corrections.
  func signInEmail() -> some View {
    #if os(iOS)
    textContentType(.username)
      .keyboardType(.emailAddress)
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
    #else
    textContentType(.username)
      .autocorrectionDisabled()
    #endif
  }
}
