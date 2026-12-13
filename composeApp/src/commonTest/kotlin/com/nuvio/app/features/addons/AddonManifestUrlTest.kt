package com.nuvio.app.features.addons

import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class AddonManifestUrlTest {
    @Test
    fun acceptsHttpManifestUrlsWithoutEmbeddedCredentials() {
        assertTrue(isSafeAddonManifestUrl("https://addons.example/manifest.json"))
        assertTrue(isSafeAddonManifestUrl("http://127.0.0.1:8080/manifest.json"))
        assertTrue(isSafeAddonManifestUrl("https://addons.example/manifest.json?key=private-query-token"))
    }

    @Test
    fun rejectsUnsafeOrMalformedManifestUrls() {
        assertFalse(isSafeAddonManifestUrl("javascript:alert(1)"))
        assertFalse(isSafeAddonManifestUrl("file:///tmp/manifest.json"))
        assertFalse(isSafeAddonManifestUrl("ftp://addons.example/manifest.json"))
        assertFalse(isSafeAddonManifestUrl("https://user:password@addons.example/manifest.json"))
        assertFalse(isSafeAddonManifestUrl("https://addons.example:99999/manifest.json"))
        assertFalse(isSafeAddonManifestUrl("https://bad host/manifest.json"))
        assertFalse(isSafeAddonManifestUrl("https://addons.example/manifest.json#fragment"))
    }
}
