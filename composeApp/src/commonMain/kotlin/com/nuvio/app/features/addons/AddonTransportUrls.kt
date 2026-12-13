package com.nuvio.app.features.addons

import com.nuvio.app.features.usenet.httpUrlOrNull

internal fun addonTransportBaseUrl(manifestUrl: String): String =
    manifestUrl.substringBefore("?").removeSuffix("/manifest.json")

internal fun buildAddonResourceUrl(
    manifestUrl: String,
    resource: String,
    type: String,
    id: String,
    extraPathSegment: String? = null,
): String {
    // Encode every dynamic component as exactly one path segment.
    val encodedResource = resource.encodeAddonPathSegment()
    val encodedType = type.encodeAddonPathSegment()
    val encodedId = id.encodeAddonPathSegment()
    val encodedExtra = extraPathSegment?.takeIf { it.isNotEmpty() }?.encodeAddonPathSegment()
    val baseUrl = addonTransportBaseUrl(manifestUrl)
    val query = manifestUrl.substringAfter("?", "").let { query ->
        if (query.isBlank()) "" else "?$query"
    }
    val resourceUrl = if (extraPathSegment.isNullOrEmpty()) {
        "$baseUrl/$encodedResource/$encodedType/$encodedId.json"
    } else {
        "$baseUrl/$encodedResource/$encodedType/$encodedId/$encodedExtra.json"
    }
    return resourceUrl + query
}


internal fun String.encodeAddonPathSegment(): String {
    val segment = this
    return buildString {
        encodeToByteArray().forEach { byte ->
            val value = byte.toInt() and 0xFF
            val char = value.toChar()
            if (
                segment != "." && segment != ".." &&
                (char in 'a'..'z' ||
                char in 'A'..'Z' ||
                char in '0'..'9' ||
                char == '-' ||
                char == '_' ||
                char == '.' ||
                char == '~')
            ) {
                append(char)
            } else {
                append('%')
                append(ADDON_URL_HEX[value shr 4])
                append(ADDON_URL_HEX[value and 0x0F])
            }
        }
    }
}

private const val ADDON_URL_HEX = "0123456789ABCDEF"

/** Accept only valid HTTP(S) add-on manifest URLs without embedded credentials. */
internal fun isValidAddonManifestUrl(value: String): Boolean {
    val url = httpUrlOrNull(value) ?: return false
    return url.user.isNullOrEmpty() && url.password.isNullOrEmpty()
}
