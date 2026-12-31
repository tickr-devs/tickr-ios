import Foundation

// devices-v1 (GET /devices): the devices signed in to the caller's account (docs/api.md).

/// One sign-in. The descriptions are what the device reported at sign-in, shown as they come;
/// each is nil when the device sent none.
public struct DeviceV1: Codable, Hashable, Sendable, Identifiable {
  /// Opaque name of the sign-in, used to sign it out; never a token.
  public let id: String
  /// "app" or "web" today; plain text, so a kind from a newer bot still decodes.
  public let kind: String?
  public let model: String?
  public let os: String?
  public let app: String?
  public let signedInAt: WireTime?
  public let lastActiveAt: WireTime?
  /// The sign-in that asked for the list.
  public let thisDevice: Bool

  enum CodingKeys: String, CodingKey {
    case id, kind, model, os, app
    case signedInAt = "signed_in_at"
    case lastActiveAt = "last_active_at"
    case thisDevice = "this_device"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(String.self, forKey: .id)
    kind = try c.decodeNullable(String.self, forKey: .kind)
    model = try c.decodeNullable(String.self, forKey: .model)
    os = try c.decodeNullable(String.self, forKey: .os)
    app = try c.decodeNullable(String.self, forKey: .app)
    signedInAt = try c.decodeNullable(WireTime.self, forKey: .signedInAt)
    lastActiveAt = try c.decodeNullable(WireTime.self, forKey: .lastActiveAt)
    thisDevice = try c.decode(Bool.self, forKey: .thisDevice)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(id, forKey: .id)
    try c.encodeNullable(kind, forKey: .kind)
    try c.encodeNullable(model, forKey: .model)
    try c.encodeNullable(os, forKey: .os)
    try c.encodeNullable(app, forKey: .app)
    try c.encodeNullable(signedInAt, forKey: .signedInAt)
    try c.encodeNullable(lastActiveAt, forKey: .lastActiveAt)
    try c.encode(thisDevice, forKey: .thisDevice)
  }
}

/// The account's signed-in devices.
public struct DevicesV1: Codable, Hashable, Sendable {
  public let devices: [DeviceV1]
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case devices
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    devices = try c.decode([DeviceV1].self, forKey: .devices)
  }
}

// devices-places-v1 (POST /devices/places): where the account's sign-ins came from, answered once for
// each Face ID or Touch ID check (docs/api.md). Personal: kept in memory for the page that asked, never
// stored or logged.

/// A network address and what the bot's local file names for it; each part is nil when it names none.
public struct DeviceAddressV1: Codable, Hashable, Sendable {
  public let address: String
  public let city: String?
  public let region: String?
  /// ISO code of the country: "US".
  public let country: String?

  enum CodingKeys: String, CodingKey { case address, city, region, country }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    address = try c.decode(String.self, forKey: .address)
    city = try c.decodeNullable(String.self, forKey: .city)
    region = try c.decodeNullable(String.self, forKey: .region)
    country = try c.decodeNullable(String.self, forKey: .country)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(address, forKey: .address)
    try c.encodeNullable(city, forKey: .city)
    try c.encodeNullable(region, forKey: .region)
    try c.encodeNullable(country, forKey: .country)
  }
}

/// Where one sign-in came from and was last used from; nil when the bot keeps no address of it.
public struct DevicePlaceV1: Codable, Hashable, Sendable, Identifiable {
  /// The sign-in's `DeviceV1.id`.
  public let id: String
  public let signedInFrom: DeviceAddressV1?
  public let lastFrom: DeviceAddressV1?

  enum CodingKeys: String, CodingKey {
    case id
    case signedInFrom = "signed_in_from"
    case lastFrom = "last_from"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(String.self, forKey: .id)
    signedInFrom = try c.decodeNullable(DeviceAddressV1.self, forKey: .signedInFrom)
    lastFrom = try c.decodeNullable(DeviceAddressV1.self, forKey: .lastFrom)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(id, forKey: .id)
    try c.encodeNullable(signedInFrom, forKey: .signedInFrom)
    try c.encodeNullable(lastFrom, forKey: .lastFrom)
  }
}

/// The places of the account's sign-ins.
public struct DevicePlacesV1: Codable, Hashable, Sendable {
  public let places: [DevicePlaceV1]
  /// The credit the place file's licence asks to show beside the places; nil without that file.
  public let attribution: String?
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case places, attribution
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    places = try c.decode([DevicePlaceV1].self, forKey: .places)
    attribution = try c.decodeNullable(String.self, forKey: .attribution)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(places, forKey: .places)
    try c.encodeNullable(attribution, forKey: .attribution)
    try c.encode(apiVersion, forKey: .apiVersion)
  }
}
