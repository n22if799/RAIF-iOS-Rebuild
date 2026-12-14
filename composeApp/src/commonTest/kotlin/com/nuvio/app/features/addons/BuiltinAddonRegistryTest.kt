package com.nuvio.app.features.addons

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.assertFailsWith

class BuiltinAddonRegistryTest {
    @Test
    fun parsesOnlyValidHttpsManifestEntries() {
        val sources = parseBuiltinAddonRegistry(
            """
            {
              "schemaVersion": 1,
              "sources": [
                {"id":"safe-addon","name":"Safe","manifestUrl":"https://safe.example/manifest.json","category":"stream","enabledByDefault":true},
                {"id":"insecure-addon","name":"Insecure","manifestUrl":"http://unsafe.example/manifest.json","enabledByDefault":true},
                {"id":"credential-addon","name":"Credential","manifestUrl":"https://user:pass@unsafe.example/manifest.json","enabledByDefault":true}
              ]
            }
            """.trimIndent(),
        )
        assertEquals(listOf("safe-addon"), sources.map { it.id })
        assertTrue(sources.single().enabledByDefault)
    }

    @Test
    fun rejectsDuplicateIdsAndUnsupportedSchemaVersions() {
        val duplicate = """
            {"schemaVersion":1,"sources":[
              {"id":"same","name":"A","manifestUrl":"https://a.example/manifest.json"},
              {"id":"same","name":"B","manifestUrl":"https://b.example/manifest.json"}
            ]}
        """.trimIndent()
        assertFailsWith<IllegalArgumentException> { parseBuiltinAddonRegistry(duplicate) }
        assertFailsWith<IllegalArgumentException> {
            parseBuiltinAddonRegistry("""{"schemaVersion":2,"sources":[]}""")
        }
    }

    @Test
    fun registryUrlChangePreservesUserChoiceAndStableIdentity() {
        val old = ManagedAddon(
            manifestUrl = "https://old.example/manifest.json",
            userSetName = "My source",
            enabled = false,
            isBuiltIn = true,
            registryId = "stable-source",
        )
        val merged = mergeBuiltinAddonSources(
            installed = listOf(old),
            sources = listOf(BuiltinAddonSource("stable-source", "New source", "https://new.example/manifest.json", "stream", true)),
        )
        assertEquals(1, merged.size)
        assertEquals("https://new.example/manifest.json", merged.single().manifestUrl)
        assertEquals("My source", merged.single().userSetName)
        assertFalse(merged.single().enabled)
        assertTrue(merged.single().isBuiltIn)
        assertNull(merged.single().manifest)
        assertEquals("stable-source", merged.single().registryId)
    }

    @Test
    fun removedRegistryEntryRemainsInstalledAsUserManagedSource() {
        val old = ManagedAddon(
            manifestUrl = "https://old.example/manifest.json",
            isBuiltIn = true,
            registryId = "removed-source",
        )
        val merged = mergeBuiltinAddonSources(listOf(old), emptyList())
        assertEquals(1, merged.size)
        assertFalse(merged.single().isBuiltIn)
        assertNull(merged.single().registryId)
    }
}