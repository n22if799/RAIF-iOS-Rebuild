import Foundation

public struct StremioAddonManifest: Codable, Equatable, Sendable {
    public struct Resource: Codable, Equatable, Sendable {
        public var name: String?
        public var types: [String]?
        public var idPrefixes: [String]?
        public init(name: String? = nil, types: [String]? = nil, idPrefixes: [String]? = nil) {
            self.name = name; self.types = types; self.idPrefixes = idPrefixes
        }
        public init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let name = try? container.decode(String.self) {
                self.name = name; self.types = nil; self.idPrefixes = nil
            } else {
                let object = try container.decode([String: FlexibleValue].self)
                self.name = object["name"]?.string
                self.types = object["types"]?.strings
                self.idPrefixes = object["idPrefixes"]?.strings
            }
        }
        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encodeIfPresent(name, forKey: .name)
            try c.encodeIfPresent(types, forKey: .types)
            try c.encodeIfPresent(idPrefixes, forKey: .idPrefixes)
        }
        private enum CodingKeys: String, CodingKey { case name, types, idPrefixes }
    }
    public var id: String
    public var version: String
    public var name: String
    public var description: String?
    public var resources: [Resource]
    public var types: [String]?
    public var idPrefixes: [String]?
    public var catalogs: [[String: FlexibleValue]]?
    public var behaviorHints: [String: FlexibleValue]?
    public var config: [String: FlexibleValue]?

    public init(id: String, version: String, name: String, description: String? = nil,
                resources: [Resource], types: [String]? = nil, idPrefixes: [String]? = nil) {
        self.id = id; self.version = version; self.name = name; self.description = description
        self.resources = resources; self.types = types; self.idPrefixes = idPrefixes
    }
    public var supportsStreams: Bool { resources.contains { $0.name == "stream" } }

    public func canHandleStream(type: String, id: String) -> Bool {
        canHandle(resource: "stream", type: type, id: id)
    }

    public func canHandle(resource name: String, type: String, id: String) -> Bool {
        if let types, !types.isEmpty, !types.contains(type) { return false }
        if let idPrefixes, !idPrefixes.isEmpty, !idPrefixes.contains(where: { id.hasPrefix($0) }) { return false }
        return resources.filter { $0.name == name }.contains { resource in
            if let allowedTypes = resource.types, !allowedTypes.isEmpty, !allowedTypes.contains(type) { return false }
            if let prefixes = resource.idPrefixes, !prefixes.isEmpty, !prefixes.contains(where: { id.hasPrefix($0) }) { return false }
            return true
        }
    }
}

public enum FlexibleValue: Codable, Equatable, Sendable {
    case string(String), strings([String]), bool(Bool), number(Double), object([String: FlexibleValue]), array([FlexibleValue]), null
    public var string: String? { if case .string(let v) = self { return v }; return nil }
    public var strings: [String]? {
        if case .strings(let v) = self { return v }
        if case .array(let v) = self { return v.compactMap(\.string) }
        return nil
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([String: FlexibleValue].self) { self = .object(v) }
        else if let v = try? c.decode([FlexibleValue].self) {
            let strings = v.compactMap(\.string)
            self = strings.count == v.count ? .strings(strings) : .array(v)
        } else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unsupported JSON value") }
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .strings(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
}

public enum AddonValidationError: Error, Equatable {
    case invalidURL, insecureTransport, invalidManifest(String), noStreamResource
}
public enum StremioAddonValidator {
    public static func validateManifestURL(_ url: URL) throws {
        guard let scheme = url.scheme?.lowercased(),
              let host = url.host?.lowercased(), !host.isEmpty,
              url.user == nil, url.password == nil else { throw AddonValidationError.invalidURL }
        if scheme == "http", ["localhost", "127.0.0.1", "::1"].contains(host) { return }
        guard scheme == "https" else { throw AddonValidationError.insecureTransport }
    }
    public static func decodeManifest(_ data: Data, requireStreams: Bool = false) throws -> StremioAddonManifest {
        let manifest: StremioAddonManifest
        do { manifest = try JSONDecoder().decode(StremioAddonManifest.self, from: data) }
        catch { throw AddonValidationError.invalidManifest(String(describing: error)) }
        guard !manifest.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !manifest.version.isEmpty, !manifest.name.isEmpty, !manifest.resources.isEmpty else {
            throw AddonValidationError.invalidManifest("Missing required id, version, name, or resources")
        }
        if requireStreams && !manifest.supportsStreams { throw AddonValidationError.noStreamResource }
        return manifest
    }
}

public struct StremioStreamDescriptor: Codable, Equatable, Sendable {
    public struct ProxyHeaders: Codable, Equatable, Sendable {
        public var request: [String: String]?
        public var response: [String: String]?
        public init(request: [String: String]? = nil, response: [String: String]? = nil) {
            self.request = request
            self.response = response
        }
    }
    public struct BehaviorHints: Codable, Equatable, Sendable {
        public var filename: String?
        public var notWebReady: Bool?
        public var bingeGroup: String?
        public var videoSize: Int64?
        public var proxyHeaders: ProxyHeaders?
    }
    public var name: String?
    public var title: String?
    public var description: String?
    public var url: String?
    public var infoHash: String?
    public var fileIdx: Int?
    public var externalUrl: String?
    /// Optional add-on metadata. Values are used only when explicitly supplied.
    public var size: Int64?
    public var seeders: Int?
    public var audioLanguages: [String]?
    public var subtitleLanguages: [String]?
    public var ytId: String?
    public var behaviorHints: BehaviorHints?

    public var playableLink: StremioStreamLink? {
        // Prefer a usable URL, but preserve a valid torrent hash if the URL is malformed or unsupported.
        if let url {
            let parsed = StremioStreamLink.parse(url, name: title ?? name)
            switch parsed {
            case .direct, .magnet:
                return parsed
            case .unsupported:
                break
            }
        }
        if let infoHash {
            let hash = infoHash.trimmingCharacters(in: .whitespacesAndNewlines)
            let isHex = (hash.count == 40 || hash.count == 64) && hash.allSatisfy(\.isHexDigit)
            let isBase32 = hash.count == 32 && hash.uppercased().allSatisfy { "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567".contains($0) }
            if isHex || isBase32 { return .magnet(infoHash: hash, displayName: title ?? name) }
        }
        if let url { return .unsupported("Unsupported stream URL") }
        return nil
    }
}

public enum StremioStreamLink: Equatable, Sendable {
    case direct(URL)
    case magnet(infoHash: String, displayName: String?)
    case unsupported(String)
    public static func parse(_ raw: String, name: String? = nil) -> Self {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: value), let scheme = components.scheme?.lowercased() else {
            return .unsupported("Malformed link")
        }
        if scheme == "https" || scheme == "http",
           let url = URL(string: value),
           let direct = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let host = direct.host, !host.isEmpty,
           direct.user == nil, direct.password == nil,
           direct.port.map({ (1...65535).contains($0) }) ?? true {
            return .direct(url)
        }
        if scheme == "magnet" {
            let hash = components.queryItems?.first(where: { $0.name.lowercased() == "xt" })?.value
            let magnetName = name ?? components.queryItems?.first(where: { $0.name.lowercased() == "dn" })?.value
            let btihPrefix = "urn:btih:"
            if let hash, hash.lowercased().hasPrefix(btihPrefix) {
                let token = String(hash.dropFirst(btihPrefix.count))
                let validHex = (token.count == 40 || token.count == 64) && token.allSatisfy(\.isHexDigit)
                let validBase32 = token.count == 32 && token.uppercased().allSatisfy { "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567".contains($0) }
                if validHex || validBase32 {
                    return .magnet(infoHash: token, displayName: magnetName)
                }
            }
            let btmhPrefix = "urn:btmh:"
            if let hash, hash.lowercased().hasPrefix(btmhPrefix) {
                let multihash = String(hash.dropFirst(btmhPrefix.count))
                // BitTorrent v2 uses a SHA-256 multihash: 0x12 (sha2-256), 0x20 (32 bytes).
                if multihash.count == 68,
                   multihash.prefix(4).lowercased() == "1220",
                   multihash.dropFirst(4).allSatisfy(\.isHexDigit) {
                    return .magnet(infoHash: String(multihash.dropFirst(4)), displayName: magnetName)
                }
            }
            return .unsupported("Magnet link has no valid BitTorrent info hash")
        }
        return .unsupported("Unsupported URL scheme")
    }
}
