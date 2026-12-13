package com.nuvio.app.features.addons

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith

class AddonManifestParserTest {
    @Test
    fun malformedOptionalManifestEntriesAreSkipped() {
        val manifest = AddonManifestParser.parse(
            manifestUrl = "https://addon.example/manifest.json",
            payload = """
                {
                  "id": "test.addon",
                  "name": "Test Addon",
                  "version": "1.0.0",
                  "types": ["movie", {"bad": true}, "series"],
                  "resources": [
                    "catalog",
                    null,
                    [],
                    {"name": "stream", "types": ["movie", 42]},
                    {"name": ["invalid"]}
                  ],
                  "catalogs": [
                    null,
                    {"type": "movie"},
                    {"type": "movie", "id": "popular", "extra": [null, {}, {"name": "genre", "options": ["action", false]}]}
                  ],
                  "behaviorHints": ["wrong-shape"]
                }
            """.trimIndent(),
        )

        assertEquals(listOf("movie", "series"), manifest.types)
        assertEquals(listOf("catalog", "stream"), manifest.resources.map { it.name })
        assertEquals(listOf("popular"), manifest.catalogs.map { it.id })
        assertEquals(listOf("genre"), manifest.catalogs.single().extra.map { it.name })
        assertEquals(listOf("action"), manifest.catalogs.single().extra.single().options)
    }

    @Test
    fun missingRequiredFieldsReturnReadableValidationError() {
        val error = assertFailsWith<IllegalArgumentException> {
            AddonManifestParser.parse(
                manifestUrl = "https://addon.example/manifest.json",
                payload = """{"id":"test.addon","version":"1.0.0"}""",
            )
        }
        assertEquals("Missing required add-on manifest field: name", error.message)
    }
}
