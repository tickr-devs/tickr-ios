import CryptoKit
import Foundation
#if canImport(DeviceCheck)
import DeviceCheck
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
  /// Face ID or Touch ID was cancelled or did not recognise the person: nothing was signed.
  case declined
  /// This device can no longer use the key (the enrolled faces or fingers changed, or it has
  /// none): only a new sign-in makes another.
  case unusable
}

/// Makes and uses step-up keys (`Container.stepUpKeys`).
public protocol StepUpKeys: Sendable {
  /// A new key, or nil where the device cannot keep one (no Secure Enclave, no Face ID or Touch ID).
  func make() -> StepUpKey?
  /// Asks for Face ID or Touch ID with `reason`, then the DER signature (ECDSA P-256 SHA-256) of
  /// `data` by the key `stored` names. Throws `StepUpError`.
  func signature(of data: Data, by stored: Data, reason: String) async throws -> Data
}

#if canImport(LocalAuthentication)
/// Step-up keys in the Secure Enclave. The chip itself refuses to sign without a face or finger
/// enrolled when the key was made; the passcode does not open it.
public struct EnclaveStepUpKeys: StepUpKeys {
  public init() {}

  /// Who may use a key: the enrolled biometry, on this device only, while it has a passcode.
  private static func access() -> SecAccessControl? {
    SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
      [.privateKeyUsage, .biometryCurrentSet], nil)
  }

  public func make() -> StepUpKey? {
    guard SecureEnclave.isAvailable, let access = Self.access(),
      let key = try? SecureEnclave.P256.Signing.PrivateKey(accessControl: access) else { return nil }
    return StepUpKey(publicPoint: key.publicKey.x963Representation, stored: key.dataRepresentation)
  }

  public func signature(of data: Data, by stored: Data, reason: String) async throws -> Data {
    guard let access = Self.access() else { throw StepUpError.unusable }
    let context = LAContext()
    guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else {
      throw StepUpError.unusable
    }
    do {
      try await context.evaluateAccessControl(access, operation: .useKeySign, localizedReason: reason)
    } catch {
      throw StepUpError.declined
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

/// App Attest where the system has it: iPhone, iPad, and Mac from macOS 27.
public struct AppleAttester: DeviceAttester {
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
    guard service.isSupported, let key = try? await service.generateKey(),
      let object = try? await service.attestKey(key, clientDataHash: digest) else { return nil }
    return DeviceAttestation(keyID: key, object: object)
    #else
    return nil
    #endif
  }
}

/// The step-up key a sign-in registers, with Apple's proof of it when there is one.
public struct StepUpProof: Hashable, Sendable {
  /// First line of the text Apple's proof covers (src/tickr/api/attest.py in the bot's repository).
  static let purpose = "tickr-step-up-key/v1"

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
  /// where the device can keep none. The sign-in goes on without either.
  static func make(grant: String, keys: any StepUpKeys, attester: any DeviceAttester) async -> StepUpProof? {
    guard let key = keys.make() else { return nil }
    return StepUpProof(key: key, attestation: await attester.attest(digest(key: key, grant: grant)))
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
  }
}
