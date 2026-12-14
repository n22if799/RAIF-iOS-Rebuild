package com.nuvio.app.features.addons

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull

internal data class BuiltinAddonSource(
    val id: String,
    val name: String,
    val manifestUrl: String,
    val category: String,
    val enabledByDefault: Boolean,
)

internal object BuiltinAddonRegistry {
    const val REMOTE_URL =
        "https://raw.githubusercontent.com/n22if799/RAIF-iOS-Rebuild/raif/upstream-base/config/addon-registry.json"

    val fallbackSources = listOf(
        BuiltinAddonSource("stremio-cinemeta", "Cinemeta", "https://v3-cinemeta.strem.io/manifest.json", "catalog", true),
        BuiltinAddonSource("stremio-anime-kitsu", "Anime Kitsu", "https://anime-kitsu.strem.fun/manifest.json", "catalog", true),
        BuiltinAddonSource("stremio-opensubtitles-v3", "OpenSubtitles v3", "https://opensubtitles-v3.strem.io/manifest.json", "subtitles", true),
        BuiltinAddonSource("stremio-public-domain", "Public Domain Movies", "https://caching.stremio.net/publicdomainmovies.now.sh/manifest.json", "catalog", true),
        BuiltinAddonSource("stremio-torrentio", "Torrentio", "https://torrentio.strem.fun/manifest.json", "torrent", false),
        BuiltinAddonSource("stremio-torrentclaw", "TorrentClaw", "https://torrentclaw.com/api/stremio/manifest.json", "torrent", false),
    )

    suspend fun fetchRemote(): List<BuiltinAddonSource> {
        val payload = httpGetTextWithHeaders(
            url = REMOTE_URL,
            headers = mapOf("Cache-Control" to "no-cache"),
        )
        return parseBuiltinAddonRegistry(payload)
    }
}

internal fun parseBuiltinAddonRegistry(payload: String): List<BuiltinAddonSource> {
    val root = Json { ignoreUnknownKeys = true }.parseToJsonElement(payload) as? JsonObject
        ?: throw IllegalArgumentException("Built-in add-on registry must be a JSON object")
    val schemaVersion = (root["schemaVersion"] as? JsonPrimitive)?.intOrNull
    require(schemaVersion == 1) { "Unsupported built-in add-on registry version" }
    val sourceArray = root["sources"] as? JsonArray
        ?: throw IllegalArgumentException("Built-in add-on registry is missing sources")

    val sources = sourceArray.mapNotNull { element ->
        val item = element as? JsonObject ?: return@mapNotNull null
        val id = item.string("id") ?: return@mapNotNull null
        val name = item.string("name") ?: return@mapNotNull null
        val manifestUrl = item.string("manifestUrl") ?: return@mapNotNull null
        val category = item.string("category") ?: "stream"
        val enabled = item.boolean("enabledByDefault") ?: false
        if (!id.matches(Regex("[a-z0-9][a-z0-9._-]{0,63}"))) return@mapNotNull null
        if (!manifestUrl.startsWith("https://", ignoreCase = true)) return@mapNotNull null
        if (!manifestUrl.substringBefore('?').endsWith("/manifest.json")) return@mapNotNull null
        if (!isValidAddonManifestUrl(manifestUrl)) return@mapNotNull null
        BuiltinAddonSource(id, name, manifestUrl, category, enabled)
    }

    require(sources.isNotEmpty()) { "Built-in add-on registry contains no valid sources" }
    require(sources.map { it.id }.distinct().size == sources.size) {
        "Built-in add-on registry contains duplicate source IDs"
    }
    require(sources.map { it.manifestUrl }.distinct().size == sources.size) {
        "Built-in add-on registry contains duplicate manifest URLs"
    }
    require(sources.size <= 100) { "Built-in add-on registry exceeds the source limit" }
    return sources
}

private fun JsonObject.string(name: String): String? =
    (this[name] as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull?.takeIf { it.isNotBlank() }

private fun JsonObject.boolean(name: String): Boolean? =
    (this[name] as? JsonPrimitive)?.booleanOrNull

internal fun mergeBuiltinAddonSources(
    installed: List<ManagedAddon>,
    sources: List<BuiltinAddonSource>,
): List<ManagedAddon> {
    val currentRegistryIds = sources.mapTo(mutableSetOf()) { it.id }
    val merged = installed.map { addon ->
        if (addon.isBuiltIn && (addon.registryId == null || addon.registryId !in currentRegistryIds)) {
            addon.copy(isBuiltIn = false, registryId = null)
        } else addon
    }.toMutableList()

    sources.forEach { source ->
        val indexById = merged.indexOfFirst { it.registryId == source.id }
        val indexByUrl = merged.indexOfFirst { it.manifestUrl == source.manifestUrl }
        val index = if (indexById >= 0) indexById else indexByUrl
        if (index >= 0) {
            val current = merged[index]
            val urlChanged = current.manifestUrl != source.manifestUrl
            merged[index] = current.copy(
                manifestUrl = source.manifestUrl,
                manifest = if (urlChanged) null else current.manifest,
                isRefreshing = if (urlChanged) current.enabled else current.isRefreshing,
                errorMessage = if (urlChanged) null else current.errorMessage,
                isBuiltIn = true,
                registryId = source.id,
            )
        } else {
            merged += ManagedAddon(
                manifestUrl = source.manifestUrl,
                enabled = source.enabledByDefault,
                isRefreshing = true,
                isBuiltIn = true,
                registryId = source.id,
            )
        }
    }
    return merged
}