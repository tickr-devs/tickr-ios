import CryptoKit
import Foundation
import Security

/// A P-256 signing key of this device that its sign-in with the bot is bound to
/// (docs/api.md in the bot's repository, "Bound sign-ins").
public protocol DeviceKey: Sendable {
  /// The public point in X9.63 form: one format byte, then X and Y.
  var publicPoint: Data { get }
  /// What restores this key on this device only; never the private key itself.
  var stored: Data { get }
  /// The ECDSA P-256 SHA-256 signature of `data`: r, then s.
  func signature(of data: Data) throws -> Data
}

/// Makes and restores the key a sign-in is bound to (`Container.deviceKeys`).
public protocol DeviceKeys: Sendable {
  /// A new key, or nil where the device cannot keep one: the sign-in then stays unbound.
  func make() -> (any DeviceKey)?
  /// The key `stored` names.
  func restore(_ stored: Data) throws -> any DeviceKey
}

/// Keys in the Secure Enclave: the private half never leaves it. A key works after the first
/// unlock, without Face ID or Touch ID, because the app renews its sign-in in the background.
public struct EnclaveKeys: DeviceKeys {
  struct Key: DeviceKey {
    let key: SecureEnclave.P256.Signing.PrivateKey

    var publicPoint: Data { key.publicKey.x963Representation }
    var stored: Data { key.dataRepresentation }
    func signature(of data: Data) throws -> Data { try key.signature(for: data).rawRepresentation }
  }

  public init() {}

  public func make() -> (any DeviceKey)? {
    guard SecureEnclave.isAvailable else { return nil }
    // As the token beside it (`Keychain`). CryptoKit's default needs the device unlocked at the time.
    guard let access = SecAccessControlCreateWithFlags(
      nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, .privateKeyUsage, nil) else { return nil }
    return (try? SecureEnclave.P256.Signing.PrivateKey(accessControl: access)).map(Key.init)
  }

  public func restore(_ stored: Data) throws -> any DeviceKey {
    Key(key: try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: stored))
  }
}

/// A DPoP proof (RFC 9449): one signed JWT that says this device sends this request now.
enum DeviceProof {
  /// The request header with the proof, and the answer's header with the nonce to sign.
  static let header = "DPoP"
  static let nonceHeader = "DPoP-Nonce"
  /// error-v1 `error` of an answer that asks for a proof over the nonce it carries, and its status.
  static let nonceNeeded = "use_dpop_nonce"
  static let nonceNeededStatus = 400
  /// The JWT's fixed header values.
  static let type = "dpop+jwt"
  static let algorithm = "ES256"
  static let keyType = "EC"
  static let curve = "P-256"
  /// Between the parts of a JWT.
  static let separator = "."
  /// Bytes before X in an X9.63 point, and bytes in each of X and Y.
  static let formatBytes = 1
  static let coordinateBytes = 32

  private struct Head: Encodable {
    struct PublicKey: Encodable {
      let kty: String
      let crv: String
      let x: String
      let y: String
    }

    let typ: String
    let alg: String
    let jwk: PublicKey
  }

  private struct Claims: Encodable {
    let jti: String
    let htm: String
    let htu: String
    let iat: Int
    let nonce: String?
  }

  /// Puts a new proof by `key` over `nonce` on `request`, in place of an earlier one. Each proof
  /// has an id of its own: the bot takes a proof once. Throws `UnaddressedRequest`, or
  /// `UnusableKey` when the key cannot sign.
  static func sign(_ request: inout URLRequest, with key: any DeviceKey, nonce: String?, at now: Date) throws {
    guard let method = request.httpMethod, let address = request.url?.absoluteString else {
      throw UnaddressedRequest()
    }
    let point = key.publicPoint.dropFirst(formatBytes)
    let head = Head(typ: type, alg: algorithm, jwk: Head.PublicKey(kty: keyType, crv: curve,
      x: base64URL(point.prefix(coordinateBytes)), y: base64URL(point.suffix(coordinateBytes))))
    let claims = Claims(jti: UUID().uuidString, htm: method, htu: address,
      iat: Int(now.timeIntervalSince1970), nonce: nonce)
    let encoder = JSONEncoder()
    let text = try [encoder.encode(head), encoder.encode(claims)].map(base64URL).joined(separator: separator)
    let signature: Data
    do {
      signature = try key.signature(of: Data(text.utf8))
    } catch {
      throw UnusableKey(error: error)
    }
    request.setValue(text + separator + base64URL(signature), forHTTPHeaderField: header)
  }

  /// The nonce the bot asks to sign, or nil for any other answer.
  static func nonce(asked data: Data, _ response: URLResponse) -> String? {
    guard let http = response as? HTTPURLResponse, http.statusCode == nonceNeededStatus,
      (try? Wire.decoder().decode(ErrorV1.self, from: data))?.error == nonceNeeded else { return nil }
    return http.value(forHTTPHeaderField: nonceHeader)
  }

  /// Base64 with the URL alphabet and no padding, as in every part of a JWT.
  static func base64URL(_ data: Data) -> String {
    data.base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
  }
}

/// A request without a method or a URL: a proof has nothing to name, so nothing was sent.
struct UnaddressedRequest: Error {}

/// The device's key could not sign: nothing was sent.
struct UnusableKey: Error {
  let error: any Error
}

/// Sends each request with a proof by `key`. The bot answers the first with a nonce, before it
/// looks at anything else in it, so the same request goes again with a proof over that nonce.
struct ProvenTransport: APITransport {
  let base: any APITransport
  let key: any DeviceKey
  let now: @Sendable () -> Date

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    try await proven(request) { try await base.response(to: $0) }
  }

  func answerOnce(to request: URLRequest) async throws -> (Data, URLResponse) {
    try await proven(request) { try await base.answerOnce(to: $0) }
  }

  private func proven(
    _ request: URLRequest, send: (URLRequest) async throws -> (Data, URLResponse)
  ) async throws -> (Data, URLResponse) {
    let first = try await send(signed(request, nonce: nil))
    guard let nonce = DeviceProof.nonce(asked: first.0, first.1) else { return first }
    return try await send(signed(request, nonce: nonce))
  }

  private func signed(_ request: URLRequest, nonce: String?) throws -> URLRequest {
    var request = request
    try DeviceProof.sign(&request, with: key, nonce: nonce, at: now())
    return request
  }
}
