package com.nuvio.app.features.addons

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class AddonTransportUrlsTest {
    @Test
    fun `accepts valid secure and local Stremio manifest URLs`() {
        assertTrue(isValidAddonManifestUrl("https://addons.example.com/manifest.json"))
        assertTrue(isValidAddonManifestUrl("http://127.0.0.1:11470/manifest.json"))
        assertTrue(isValidAddonManifestUrl("http://192.168.1.20:7000/manifest.json"))
    }

    @Test
    fun `rejects unsupported schemes invalid hosts ports and embedded credentials`() {
        assertFalse(isValidAddonManifestUrl("file:///tmp/manifest.json"))
        assertFalse(isValidAddonManifestUrl("ftp://addons.example.com/manifest.json"))
        assertFalse(isValidAddonManifestUrl("https:///manifest.json"))
        assertFalse(isValidAddonManifestUrl("https://addons.example.com:99999/manifest.json"))
        assertFalse(isValidAddonManifestUrl("https://user:secret@addons.example.com/manifest.json"))
    }
    @Test
    fun `encodes every dynamic transport path segment`() {
        val url = buildAddonResourceUrl(
            manifestUrl = "https://addons.example.com/manifest.json?token=abc",
            resource = "stream/../../admin",
            type = "../movie",
            id = "tt/123?x=1",
            extraPathSegment = "../extra",
        )
        assertEquals(
            "https://addons.example.com/stream%2F..%2F..%2Fadmin/..%2Fmovie/tt%2F123%3Fx%3D1/..%2Fextra.json?token=abc",
            url,
        )
    }


    @Test
    fun `preserves Stremio extra delimiters and valid escapes while encoding Unicode`() {
        assertEquals(
            "https://addons.example.com/stream/movie/tt123/filename=Movie%26Part%20One%20%F0%9F%8E%AC.mkv&videoSize=42.json",
            buildAddonResourceUrl(
                manifestUrl = "https://addons.example.com/manifest.json",
                resource = "stream",
                type = "movie",
                id = "tt123",
                extraPathSegment = "filename=Movie%26Part%20One%20%F0%9F%8E%AC.mkv&videoSize=42",
            ),
        )
    }

    @Test
    fun `encodes standalone dot path segments`() {
        assertEquals(
            "https://addons.example.com/stream/%2E%2E/%2E.json",
            buildAddonResourceUrl(
                manifestUrl = "https://addons.example.com/manifest.json",
                resource = "stream",
                type = "..",
                id = ".",
            ),
        )
    }
}
