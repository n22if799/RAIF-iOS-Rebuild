# Built-in Stremio source registry

`addon-registry.json` is the remote index read by RAIF. It is hosted on the default `main` branch so app builds can keep using one stable URL.

## Add or update a source

- Give each source a permanent, unique `id`.
- Use the provider's HTTPS `/manifest.json` URL; do not put personal tokens, passwords, or account credentials in this public file.
- Keep the same `id` when a provider changes its manifest URL. RAIF uses it to migrate the existing entry without losing the user's enabled state or custom name.
- Set `enabledByDefault` to `false` for torrent/P2P sources. Users can enable those sources themselves.
- Add only working Stremio-compatible manifests. A GitHub code repository is not itself a Stremio add-on unless it publishes a reachable manifest endpoint.

RAIF checks this index on launch and again when the six-hour refresh interval expires. It refreshes provider manifests directly from their own hosts on the same schedule. If the index is unavailable, the app uses its bundled fallback list.

Removing an entry from the index does not silently uninstall it from existing users; it becomes a user-managed add-on instead.