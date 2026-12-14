# RAIF — Viewer-driven source selection

## Product rule
Playback controls are not source-independent toggles. The viewer expresses playback intent first; discovery returns only capabilities actually advertised or verified by providers.

## Discovery flow
1. Load saved defaults, then allow per-title/per-episode overrides.
2. Collect intent: quality range, audio language, subtitle language, preferred vs required tracks, source types, optional file-size cap, optional minimum torrent seeds, and whether fastest measured source should rank first.
3. Query every enabled add-on. Preserve provider identity and original metadata.
4. Normalize metadata without inventing it. Unknown quality, language, size and speed remain unknown.
5. Probe direct links with bounded timeouts and HEAD/range fallback where supported. Never download whole media files to test them. Torrent health must use actual swarm metadata.
6. Apply hard constraints. Preferred audio/subtitle language changes ranking; required language filters. A maximum file-size cap rejects candidates whose size cannot be verified.
7. Rank by quality match, preferred tracks, measured speed, torrent health, then stable title tie-break.
8. If no exact match exists, explain which constraints caused zero results and offer a relaxed search. Never silently weaken a required constraint.
9. Pass the selected stream and its real headers, cookies and subtitle tracks to the player adapter. Never log secrets.

## UX
- Before fetch: compact “وش تبي تشاهد؟” sheet with saved defaults and an Advanced section.
- After fetch: Best match, Fastest measured, Highest quality and Other matches.
- Show source/add-on, resolution, audio/subtitle language, size, direct/torrent, measured speed, seeds and health only when known.
- Every result explains why it ranked there. Distinguish “not checked” from “unavailable”.
- Player audio/subtitle selectors come from the selected stream's actual tracks. Preferences are requests, not proof that a track exists.
- Changing a preference triggers a new filtered search.

## Implementation boundary
RAIFCore is a standalone Swift package containing pure matching/ranking logic and unit tests. The current repository contains an extracted compiled app bundle and JavaScript/config resources, not the original Swift/Kotlin source tree or Xcode project. This package is not wired into the existing binary app yet; integration requires the original app source or a newly reconstructed native app shell and playback adapter.
