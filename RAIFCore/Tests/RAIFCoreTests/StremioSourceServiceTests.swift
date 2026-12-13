import Foundation
import XCTest
@testable import RAIFCore

private final class StubURLProtocol: URLProtocol {
    static var bodies: [String: Data] = [:]

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let path = request.url?.path, let body = Self.bodies[path],
              let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": "application/json"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.fileDoesNotExist))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class StremioSourceServiceTests: XCTestCase {
    func testDiscoversDirectAndMagnetSourcesAndRanksQuality() async throws {
        let manifest = #"{"id":"org.test.addon","version":"1","name":"Test Addon","resources":["stream"]}"#
        let streams = #"{"streams":[{"name":"CDN","title":"1080p WEB-DL","url":"https://cdn.example/movie.m3u8"},{"name":"Torrent","title":"2160p 4K","infoHash":"0123456789012345678901234567890123456789"}]}"#
        StubURLProtocol.bodies = [
            "/manifest.json": Data(manifest.utf8),
            "/stream/movie/tt123.json": Data(streams.utf8)
        ]
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = StremioAddonClient(session: session)
        let suite = "raif-source-service-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = SourcePreferencesStore(defaults: defaults, namespace: suite)
        let service = StremioSourceService(client: client, preferencesStore: preferences)

        let result = await service.discover(
            type: "movie",
            id: "tt123",
            from: [StremioAddonInstall(manifestURL: URL(string: "https://addon.example/manifest.json")!)]
        )

        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertEqual(result.sources.count, 2)
        XCTAssertEqual(result.sources.first?.candidate.quality, .p2160)
        XCTAssertEqual(result.sources.first?.candidate.kind, .torrent)
        XCTAssertEqual(result.sources.last?.candidate.quality, .p1080)
        XCTAssertEqual(result.sources.last?.candidate.url?.absoluteString, "https://cdn.example/movie.m3u8")
    }
}
