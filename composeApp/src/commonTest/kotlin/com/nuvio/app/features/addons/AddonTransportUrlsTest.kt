package com.nuvio.app.features.addons

import kotlin.test.Test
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
}
