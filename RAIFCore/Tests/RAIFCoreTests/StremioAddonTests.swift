import XCTest
@testable import RAIFCore

final class StremioAddonTests: XCTestCase {
    func testDecodesStringAndObjectResources() throws {
        let json = #"{"id":"org.example","version":"1.0.0","name":"Example","resources":["catalog",{"name":"stream","types":["movie","series"],"idPrefixes":["tt"]}]}"#
        let manifest = try StremioAddonValidator.decodeManifest(Data(json.utf8), requireStreams: true)
        XCTAssertTrue(manifest.supportsStreams)
    }
    func testMatchesOnlyAdvertisedTypesAndIDPrefixes() throws {
        let json = #"{"id":"org.example","version":"1","name":"Streams","types":["movie"],"idPrefixes":["tt"],"resources":[{"name":"stream","types":["movie"],"idPrefixes":["tt"]}]}"#
        let manifest = try StremioAddonValidator.decodeManifest(Data(json.utf8), requireStreams: true)
        XCTAssertTrue(manifest.canHandleStream(type: "movie", id: "tt123456"))
        XCTAssertFalse(manifest.canHandleStream(type: "series", id: "tt123456"))
        XCTAssertFalse(manifest.canHandleStream(type: "movie", id: "kitsu:123"))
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
        XCTAssertThrowsError(try StremioAddonValidator.validateManifestURL(URL(string: "http://user:pass@localhost:7000/manifest.json")!))
    }
    func testCatalogResourceWithMovieTypesIsNotMisidentifiedAsStream() {
        let json = #"{"id":"org.example","version":"1","name":"Catalog","resources":[{"name":"catalog","types":["movie"]}]}"#
        XCTAssertThrowsError(try StremioAddonValidator.decodeManifest(Data(json.utf8), requireStreams: true))
    }
    func testDecodesStreamDescriptorWithInfoHash() throws {
        let json = #"{"name":"Torrent","title":"1080p","infoHash":"0123456789012345678901234567890123456789","fileIdx":2}"#
        let stream = try JSONDecoder().decode(StremioStreamDescriptor.self, from: Data(json.utf8))
        XCTAssertEqual(stream.fileIdx, 2)
        XCTAssertEqual(stream.playableLink, .magnet(infoHash: "0123456789012345678901234567890123456789", displayName: "1080p"))
    }
    func testRejectsInvalidInfoHash() throws {
        let json = #"{"infoHash":"not-a-hash"}"#
        let stream = try JSONDecoder().decode(StremioStreamDescriptor.self, from: Data(json.utf8))
        XCTAssertNil(stream.playableLink)
    }
    func testParsesBitTorrentV2InfoHashAndMagnetLinks() throws {
        let v2Hash = String(repeating: "a", count: 64)
        let descriptorJSON = #"{"infoHash":"\#(v2Hash)"}"#
        let descriptor = try JSONDecoder().decode(StremioStreamDescriptor.self, from: Data(descriptorJSON.utf8))
        XCTAssertEqual(descriptor.playableLink, .magnet(infoHash: v2Hash, displayName: nil))

        let magnet = StremioStreamLink.parse("magnet:?xt=urn:btmh:1220\(v2Hash)&dn=V2")
        XCTAssertEqual(magnet, .magnet(infoHash: v2Hash, displayName: "V2"))
    }

    func testParsesDirectAndMagnetLinks() {
        XCTAssertEqual(StremioStreamLink.parse("https://cdn.example/video.m3u8"), .direct(URL(string: "https://cdn.example/video.m3u8")!))
        XCTAssertEqual(StremioStreamLink.parse("magnet:?xt=urn:btih:0123456789012345678901234567890123456789&dn=Movie"), .magnet(infoHash: "0123456789012345678901234567890123456789", displayName: "Movie"))
        if case .unsupported = StremioStreamLink.parse("file:///etc/passwd") {} else { XCTFail("file scheme must be rejected") }
        if case .unsupported = StremioStreamLink.parse("https://user:pass@cdn.example/video.m3u8") {} else { XCTFail("credential-bearing URLs must be rejected") }
        if case .unsupported = StremioStreamLink.parse("https://cdn.example:99999/video.m3u8") {} else { XCTFail("invalid ports must be rejected") }
    }
}
