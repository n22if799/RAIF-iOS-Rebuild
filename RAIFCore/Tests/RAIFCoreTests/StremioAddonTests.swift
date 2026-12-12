import XCTest
@testable import RAIFCore

final class StremioAddonTests: XCTestCase {
    func testDecodesStringAndObjectResources() throws {
        let json = #"{"id":"org.example","version":"1.0.0","name":"Example","resources":["catalog",{"name":"stream","types":["movie","series"],"idPrefixes":["tt"]}]}"#
        let manifest = try StremioAddonValidator.decodeManifest(Data(json.utf8), requireStreams: true)
        XCTAssertTrue(manifest.supportsStreams)
    }
    func testRejectsManifestWithoutStreamWhenRequired() {
        let json = #"{"id":"org.example","version":"1","name":"Catalog","resources":["catalog"]}"#
        XCTAssertThrowsError(try StremioAddonValidator.decodeManifest(Data(json.utf8), requireStreams: true))
    }
    func testRejectsHTTPExceptLoopback() throws {
        XCTAssertThrowsError(try StremioAddonValidator.validateManifestURL(URL(string: "http://example.com/manifest.json")!))
        XCTAssertNoThrow(try StremioAddonValidator.validateManifestURL(URL(string: "http://localhost:7000/manifest.json")!))
        XCTAssertNoThrow(try StremioAddonValidator.validateManifestURL(URL(string: "https://example.com/manifest.json")!))
    }
    func testRejectsCredentialBearingManifestURL() {
        XCTAssertThrowsError(try StremioAddonValidator.validateManifestURL(URL(string: "https://user:pass@example.com/manifest.json")!))
    }
    func testParsesDirectAndMagnetLinks() {
        XCTAssertEqual(StremioStreamLink.parse("https://cdn.example/video.m3u8"), .direct(URL(string: "https://cdn.example/video.m3u8")!))
        XCTAssertEqual(StremioStreamLink.parse("magnet:?xt=urn:btih:0123456789012345678901234567890123456789&dn=Movie"), .magnet(infoHash: "0123456789012345678901234567890123456789", displayName: nil))
        if case .unsupported = StremioStreamLink.parse("file:///etc/passwd") {} else { XCTFail("file scheme must be rejected") }
    }
}
