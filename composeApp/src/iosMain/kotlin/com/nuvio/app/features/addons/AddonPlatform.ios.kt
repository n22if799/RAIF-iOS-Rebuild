package com.nuvio.app.features.addons

import com.nuvio.app.core.build.AppVersionConfig
import com.nuvio.app.core.network.API_RESPONSE_MAX_BYTES
import com.nuvio.app.core.network.readBoundedResponseBody
import com.nuvio.app.core.network.readBoundedResponseBytes
import io.ktor.client.HttpClient
import io.ktor.client.engine.darwin.Darwin
import io.ktor.client.plugins.HttpTimeout
import io.ktor.client.plugins.defaultRequest
import io.ktor.client.request.accept
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.request.post
import io.ktor.client.request.request
import io.ktor.client.request.setBody
import io.ktor.client.request.url
import io.ktor.client.statement.HttpResponse
import io.ktor.client.statement.bodyAsChannel
import io.ktor.http.ContentType
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpMethod
import io.ktor.http.isSuccess
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.network_empty_response_body
import nuvio.composeapp.generated.resources.network_request_failed_http
import org.jetbrains.compose.resources.getString
import platform.Foundation.NSUserDefaults

actual object AddonStorage {
    private const val addonUrlsKey = "installed_manifest_urls"
    private const val addonEnabledStatesKey = "installed_manifest_enabled_states"
    private const val builtinAddonMappingsKey = "builtin_addon_registry_mappings"

    actual fun loadInstalledAddonUrls(profileId: Int): List<String> =
        NSUserDefaults.standardUserDefaults
            .stringForKey("${addonUrlsKey}_$profileId")
            .orEmpty()
            .lineSequence()
            .map { it.trim() }
            .filter { it.isNotEmpty() }
            .toList()

    actual fun saveInstalledAddonUrls(profileId: Int, urls: List<String>) {
        NSUserDefaults.standardUserDefaults.setObject(
            urls.joinToString(separator = "\n"),
            forKey = "${addonUrlsKey}_$profileId",
        )
    }

    actual fun loadAddonEnabledStates(profileId: Int): Map<String, Boolean> =
        NSUserDefaults.standardUserDefaults
            .stringForKey("${addonEnabledStatesKey}_$profileId")
            .orEmpty()
            .lineSequence()
            .mapNotNull(::parseEnabledStateLine)
            .toMap()

    actual fun saveAddonEnabledStates(profileId: Int, states: Map<String, Boolean>) {
        val payload = states.entries.joinToString(separator = "\n") { (url, enabled) ->
            "$url\t$enabled"
        }
        NSUserDefaults.standardUserDefaults.setObject(
            payload,
            forKey = "${addonEnabledStatesKey}_$profileId",
        )
    }

    actual fun loadBuiltinAddonMappings(profileId: Int): Map<String, String> =
        NSUserDefaults.standardUserDefaults
            .stringForKey("${builtinAddonMappingsKey}_$profileId")
            .orEmpty()
            .lineSequence()
            .mapNotNull(::parseBuiltinAddonMappingLine)
            .toMap()

    actual fun saveBuiltinAddonMappings(profileId: Int, mappings: Map<String, String>) {
        val payload = mappings.entries.joinToString(separator = "\n") { (id, url) ->
            "$id\t$url"
        }
        NSUserDefaults.standardUserDefaults.setObject(
            payload,
            forKey = "${builtinAddonMappingsKey}_$profileId",
        )
    }
}

private fun parseBuiltinAddonMappingLine(line: String): Pair<String, String>? {
    val id = line.substringBefore("\t").trim().takeIf { it.isNotEmpty() } ?: return null
    val url = line.substringAfter("\t", "").trim().takeIf { it.isNotEmpty() } ?: return null
    return id to url
}

private fun parseEnabledStateLine(line: String): Pair<String, Boolean>? {
    val url = line.substringBefore("\t").trim().takeIf { it.isNotEmpty() } ?: return null
    val rawEnabled = line.substringAfter("\t", "true").trim().lowercase()
    val enabled = when (rawEnabled) {
        "false" -> false
        else -> true
    }
    return url to enabled
}

private fun createAddonHttpClient(followRedirects: Boolean): HttpClient =
    HttpClient(Darwin) {
        this.followRedirects = followRedirects
        install(HttpTimeout) {
            requestTimeoutMillis = 60_000
            connectTimeoutMillis = 60_000
            socketTimeoutMillis = 60_000
        }
        expectSuccess = false
        defaultRequest {
            // Identify the RAIF client consistently across Stremio add-on requests.
            header(HttpHeaders.UserAgent, "RAIF/${AppVersionConfig.VERSION_NAME.ifBlank { "dev" }}")
        }
    }

private val addonHttpClient = createAddonHttpClient(followRedirects = true)
private val addonHttpNoRedirectClient = createAddonHttpClient(followRedirects = false)

private suspend fun readAddonResponseText(response: HttpResponse): String {
    val payload = readBoundedResponseBody(
        channel = response.bodyAsChannel(),
        contentLength = response.headers[HttpHeaders.ContentLength]?.toLongOrNull(),
        maxBytes = API_RESPONSE_MAX_BYTES,
    )
    if (!response.status.isSuccess()) {
        error(getString(Res.string.network_request_failed_http, response.status.value))
    }
    if (payload.isBlank()) {
        throw IllegalStateException(getString(Res.string.network_empty_response_body))
    }
    return payload
}

actual suspend fun httpGetText(url: String): String =
    addonHttpClient
        .get(url) {
            accept(ContentType.Application.Json)
        }
        .let { response -> readAddonResponseText(response) }

actual suspend fun httpPostJson(url: String, body: String): String =
    addonHttpClient
        .post(url) {
            accept(ContentType.Application.Json)
            header(HttpHeaders.ContentType, ContentType.Application.Json.toString())
            setBody(body)
        }
        .let { response -> readAddonResponseText(response) }

actual suspend fun httpGetTextWithHeaders(
    url: String,
    headers: Map<String, String>,
): String =
    addonHttpClient
        .get(url) {
            accept(ContentType.Application.Json)
            headers.forEach { (key, value) ->
                header(key, value)
            }
        }
        .let { response -> readAddonResponseText(response) }

actual suspend fun httpPostJsonWithHeaders(
    url: String,
    body: String,
    headers: Map<String, String>,
): String =
    addonHttpClient
        .post(url) {
            accept(ContentType.Application.Json)
            header(HttpHeaders.ContentType, ContentType.Application.Json.toString())
            headers.forEach { (key, value) ->
                header(key, value)
            }
            setBody(body)
        }
        .let { response -> readAddonResponseText(response) }

actual suspend fun httpRequestRaw(
    method: String,
    url: String,
    headers: Map<String, String>,
    body: String,
    followRedirects: Boolean,
    maxResponseBodyBytes: Int,
    bodyBytes: ByteArray?,
): RawHttpResponse =
    (if (followRedirects) addonHttpClient else addonHttpNoRedirectClient)
        .request {
            url(url)
            this.method = HttpMethod.parse(method.uppercase())
            headers.forEach { (key, value) ->
                header(key, value)
            }
            if (this.method == HttpMethod.Post || this.method == HttpMethod.Put || this.method == HttpMethod.Patch) {
                setBody(bodyBytes ?: body)
            }
        }
        .let { response ->
            val receivedBytes = readBoundedResponseBytes(
                channel = response.bodyAsChannel(),
                contentLength = response.headers[HttpHeaders.ContentLength]?.toLongOrNull(),
                maxBytes = maxResponseBodyBytes.coerceAtLeast(0),
            )
            val limitedBytes = receivedBytes.copyOf(minOf(receivedBytes.size, maxResponseBodyBytes.coerceAtLeast(0)))
            val decoded = limitedBytes.decodeToString()
            RawHttpResponse(
                status = response.status.value,
                statusText = response.status.description,
                url = response.call.request.url.toString(),
                body = if (receivedBytes.size > limitedBytes.size) "$decoded\n...[truncated]" else decoded,
                bodyBytes = limitedBytes,
                headers = response.headers.entries().associate { (name, values) ->
                    name.lowercase() to values.joinToString(",")
                },
            )
        }
