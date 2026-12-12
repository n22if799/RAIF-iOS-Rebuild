import XCTest
@testable import RAIFCore

final class StremioEndpointTests: XCTestCase {
    func testBuildsStreamEndpointFromManifestURL() throws {
        let manifest = URL(string: "https://addon.example/user/token/manifest.json")!
        let endpoint = try StremioEndpoint.resourceURL(manifestURL: manifest, resource: "stream", type: "movie", id: "tt1234567")
        XCTAssertEqual(endpoint.absoluteString, "https://addon.example/user/token/stream/movie/tt1234567.json")
    }
    func testRejectsInsecureRemoteEndpoint() {
        let manifest = URL(string: "http://addon.example/manifest.json")!
        XCTAssertThrowsError(try StremioEndpoint.resourceURL(manifestURL: manifest, resource: "stream", type: "movie", id: "tt123"))
    }
    func testRejectsPathInjectionInIdentifier() {
        let manifest = URL(string: "https://addon.example/manifest.json")!
        XCTAssertThrowsError(try StremioEndpoint.resourceURL(manifestURL: manifest, resource: "stream", type: "movie", id: "../manifest"))
    }
}
