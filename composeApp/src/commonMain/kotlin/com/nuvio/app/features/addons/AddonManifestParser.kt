package com.nuvio.app.features.addons

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject

internal object AddonManifestParser {
    private val json = Json {
        ignoreUnknownKeys = true
    }

    fun parse(
        manifestUrl: String,
        payload: String,
    ): AddonManifest {
        val root = json.parseToJsonElement(payload).jsonObject
        val defaultTypes = root.stringList("types")
        val defaultPrefixes = root.stringList("idPrefixes")

        return AddonManifest(
            id = root.requiredString("id"),
            name = root.requiredString("name"),
            description = root.optionalString("description").orEmpty(),
            version = root.requiredString("version"),
            logoUrl = root.optionalString("logo")?.resolveAgainstManifest(manifestUrl),
            resources = root.resources(defaultTypes, defaultPrefixes),
            types = defaultTypes,
            idPrefixes = defaultPrefixes,
            catalogs = root.catalogs(),
            behaviorHints = root.behaviorHints(),
            transportUrl = manifestUrl,
        )
    }

    private fun JsonObject.resources(
        defaultTypes: List<String>,
        defaultPrefixes: List<String>,
    ): List<AddonResource> =
        array("resources").mapNotNull { resource ->
            when (resource) {
                is JsonPrimitive -> resource.takeIf { it.isString }
                    ?.contentOrNull?.takeIf { it.isNotBlank() }
                    ?.let { name -> AddonResource(name = name, types = defaultTypes, idPrefixes = defaultPrefixes) }
                is JsonObject -> resource.optionalString("name")
                    ?.takeIf { it.isNotBlank() }
                    ?.let { name ->
                        AddonResource(
                            name = name,
                            types = resource.stringList("types").ifEmpty { defaultTypes },
                            idPrefixes = resource.stringList("idPrefixes").ifEmpty { defaultPrefixes },
                        )
                    }
                else -> null
            }
        }

    private fun JsonObject.catalogs(): List<AddonCatalog> =
        array("catalogs").mapNotNull { catalogElement ->
            val catalog = catalogElement as? JsonObject ?: return@mapNotNull null
            val type = catalog.optionalString("type")?.takeIf { it.isNotBlank() } ?: return@mapNotNull null
            val id = catalog.optionalString("id")?.takeIf { it.isNotBlank() } ?: return@mapNotNull null
            AddonCatalog(
                type = type,
                id = id,
                name = catalog.optionalString("name").orEmpty().ifBlank { id },
                extra = catalog.array("extra").mapNotNull { extraElement ->
                    val extra = extraElement as? JsonObject ?: return@mapNotNull null
                    extra.optionalString("name")?.takeIf { it.isNotBlank() }?.let { name ->
                        AddonExtraProperty(
                            name = name,
                            isRequired = extra.boolean("isRequired"),
                            options = extra.stringList("options"),
                            optionsLimit = extra.int("optionsLimit"),
                        )
                    }
                },
            )
        }

    private fun JsonObject.behaviorHints(): AddonBehaviorHints {
        val hints = this["behaviorHints"] as? JsonObject ?: return AddonBehaviorHints()
        return AddonBehaviorHints(
            configurable = hints.boolean("configurable"),
            configurationRequired = hints.boolean("configurationRequired"),
            adult = hints.boolean("adult"),
            p2p = hints.boolean("p2p"),
        )
    }

    private fun JsonObject.requiredString(name: String): String =
        optionalString(name)?.takeIf { it.isNotBlank() }
            ?: throw IllegalArgumentException("Missing required add-on manifest field: $name")

    private fun JsonObject.optionalString(name: String): String? =
        (this[name] as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull

    private fun JsonObject.stringList(name: String): List<String> =
        array(name).mapNotNull { element ->
            (element as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull?.takeIf { it.isNotBlank() }
        }

    private fun JsonObject.array(name: String): JsonArray =
        (this[name] as? JsonArray) ?: JsonArray(emptyList())

    private fun JsonObject.boolean(name: String): Boolean =
        (this[name] as? JsonPrimitive)?.booleanOrNull == true

    private fun JsonObject.int(name: String): Int? =
        (this[name] as? JsonPrimitive)?.intOrNull
}

private fun String.resolveAgainstManifest(manifestUrl: String): String =
    when {
        startsWith("http://") || startsWith("https://") || startsWith("data:") -> this
        startsWith("//") -> "https:$this"
        else -> {
            val manifestBase = manifestUrl.substringBefore("?").substringBeforeLast('/', "")
            if (startsWith('/')) {
                val origin = manifestBase.substringBefore("/", missingDelimiterValue = manifestBase)
                val schemeAndHost = if (origin.contains("://")) {
                    val scheme = origin.substringBefore("://")
                    val host = manifestBase.substringAfter("://").substringBefore("/")
                    "$scheme://$host"
                } else {
                    manifestBase
                }
                "$schemeAndHost$this"
            } else {
                "$manifestBase/$this"
            }
        }
    }
