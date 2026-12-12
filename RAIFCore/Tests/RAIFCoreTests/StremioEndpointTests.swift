import XCTest
@testable import RAIFCore

final class StremioEndpointTests: XCTestCase {
    func testBuildsStreamEndpointFromManifestURL() throws {
        let manifest = URL(string: "https://addon.example/user/token/manifest.json")!
        let endpoint = try StremioEndpoint.resourceURL(manifestURL: manifest, resource: "stream", type: "movie", id: "tt1234567")
        XCTAssertEqual(endpoint.absoluteString, "https://addon.example/user/token/stream/movie/tt1234567.json")
    }

    func testBuildsEndpointWhenManifestHasNoFilename() throws {
        let manifest = URL(string: "https://addon.example/addon")!
        let endpoint = try StremioEndpoint.resourceURL(manifestURL: manifest, resource: "stream", type: "movie", id: "tt123")
        XCTAssertEqual(endpoint.absoluteString, "https://addon.example/addon/stream/movie/tt123.json")
    }

    func testRejectsInsecureRemoteEndpoint() {
        let manifest = URL(string: "http://addon.example/manifest.json")!
        XCTAssertThrowsError(try StremioEndpoint.resourceURL(manifestURL: manifest, resource: "stream", type: "movie", id: "tt123"))
    }

    func testRejectsPathInjectionInIdentifier() {
        let manifest = URL(string: "https://addon.example/manifest.json")!
        for unsafeID in ["../manifest", ".", "..", "movie/../../manifest", "tt123%2F..%2Fsecret", "tt123?admin=true", "tt123#fragment"] {
            XCTAssertThrowsError(
                try StremioEndpoint.resourceURL(manifestURL: manifest, resource: "stream", type: "movie", id: unsafeID),
                "Expected unsafe identifier to be rejected: \(unsafeID)"
            )
        }
    }

    func testRejectsPathInjectionInTypeAndUnknownResource() {
        let manifest = URL(string: "https://addon.example/manifest.json")!
        XCTAssertThrowsError(try StremioEndpoint.resourceURL(manifestURL: manifest, resource: "stream", type: "../admin", id: "tt123"))
        XCTAssertThrowsError(try StremioEndpoint.resourceURL(manifestURL: manifest, resource: "unknown", type: "movie", id: "tt123"))
    }

    func testAllowsLoopbackDevelopmentEndpoint() throws {
        let manifest = URL(string: "http://127.0.0.1:7000/manifest.json")!
        let endpoint = try StremioEndpoint.resourceURL(manifestURL: manifest, resource: "stream", type: "movie", id: "tt123")
        XCTAssertEqual(endpoint.host, "127.0.0.1")
    }
}
