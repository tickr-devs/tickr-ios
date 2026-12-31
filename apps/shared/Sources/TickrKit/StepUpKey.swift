import CryptoKit
import Foundation
#if canImport(DeviceCheck)
import DeviceCheck
import os
#endif
#if canImport(LocalAuthentication)
import LocalAuthentication
#endif

/// A P-256 key of this device that signs only after Face ID or Touch ID: the bot asks for its
/// signature before live trading is turned on or takes changed money limits (docs/api.md in the
/// bot's repository, "Live trading"). Apart from `DeviceKey`, which renews the sign-in unattended.
public struct StepUpKey: Codable, Hashable, Sendable {
  /// The public point in X9.63 form: one format byte, then X and Y.
  public let publicPoint: Data
  /// What restores this key on this device only; never the private key itself.
  public let stored: Data

  public init(publicPoint: Data, stored: Data) {
    self.publicPoint = publicPoint
    self.stored = stored
  }
}

/// Why a step-up key did not sign.
public enum StepUpError: Error, Equatable, Sendable {
  /// Face ID or Touch ID was cancelled, by the person or the system, or did not recognise the
  /// person: nothing was signed.
  case declined
  /// Face ID or Touch ID cannot be asked for now (locked after failed tries, the Mac's lid closed,
  /// not allowed for this app); the key is intact, so a new sign-in would not help.
  case unavailable
  /// This device can no longer use the key (the enrolled faces or fingers changed, or it has none
  /// or no passcode): only a new sign-in makes another.
  case unusable
}

/// The check that opens a step-up key on this device.
public enum StepUpCheck: Hashable, Sendable {
  case faceID, touchID
}

/// Makes and uses step-up keys (`Container.stepUpKeys`).
public protocol StepUpKeys: Sendable {
  /// The check this device has set up; nil where a face or finger has to be enrolled first, or cannot be.
  func check() -> StepUpCheck?
  /// A new key, or nil where the device cannot keep one (no Secure Enclave, no Face ID or Touch ID).
  func make() -> StepUpKey?
  /// Asks for Face ID or Touch ID with `reason`, then the DER signature (ECDSA P-256 SHA-256) of
  /// `data` by the key `stored` names. Throws `StepUpError`.
  func signature(of data: Data, by stored: Data, reason: String) async throws -> Data
}

#if canImport(LocalAuthentication)
extension StepUpError {
  /// What Face ID's or Touch ID's own refusal means for the key.
  init(_ error: (any Error)?) {
    self = switch (error as? LAError)?.code {
    case .userCancel, .userFallback, .systemCancel, .appCancel, .authenticationFailed: .declined
    case .biometryNotEnrolled, .passcodeNotSet: .unusable
    default: .unavailable
    }
  }
}

/// Step-up keys in the Secure Enclave. The chip itself refuses to sign without a face or finger
/// enrolled when the key was made; the passcode does not open it.
public struct EnclaveStepUpKeys: StepUpKeys {
  public init() {}

  /// Who may use a key: the enrolled biometry, on this device only, while it has a passcode.
  private static func access() -> SecAccessControl? {
    SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
      [.privateKeyUsage, .biometryCurrentSet], nil)
  }

  public func check() -> StepUpCheck? {
    let context = LAContext()
    var refusal: NSError?
    let ready = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &refusal)
    // A locked check is set up all the same.
    guard ready || StepUpError(refusal) != .unusable else { return nil }
    return switch context.biometryType {
    case .faceID: .faceID
    case .touchID: .touchID
    default: nil
    }
  }

  public func make() -> StepUpKey? {
    guard SecureEnclave.isAvailable, let access = Self.access(),
      let key = try? SecureEnclave.P256.Signing.PrivateKey(accessControl: access) else { return nil }
    return StepUpKey(publicPoint: key.publicKey.x963Representation, stored: key.dataRepresentation)
  }

  public func signature(of data: Data, by stored: Data, reason: String) async throws -> Data {
    guard let access = Self.access() else { throw StepUpError.unusable }
    let context = LAContext()
    var refusal: NSError?
    guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &refusal) else {
      throw StepUpError(refusal)
    }
    do {
      try await context.evaluateAccessControl(access, operation: .useKeySign, localizedReason: reason)
    } catch {
      throw StepUpError(error)
    }
    // The context carries the check just made, so signing asks for nothing more.
    guard let key = try? SecureEnclave.P256.Signing.PrivateKey(
      dataRepresentation: stored, authenticationContext: context),
      let signature = try? key.signature(for: data) else { throw StepUpError.unusable }
    return signature.derRepresentation
  }
}
#endif

/// Apple's proof that this app on a genuine device sent a digest (App Attest).
public struct DeviceAttestation: Hashable, Sendable {
  /// Apple's name of the attested key, base64 as Apple gives it.
  public let keyID: String
  public let object: Data

  public init(keyID: String, object: Data) {
    self.keyID = keyID
    self.object = object
  }
}

/// Asks Apple for a `DeviceAttestation` (`Container.deviceAttester`).
public protocol DeviceAttester: Sendable {
  /// Whether this device can ask Apple at all.
  var isSupported: Bool { get }
  /// Apple's proof over `digest`, or nil where the device has no App Attest or Apple gave none.
  func attest(_ digest: Data) async -> DeviceAttestation?
}

/// App Attest where the system has it: iPhone, iPad, and Mac from macOS 27. It needs no entitlement:
/// `appattest-environment` only picks Apple's servers for a development build, macOS does not have
/// it, and the bot takes a proof from either environment (`step_up_attest_environments`).
public struct AppleAttester: DeviceAttester {
  /// Where Apple's refusal is recorded, as its `DCError` code (subsystem `ApiText.diagnosticsSubsystem`).
  static let logCategory = "app-attest"

  public init() {}

  public var isSupported: Bool {
    #if canImport(DeviceCheck)
    DCAppAttestService.shared.isSupported
    #else
    false
    #endif
  }

  public func attest(_ digest: Data) async -> DeviceAttestation? {
    #if canImport(DeviceCheck)
    let service = DCAppAttestService.shared
    guard service.isSupported else { return nil }
    do {
      let key = try await service.generateKey()
      return DeviceAttestation(keyID: key, object: try await service.attestKey(key, clientDataHash: digest))
    } catch {
      // The sign-in goes on without a proof, so only the log says why live trading stays closed here.
      Logger(subsystem: ApiText.diagnosticsSubsystem, category: Self.logCategory)
        .error("\((error as NSError).code, privacy: .public)")
      return nil
    }
    #else
    return nil
    #endif
  }
}

/// The step-up key a sign-in registers, with Apple's proof of it when there is one.
public struct StepUpProof: Hashable, Sendable {
  /// First line of the text Apple's proof covers (src/tickr/api/attest.py in the bot's repository).
  static let purpose = "tickr-step-up-key/v1"
  /// The longest a sign-in waits for Apple's proof: well under the minute its grant lives.
  public static let longestWait = Duration.seconds(15)

  public let key: StepUpKey
  public let attestation: DeviceAttestation?

  /// The key as POST /session carries it.
  var keyText: String { key.publicPoint.base64EncodedString() }

  /// What Apple's proof covers: this key, sent with this one-use grant.
  static func digest(key: StepUpKey, grant: String) -> Data {
    let text = [purpose, key.publicPoint.base64EncodedString(), grant].joined(separator: "\n")
    return Data(SHA256.hash(data: Data(text.utf8)))
  }

  /// A new key of this device for a sign-in with `grant`, proven by Apple where it can be; nil
  /// where the device can keep none. The sign-in goes on without either, and without a proof that
  /// takes longer than `wait`.
  static func make(
    grant: String, keys: any StepUpKeys, attester: any DeviceAttester, wait: Duration
  ) async -> StepUpProof? {
    guard let key = keys.make() else { return nil }
    let digest = digest(key: key, grant: grant)
    // Apple's call cannot be cancelled, so the first answer counts and a late one is dropped.
    let (answers, told) = AsyncStream.makeStream(of: DeviceAttestation?.self)
    let asking = Task { told.yield(await attester.attest(digest)) }
    let limit = Task {
      try? await Task.sleep(for: wait)
      told.yield(nil)
    }
    defer {
      asking.cancel()
      limit.cancel()
    }
    return StepUpProof(key: key, attestation: await answers.first { _ in true } ?? nil)
  }
}

extension AccountSignIn {
  /// What a finished sign-in gives this device (`botSession`).
  public struct SignedIn: Sendable {
    public let session: SessionV1
    public let email: String
    /// The key the refresh token is bound to (`DeviceKey.stored`), if the device keeps one.
    public let key: Data?
    /// The Face ID or Touch ID key it registered, if the device keeps one.
    public let stepUp: StepUpKey?
    /// The account's own bot, which gave `session` (`BotTokens.bot`).
    public let bot: URL?
  }
}
