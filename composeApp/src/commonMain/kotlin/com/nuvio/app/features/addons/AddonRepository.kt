package com.nuvio.app.features.addons

import co.touchlab.kermit.Logger
import com.nuvio.app.core.auth.AuthRepository
import com.nuvio.app.core.auth.AuthState
import com.nuvio.app.core.network.SupabaseProvider
import com.nuvio.app.core.sync.putSyncOriginClientId
import com.nuvio.app.core.time.EpisodeReleaseDatePlatform
import com.nuvio.app.features.profiles.ProfileRepository
import io.github.jan.supabase.postgrest.postgrest
import io.github.jan.supabase.postgrest.query.Order
import io.github.jan.supabase.postgrest.rpc
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.getAndUpdate
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.encodeToJsonElement
import kotlinx.serialization.json.put
import nuvio.composeapp.generated.resources.*
import org.jetbrains.compose.resources.getString

@Serializable
private data class AddonRow(
    val url: String,
    val name: String? = null,
    val enabled: Boolean = true,
    @SerialName("sort_order") val sortOrder: Int = 0,
)

@Serializable
private data class AddonPushItem(
    val url: String,
    val name: String = "",
    val enabled: Boolean = true,
    @SerialName("sort_order") val sortOrder: Int = 0,
)

private const val ADDON_PUSH_DEBOUNCE_MS = 500L
private const val ADDON_AUTO_REFRESH_INTERVAL_MS = 6 * 60 * 60 * 1_000L

internal fun shouldPushAddonsToServer(authState: AuthState): Boolean =
    authState is AuthState.Authenticated && !authState.isAnonymous

object AddonRepository {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val log = Logger.withTag("AddonRepository")
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    private val _uiState = MutableStateFlow(AddonsUiState())
    val uiState: StateFlow<AddonsUiState> = _uiState.asStateFlow()

    private var initialized = false
    private var currentProfileId: Int = 1
    private val activeRefreshJobs = AddonRefreshJobs()
    private val pushJobsByProfile = mutableMapOf<Int, Job>()
    private var builtinSources: List<BuiltinAddonSource> = emptyList()
    private var lastBuiltinRegistryRefreshAtMs = 0L
    private var lastManifestRefreshAtMs = 0L
    private var automaticRefreshJob: Job? = null

    fun initialize() {
        val effectiveProfileId = resolveEffectiveProfileId(ProfileRepository.activeProfileId)
        if (initialized) return
        initialized = true
        currentProfileId = effectiveProfileId
        log.d { "initialize() — loading local addons for profile $currentProfileId" }

        val storedUrls = dedupeManifestUrls(AddonStorage.loadInstalledAddonUrls(currentProfileId))
        val enabledByUrl = loadLocalEnabledStates()
        val builtinIdByUrl = AddonStorage.loadBuiltinAddonMappings(currentProfileId)
            .entries.associate { (id, url) -> ensureManifestSuffix(url) to id }
        val existingByUrl = _uiState.value.addons.associateBy(ManagedAddon::manifestUrl)

        _uiState.value = AddonsUiState(
            addons = storedUrls.map { manifestUrl ->
                val pending = existingByUrl[manifestUrl].toPendingAddon(
                    manifestUrl = manifestUrl,
                    enabled = enabledByUrl[manifestUrl],
                )
                val registryId = builtinIdByUrl[manifestUrl]
                pending.copy(isBuiltIn = registryId != null, registryId = registryId)
            },
        )

        storedUrls.forEach { manifestUrl ->
            val addon = _uiState.value.addons.firstOrNull { it.manifestUrl == manifestUrl }
            if (addon?.enabled == true && addon.manifest == null) {
                refreshAddon(manifestUrl, forceRefresh = true)
            }
        }
        lastManifestRefreshAtMs = EpisodeReleaseDatePlatform.nowEpochMs()
        scope.launch { refreshBuiltinRegistry(force = true) }
        if (automaticRefreshJob?.isActive != true) {
            automaticRefreshJob = scope.launch {
                while (true) {
                    delay(ADDON_AUTO_REFRESH_INTERVAL_MS)
                    refreshAllIfStale()
                }
            }
        }
    }
    fun onProfileChanged(profileId: Int) {
        val effectiveProfileId = resolveEffectiveProfileId(profileId)
        if (effectiveProfileId == currentProfileId && initialized) return
        activeRefreshJobs.cancelAll()
        currentProfileId = effectiveProfileId
        initialized = false

        val urls = dedupeManifestUrls(AddonStorage.loadInstalledAddonUrls(currentProfileId))
        val enabledByUrl = loadLocalEnabledStates()
        val builtinIdByUrl = AddonStorage.loadBuiltinAddonMappings(currentProfileId)
            .entries.associate { (id, url) -> ensureManifestSuffix(url) to id }
        _uiState.value = AddonsUiState(
            addons = urls.map { url ->
                val registryId = builtinIdByUrl[url]
                ManagedAddon(
                    manifestUrl = url,
                    enabled = enabledByUrl[url] ?: true,
                    isBuiltIn = registryId != null,
                    registryId = registryId,
                )
            },
        )
        urls.forEach { url ->
            if (_uiState.value.addons.any { it.manifestUrl == url && it.enabled }) {
                refreshAddon(url, forceRefresh = true)
            }
        }
        lastManifestRefreshAtMs = EpisodeReleaseDatePlatform.nowEpochMs()
        scope.launch { refreshBuiltinRegistry(force = true) }
    }

    fun clearLocalState() {
        activeRefreshJobs.cancelAll()
        pushJobsByProfile.values.forEach(Job::cancel)
        pushJobsByProfile.clear()
        currentProfileId = 1
        initialized = false
        _uiState.value = AddonsUiState()
        lastManifestRefreshAtMs = 0L
        lastBuiltinRegistryRefreshAtMs = 0L
    }

    suspend fun pullFromServer(profileId: Int) {
        currentProfileId = resolveEffectiveProfileId(profileId)
        log.i { "pullFromServer() — profileId=$profileId, initialized=$initialized" }
        runCatching {
            val rows = SupabaseProvider.client.postgrest
                .from("addons")
                .select {
                    filter { eq("profile_id", currentProfileId) }
                    order("sort_order", Order.ASCENDING)
                }
                .decodeList<AddonRow>()

            val rowsByUrl = linkedMapOf<String, AddonRow>()
            rows.forEach { row ->
                val manifestUrl = ensureManifestSuffix(row.url)
                if (!rowsByUrl.containsKey(manifestUrl)) {
                    rowsByUrl[manifestUrl] = row.copy(url = manifestUrl)
                }
            }

            val urls = rowsByUrl.keys.toList()
            log.i { "pullFromServer() — server returned ${rows.size} addons" }

            val existingByUrl = _uiState.value.addons.associateBy(ManagedAddon::manifestUrl)
            val serverAddons = urls.map { url ->
                val row = rowsByUrl[url]
                existingByUrl[url].toPendingAddon(
                    manifestUrl = url,
                    userSetName = row?.name?.takeIf { it.isNotBlank() },
                    enabled = row?.enabled,
                )
            }
            val serverUrls = urls.toSet()
            val localBuiltinAddons = existingByUrl.values.filter { addon ->
                (addon.isBuiltIn || addon.registryId != null) && addon.manifestUrl !in serverUrls
            }
            _uiState.value = AddonsUiState(
                addons = serverAddons + localBuiltinAddons,
            )
            restoreBuiltinRegistryIds()
            if (builtinSources.isNotEmpty()) applyBuiltinSources(builtinSources)
            persist()
            urls.forEach { url ->
                val existing = existingByUrl[url]
                val addon = _uiState.value.addons.firstOrNull { it.manifestUrl == url }
                if (addon?.enabled == true && (existing == null || (addon.manifest == null && !addon.isRefreshing))) {
                    refreshAddon(url)
                }
            }
            initialized = true
            log.i { "pullFromServer() — applied ${urls.size} addons to state" }
        }.onFailure { e ->
            // Do not turn structured cancellation into a successful sync completion.
            if (e is CancellationException) throw e
            log.e(e) { "pullFromServer() — FAILED" }
        }
    }

    suspend fun awaitManifestsLoaded() {
        if (_uiState.value.addons.isEmpty()) return
        uiState.first { state ->
            state.addons.isEmpty() ||
                state.addons.any { it.manifest != null } ||
                state.addons.none { it.isRefreshing }
        }
    }

    private val _pendingTrackingConsent = MutableStateFlow<AddonManifest?>(null)
    val pendingTrackingConsent: StateFlow<AddonManifest?> = _pendingTrackingConsent.asStateFlow()

    fun requestTrackingConsent(manifest: AddonManifest) {
        _pendingTrackingConsent.value = manifest
    }

    fun dismissTrackingConsent() {
        _pendingTrackingConsent.value = null
    }

    suspend fun installWithTrackingConsent(manifest: AddonManifest): AddAddonResult {
        _pendingTrackingConsent.value = null
        if (isUsingPrimaryAddonsFromSecondaryProfile()) {
            return AddAddonResult.Error(getString(Res.string.profile_primary_addons_required))
        }
        if (_uiState.value.addons.any { it.manifestUrl == manifest.transportUrl }) {
            return AddAddonResult.Error(getString(Res.string.addon_already_installed))
        }
        return installManifest(manifest.transportUrl, manifest)
    }

    suspend fun addAddon(rawUrl: String): AddAddonResult {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) {
            return AddAddonResult.Error(getString(Res.string.profile_primary_addons_required))
        }
        log.i { "addAddon() — validating add-on manifest URL" }
        val manifestUrl = try {
            normalizeManifestUrl(rawUrl)
        } catch (error: IllegalArgumentException) {
            return AddAddonResult.Error(error.message ?: getString(Res.string.addon_invalid_url))
        }

        if (_uiState.value.addons.any { it.manifestUrl == manifestUrl }) {
            return AddAddonResult.Error(getString(Res.string.addon_already_installed))
        }

        val manifest = try {
            withContext(Dispatchers.Default) {
                val payload = fetchAddonResponseText(manifestUrl)
                AddonManifestParser.parse(
                    manifestUrl = manifestUrl,
                    payload = payload,
                )
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (error: Throwable) {
            return AddAddonResult.Error(error.message ?: getString(Res.string.addon_load_manifest_failed))
        }

        if (manifest.isTrackingAddon) {
            return AddAddonResult.TrackingConsentRequired(manifest)
        }
        return installManifest(manifestUrl, manifest)
    }

    private fun installManifest(manifestUrl: String, manifest: AddonManifest): AddAddonResult {
        _uiState.update { current ->
            current.copy(
                addons = current.addons + ManagedAddon(
                    manifestUrl = manifestUrl,
                    manifest = manifest,
                    isRefreshing = false,
                    errorMessage = null,
                ),
            )
        }
        persist()
        pushToServer()
        return AddAddonResult.Success(manifest)
    }

    fun removeAddon(manifestUrl: String) {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) return
        if (_uiState.value.addons.any { it.manifestUrl == manifestUrl && it.isBuiltIn }) return
        log.i { "removeAddon() — $manifestUrl" }
        var changed = false
        _uiState.update { current ->
            val updatedAddons = current.addons.filterNot { it.manifestUrl == manifestUrl }
            changed = updatedAddons.size != current.addons.size
            if (changed) current.copy(addons = updatedAddons) else current
        }
        if (!changed) return
        persist()
        pushToServer()
    }

    fun moveAddon(fromIndex: Int, toIndex: Int): Boolean {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) return false
        var changed = false
        _uiState.update { current ->
            val addons = current.addons
            if (
                fromIndex !in addons.indices ||
                toIndex !in addons.indices ||
                fromIndex == toIndex
            ) {
                return@update current
            }

            val reordered = addons.toMutableList()
            val movingAddon = reordered.removeAt(fromIndex)
            reordered.add(toIndex, movingAddon)
            changed = true
            current.copy(addons = reordered)
        }
        if (!changed) return false
        persist()
        pushToServer()
        return true
    }

    fun setAddonEnabled(manifestUrl: String, enabled: Boolean) {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) return
        var shouldRefresh = false
        var changed = false
        _uiState.update { current ->
            current.copy(
                addons = current.addons.map { addon ->
                    if (addon.manifestUrl != manifestUrl || addon.enabled == enabled) {
                        addon
                    } else {
                        changed = true
                        shouldRefresh = enabled && addon.manifest == null && !addon.isRefreshing
                        addon.copy(enabled = enabled)
                    }
                },
            )
        }
        if (!changed) return
        persist()
        pushToServer()
        if (shouldRefresh) {
            refreshAddon(manifestUrl)
        }
    }

    fun refreshAllIfStale() {
        val now = EpisodeReleaseDatePlatform.nowEpochMs()
        if (lastBuiltinRegistryRefreshAtMs == 0L ||
            now - lastBuiltinRegistryRefreshAtMs >= ADDON_AUTO_REFRESH_INTERVAL_MS
        ) {
            scope.launch { refreshBuiltinRegistry(force = false) }
        }
        if (lastManifestRefreshAtMs == 0L ||
            now - lastManifestRefreshAtMs >= ADDON_AUTO_REFRESH_INTERVAL_MS
        ) {
            lastManifestRefreshAtMs = now
            refreshAll()
        }
    }

    private suspend fun refreshBuiltinRegistry(force: Boolean) {
        val now = EpisodeReleaseDatePlatform.nowEpochMs()
        if (!force && lastBuiltinRegistryRefreshAtMs != 0L &&
            now - lastBuiltinRegistryRefreshAtMs < ADDON_AUTO_REFRESH_INTERVAL_MS
        ) return

        var remoteRegistryLoaded = false
        val sources = try {
            BuiltinAddonRegistry.fetchRemote().also { remoteRegistryLoaded = true }
        } catch (error: CancellationException) {
            throw error
        } catch (error: Throwable) {
            log.w(error) { "Built-in source registry refresh failed; using bundled fallback" }
            BuiltinAddonRegistry.fallbackSources
        }
        if (sources.isEmpty()) return

        builtinSources = sources
        applyBuiltinSources(sources)
        lastBuiltinRegistryRefreshAtMs = if (remoteRegistryLoaded) now else 0L
    }

    private fun applyBuiltinSources(sources: List<BuiltinAddonSource>) {
        val merged = mergeBuiltinAddonSources(_uiState.value.addons, sources)
        _uiState.value = AddonsUiState(addons = merged)
        AddonStorage.saveBuiltinAddonMappings(
            currentProfileId,
            sources.associate { it.id to it.manifestUrl },
        )
        persist()
        pushToServer()

        merged.filter { it.isBuiltIn && it.manifest == null }
            .forEach { addon -> refreshAddon(addon.manifestUrl, forceRefresh = true) }
    }

    private fun restoreBuiltinRegistryIds() {
        val idByUrl = AddonStorage.loadBuiltinAddonMappings(currentProfileId)
            .entries.associate { (id, url) -> ensureManifestSuffix(url) to id }
        _uiState.update { current ->
            current.copy(
                addons = current.addons.map { addon ->
                    val registryId = idByUrl[addon.manifestUrl]
                    addon.copy(isBuiltIn = registryId != null, registryId = registryId)
                },
            )
        }
    }
    fun refreshAll() {
        _uiState.value.addons.filter { it.enabled || it.isBuiltIn }.distinctBy { it.manifestUrl }.forEach { addon ->
            refreshAddon(
                manifestUrl = addon.manifestUrl,
                forceRefresh = true,
            )
        }
    }

    fun refreshAddon(
        manifestUrl: String,
        forceRefresh: Boolean = false,
    ) {
        val refreshJob = scope.launch(start = CoroutineStart.LAZY) {
            val context = currentCoroutineContext()
            val job = context.job
            markRefreshing(manifestUrl, job)
            val result = runCatching {
                val payload = fetchAddonResponseText(
                    url = manifestUrl,
                    forceRefresh = forceRefresh,
                )
                AddonManifestParser.parse(
                    manifestUrl = manifestUrl,
                    payload = payload,
                )
            }

            context.ensureActive()
            _uiState.update { current ->
                if (!activeRefreshJobs.isCurrent(manifestUrl, job)) return@update current
                current.copy(
                    addons = current.addons.map { addon ->
                        if (addon.manifestUrl != manifestUrl) {
                            addon
                        } else {
                            result.fold(
                                onSuccess = { manifest ->
                                    addon.copy(
                                        manifest = manifest,
                                        isRefreshing = false,
                                        errorMessage = null,
                                    )
                                },
                                onFailure = { error ->
                                    addon.copy(
                                        isRefreshing = false,
                                        errorMessage = error.message ?: getString(Res.string.addon_load_manifest_failed),
                                    )
                                },
                            )
                        }
                    },
                )
            }
        }
        activeRefreshJobs.start(manifestUrl, refreshJob)
    }

    private fun pushToServer() {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) return
        if (!shouldPushAddonsToServer(AuthRepository.state.value)) {
            log.d { "pushToServer() — skipped: registered authenticated session required" }
            return
        }
        val profileId = currentProfileId
        val addons = _uiState.value.addons
            .distinctBy { it.manifestUrl }
            .mapIndexed { index, addon ->
                AddonPushItem(
                    url = addon.manifestUrl,
                    name = addon.userSetName?.takeIf { it.isNotBlank() } ?: addon.manifest?.name ?: "",
                    enabled = addon.enabled,
                    sortOrder = index,
                )
            }
        pushJobsByProfile[profileId]?.cancel()
        var pushJob: Job? = null
        pushJob = scope.launch {
            try {
                delay(ADDON_PUSH_DEBOUNCE_MS)
                if (!shouldPushAddonsToServer(AuthRepository.state.value)) {
                    log.d { "pushToServer() — cancelled: registered authenticated session no longer active" }
                    return@launch
                }
                log.d { "pushToServer() — profileId=$profileId, pushing ${addons.size} addons" }
                val params = buildJsonObject {
                    put("p_profile_id", profileId)
                    put("p_addons", json.encodeToJsonElement(addons))
                    putSyncOriginClientId()
                }
                SupabaseProvider.client.postgrest.rpc("sync_push_addons", params)
                log.d { "pushToServer() — success" }
            } catch (error: CancellationException) {
                throw error
            } catch (error: Throwable) {
                log.e(error) { "pushToServer() — FAILED" }
            } finally {
                if (pushJobsByProfile[profileId] === pushJob) {
                    pushJobsByProfile.remove(profileId)
                }
            }
        }
        pushJobsByProfile[profileId] = pushJob
    }

    private fun markRefreshing(manifestUrl: String, job: Job) {
        _uiState.update { current ->
            if (!activeRefreshJobs.isCurrent(manifestUrl, job)) return@update current
            current.copy(
                addons = current.addons.map { addon ->
                    if (addon.manifestUrl == manifestUrl) {
                        addon.copy(
                            isRefreshing = true,
                            errorMessage = null,
                        )
                    } else {
                        addon
                    }
                },
            )
        }
    }

    private fun persist() {
        val addons = _uiState.value.addons
        AddonStorage.saveInstalledAddonUrls(
            currentProfileId,
            dedupeManifestUrls(addons.map { it.manifestUrl }),
        )
        AddonStorage.saveAddonEnabledStates(
            currentProfileId,
            addons.associate { it.manifestUrl to it.enabled },
        )
    }

    private fun loadLocalEnabledStates(): Map<String, Boolean> =
        AddonStorage.loadAddonEnabledStates(currentProfileId)
            .mapKeys { (url, _) -> ensureManifestSuffix(url) }

    private fun resolveEffectiveProfileId(profileId: Int): Int {
        val active = ProfileRepository.state.value.activeProfile
        return if (active != null && active.profileIndex != 1 && active.usesPrimaryAddons) 1 else profileId
    }

    private fun isUsingPrimaryAddonsFromSecondaryProfile(): Boolean {
        val active = ProfileRepository.state.value.activeProfile
        return active != null && active.profileIndex != 1 && active.usesPrimaryAddons
    }
}

internal class AddonRefreshJobs {
    private val active = MutableStateFlow<Map<String, Job>>(emptyMap())

    fun start(manifestUrl: String, job: Job) {
        val previous = active.getAndUpdate { jobs ->
            if (manifestUrl in jobs) jobs else jobs + (manifestUrl to job)
        }
        if (manifestUrl in previous) {
            job.cancel()
            return
        }

        job.invokeOnCompletion {
            active.update { jobs -> if (jobs[manifestUrl] === job) jobs - manifestUrl else jobs }
        }
        job.start()
    }

    fun isCurrent(manifestUrl: String, job: Job): Boolean = active.value[manifestUrl] === job

    fun cancelAll() {
        val previous = active.getAndUpdate { emptyMap() }
        previous.values.forEach(Job::cancel)
    }
}

private fun ManagedAddon?.toPendingAddon(
    manifestUrl: String,
    userSetName: String? = null,
    enabled: Boolean? = null,
): ManagedAddon =
    when {
        this == null -> ManagedAddon(
            manifestUrl = manifestUrl,
            isRefreshing = enabled ?: true,
            userSetName = userSetName,
            enabled = enabled ?: true,
        )
        manifest != null -> copy(
            manifestUrl = manifestUrl,
            isRefreshing = false,
            userSetName = userSetName ?: this.userSetName,
            enabled = enabled ?: this.enabled,
        )
        isRefreshing -> copy(
            manifestUrl = manifestUrl,
            userSetName = userSetName ?: this.userSetName,
            enabled = enabled ?: this.enabled,
        )
        else -> copy(
            manifestUrl = manifestUrl,
            isRefreshing = enabled ?: this.enabled,
            errorMessage = null,
            userSetName = userSetName ?: this.userSetName,
            enabled = enabled ?: this.enabled,
        )
    }

private fun dedupeManifestUrls(urls: List<String>): List<String> =
    urls.map(::ensureManifestSuffix).distinct()

private fun ensureManifestSuffix(url: String): String {
    val path = url.substringBefore("?").trimEnd('/')
    val query = url.substringAfter("?", "")
    val withSuffix = if (path.endsWith("/manifest.json")) path else "$path/manifest.json"
    return if (query.isEmpty()) withSuffix else "$withSuffix?$query"
}

private suspend fun normalizeManifestUrl(rawUrl: String): String {
    val trimmed = rawUrl.trim()
    require(trimmed.isNotEmpty()) { getString(Res.string.addons_error_enter_url) }

    val normalizedScheme = when {
        trimmed.startsWith("http://") || trimmed.startsWith("https://") -> trimmed
        trimmed.startsWith("stremio://") -> "https://${trimmed.removePrefix("stremio://")}"
        else -> "https://$trimmed"
    }

    val withoutFragment = normalizedScheme.substringBefore("#")
    val query = withoutFragment.substringAfter("?", "")
    val path = withoutFragment.substringBefore("?").trimEnd('/')
    val manifestPath = if (path.endsWith("/manifest.json")) {
        path
    } else {
        "$path/manifest.json"
    }

    val normalizedUrl = if (query.isEmpty()) manifestPath else "$manifestPath?$query"
    require(isValidAddonManifestUrl(normalizedUrl)) {
        getString(Res.string.addon_invalid_url)
    }
    return normalizedUrl
}
