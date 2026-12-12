import Foundation

public enum AddonRequestError: Error, Equatable {
    case invalidEndpoint, nonHTTPResponse, httpStatus(Int), responseTooLarge, invalidJSON
}

public struct StremioStreamsResponse: Codable, Equatable, Sendable {
    public var streams: [StremioStreamDescriptor]
    public init(streams: [StremioStreamDescriptor]) { self.streams = streams }
}

public enum StremioEndpoint {
    public static func resourceURL(manifestURL: URL, resource: String, type: String, id: String) throws -> URL {
        try StremioAddonValidator.validateManifestURL(manifestURL)
        let allowed = ["catalog", "meta", "stream", "subtitles", "addon_catalog", "player", "library"]
        guard allowed.contains(resource), !type.isEmpty, !id.isEmpty,
              !type.contains("/"), !id.contains("/") else { throw AddonRequestError.invalidEndpoint }
        var base = manifestURL
        if base.lastPathComponent.lowercased() == "manifest.json" { base.deleteLastPathComponent() }
        return base.appendingPathComponent(resource)
            .appendingPathComponent(type)
            .appendingPathComponent(id + ".json")
    }
}

public final class StremioAddonClient: @unchecked Sendable {
    private let session: URLSession
    private let timeout: TimeInterval
    private let maximumResponseBytes: Int

    public init(session: URLSession = .shared, timeout: TimeInterval = 12, maximumResponseBytes: Int = 2_000_000) {
        self.session = session
        self.timeout = max(1, timeout)
        self.maximumResponseBytes = max(1_024, maximumResponseBytes)
    }

    public func fetchStreams(manifestURL: URL, type: String, id: String) async throws -> [StremioStreamDescriptor] {
        let endpoint = try StremioEndpoint.resourceURL(manifestURL: manifestURL, resource: "stream", type: type, id: id)
        var request = URLRequest(url: endpoint, timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AddonRequestError.nonHTTPResponse }
        guard (200..<300).contains(http.statusCode) else { throw AddonRequestError.httpStatus(http.statusCode) }
        guard data.count <= maximumResponseBytes else { throw AddonRequestError.responseTooLarge }
        do {
            let result = try JSONDecoder().decode(StremioStreamsResponse.self, from: data)
            return result.streams
        } catch { throw AddonRequestError.invalidJSON }
    }
}
