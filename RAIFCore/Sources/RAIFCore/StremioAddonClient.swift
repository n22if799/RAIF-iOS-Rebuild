import Foundation

public enum AddonRequestError: Error, Equatable {
    case invalidEndpoint, nonHTTPResponse, httpStatus(Int), responseTooLarge, invalidJSON
}

public struct StremioStreamsResponse: Codable, Equatable, Sendable {
    public var streams: [StremioStreamDescriptor]
    public init(streams: [StremioStreamDescriptor]) { self.streams = streams }
}

public struct StremioSubtitleDescriptor: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var url: String
    public var lang: String
    public var addonName: String?

    public init(id: String, url: String, lang: String, addonName: String? = nil) {
        self.id = id
        self.url = url
        self.lang = lang
        self.addonName = addonName
    }

    public var downloadURL: URL? {
        guard let components = URLComponents(string: url),
              let scheme = components.scheme?.lowercased(),
              (scheme == "https" || scheme == "http"),
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil,
              components.port.map({ (1...65535).contains($0) }) ?? true else { return nil }
        return URL(string: url)
    }
}

public struct StremioSubtitlesResponse: Codable, Equatable, Sendable {
    public var subtitles: [StremioSubtitleDescriptor]
    public init(subtitles: [StremioSubtitleDescriptor]) { self.subtitles = subtitles }
}

public enum StremioEndpoint {
    private static let allowedResources: Set<String> = [
        "catalog", "meta", "stream", "subtitles", "addon_catalog", "player", "library"
    ]

    private static func isSafePathSegment(_ value: String) -> Bool {
        guard !value.isEmpty, value != ".", value != ".." else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            !CharacterSet.controlCharacters.contains(scalar)
                && scalar != "/"
                && scalar != "\\"
                && scalar != "?"
                && scalar != "#"
                && scalar != "%"
        }
    }

    public static func resourceURL(manifestURL: URL, resource: String, type: String, id: String) throws -> URL {
        try StremioAddonValidator.validateManifestURL(manifestURL)
        guard allowedResources.contains(resource),
              isSafePathSegment(type), isSafePathSegment(id) else {
            throw AddonRequestError.invalidEndpoint
        }
        var base = manifestURL
        if base.lastPathComponent.lowercased() == "manifest.json" { base.deleteLastPathComponent() }
        return base.appendingPathComponent(resource)
            .appendingPathComponent(type)
            .appendingPathComponent(id + ".json")
    }
}

public protocol StremioAddonFetching: Sendable {
    func fetchManifest(at manifestURL: URL) async throws -> StremioAddonManifest
    func fetchStreams(manifestURL: URL, type: String, id: String) async throws -> [StremioStreamDescriptor]
    func fetchSubtitles(manifestURL: URL, type: String, id: String) async throws -> [StremioSubtitleDescriptor]
}

public extension StremioAddonFetching {
    func fetchSubtitles(manifestURL: URL, type: String, id: String) async throws -> [StremioSubtitleDescriptor] {
        []
    }
}

public final class StremioAddonClient: StremioAddonFetching, @unchecked Sendable {
    private let session: URLSession
    private let timeout: TimeInterval
    private let maximumResponseBytes: Int

    public init(session: URLSession = .shared, timeout: TimeInterval = 12, maximumResponseBytes: Int = 2_000_000) {
        self.session = session
        self.timeout = max(1, timeout)
        self.maximumResponseBytes = max(1_024, maximumResponseBytes)
    }

    public func fetchManifest(at manifestURL: URL) async throws -> StremioAddonManifest {
        try StremioAddonValidator.validateManifestURL(manifestURL)
        var request = URLRequest(url: manifestURL, timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await fetchData(for: request)
        do {
            return try StremioAddonValidator.decodeManifest(data)
        } catch {
            throw AddonRequestError.invalidJSON
        }
    }

    public func fetchStreams(manifestURL: URL, type: String, id: String) async throws -> [StremioStreamDescriptor] {
        let endpoint = try StremioEndpoint.resourceURL(manifestURL: manifestURL, resource: "stream", type: type, id: id)
        var request = URLRequest(url: endpoint, timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await fetchData(for: request)
        do {
            return try JSONDecoder().decode(StremioStreamsResponse.self, from: data).streams
        } catch {
            throw AddonRequestError.invalidJSON
        }
    }

    public func fetchSubtitles(manifestURL: URL, type: String, id: String) async throws -> [StremioSubtitleDescriptor] {
        let endpoint = try StremioEndpoint.resourceURL(manifestURL: manifestURL, resource: "subtitles", type: type, id: id)
        var request = URLRequest(url: endpoint, timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await fetchData(for: request)
        do {
            return try JSONDecoder().decode(StremioSubtitlesResponse.self, from: data).subtitles
        } catch {
            throw AddonRequestError.invalidJSON
        }
    }

    private func fetchData(for request: URLRequest) async throws -> Data {
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw AddonRequestError.nonHTTPResponse }
        guard (200..<300).contains(http.statusCode) else { throw AddonRequestError.httpStatus(http.statusCode) }
        let expected = http.expectedContentLength
        if expected >= 0 && expected > Int64(maximumResponseBytes) {
            throw AddonRequestError.responseTooLarge
        }

        var data = Data()
        data.reserveCapacity(min(maximumResponseBytes, 64 * 1024))
        for try await byte in bytes {
            guard data.count < maximumResponseBytes else { throw AddonRequestError.responseTooLarge }
            data.append(byte)
        }
        return data
    }
}
