---
type: entity
area: week
updated: 2026-12-10
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.2.161
---

# Week conventions and the steamcmd module

## Week numbering

The **Week One Content Update was Friday 2021-12-10 = `w1`**. `w<N>` is the Friday `(N−1)` weeks
after that. Conversion is always `(N−1)·7` days — never ISO weeks.

| week | date |
| --- | --- |
| w259 | 2026-11-20 |
| w258 | 2026-11-13 |
| w257 | 2026-11-06 |
| w255 | 2026-10-23 |
| w254 | 2026-10-16 |
| w249 | 2026-09-11 |

## `required_version` is NOT week-coded

Shape: `"<build-number>-<build-epoch-ms>.<n>"` e.g. `2550224-1793912523182.5217`.

The trailing epoch-ms is the **game build time** — usually a Thursday-evening build prepared for the
upcoming Friday. Map a build epoch to its *prepared-for* week, never to the day it falls in. The
leading `2550224` is a game build number, not a week.

## mtime is ±3 days evidence only

Author labels (`_w255_`), EXMOD `week` fields and merge-list pairings are authoritative. File mtimes
(server-pack backups were made Thu/Fri/Sun evenings) only sanity-check a week within ±1, then warn.

## The three week functions — pick deliberately

| function | answers | use for |
| --- | --- | --- |
| `calcWeek(ts)` | which week a timestamp falls in (Thursday belongs to the PREVIOUS week; boundary is Friday 00:00 UTC) | plain week math |
| `calcWeekPreparedFor(ts)` | which upcoming Friday a build was prepared for (next-or-same UTC Friday; Sat/Sun builds count for the next week) | **authoring** — `--edit` prompt EXMOD week advice, pack `--week` targeting |
| `calcWeekRelease(ts)` | which week a build **went live / landed** (forward window Thu 00:00 UTC → Fri 01:00 UTC cutover maps to the upcoming Friday; everything else to the last passed cutover) | **install/release stamps** — `timeupdated`, `imc data` weeks |

The distinction is load-bearing: `timebuildupdated` is usually a Monday, proving builds are created
days before release. Using the wrong one mislabelled a Thursday-night release as the next week.

## Release-aware "current content week"

`currentContentWeek(nowMs, online)` is the **later** of two pieces of evidence:

1. the fixed weekly schedule — `calcWeek(now - 1 h)`, i.e. the week flips at **Friday 01:00 UTC**
   (measured public push ~Fri 00:30–01:00 UTC; a plain 00:00 boundary flips a script a week early);
2. the given steamcmd record's `timeupdated` → `calcWeekRelease(...)` — a cached record that already
   holds the new update forces the new week immediately. A stale record can never LOWER the week.

No network: callers pass a record they already fetched, or `cachedContentWeek()` reads the cached
per-appid record. Deliberately **not** based on `timebuildupdated`.

## Steamcmd module

- **Apps**: `STEAMCMD_APPID = 1149460` (client), `STEAMCMD_SERVER_APPID = 2089300` (dedicated
  server — its own app with its own buildid series, never compared against the client's).
- **Install resolver** `steamcmdResolveInstall(contentRoot)`: walks up to `steamapps` (ancestor, or
  sibling of the game dirs — the steamcmd.exe layout has no `common`). Appid comes from **content
  evidence, never directory names**: `steam_appid.txt` > `IcarusServer.exe`/`Icarus.exe` presence >
  ACF `installdir` tiebreaker > appid-const preference > single-manifest fallback.
- **ACF parsing**: buildid is CASE-SENSITIVE (`TargetBuildID` never matches); `LastUpdated` is unix
  seconds in a sane range, the only per-build local evidence of WHEN a build landed.
- **Cache**: per-appid file (client keeps `steamcmd_update_cache.json`), TTL from config
  `steamcmd_cache_timeout` (default `"00:10"`). Negative-cache pattern: failures are cached under
  the same TTL so an offline machine never re-probes. A record stamped with a different appid is
  ignored.
- **Write semantics**: a normal TTL-expired fetch writes whatever it got (negative cache). A
  **forced** fetch replaces the record only on success — on failure the existing record stays and is
  served (last known good survives a dead probe).
- **Evidence ladders**: installed buildid = the resolved appmanifest's buildid (ground truth), then
  a buildid-shaped `required_version` lead, then a pure buildid `game_version_key`. Installed
  buildAt/week = manifest `LastUpdated` → the build's `.cache.json` `buildAt` →
  `verKeyBuildEpoch(required_version)`.
- **Verdict is direction-aware** (`steamcmdVerdict()`, one table shared by every surface):
  online > installed → `available` (the only actionable state); online < installed → quiet `newer`
  (install ahead of the mirror); equal → `current`. A mirror that lags no longer prints a bogus
  "Game update:" line.
- **Depot download (convert `--manifest`)**: `+download_depot 1149460 1149461 <manifest> +quit`
  (`+login <user>` first when `--steam-user` is given; the password is prompted, never stored). steamcmd
  writes to the fixed `<cwd>/steamapps/content/app_1149460/depot_1149461`, so downloads are
  serialized; the cwd is `<depots_dir>/steamcmd_temp`, on the store's volume so the move into
  `depot_w<week>[-k]` is a rename. The exact command is echoed (interactive) and also printed when a
  non-TTY run refuses.
- **Notices**: the week line is always printed and must never regain a "today" claim — the
  release-aware week is not necessarily `calcWeek(today)`.

## `imc game updates` (v0.1.77)

The one surface reporting **both** Steam apps. `imc data` / `imc data --json` / `-h` / `setup data`
stay single-app over the configured content root and are deliberately unchanged.

- Apps = the resolved configured install plus every known `appmanifest_<appid>.acf` beside it.
  Both installed → two blocks (client then server); no manifest → one block for the configured root,
  whose kind comes from an `IcarusServer.exe`/`Icarus.exe` walk-up, never a folder-name guess.
- Status tokens name the app: `GAME UPDATE AVAILABLE`, `SERVER UPDATE AVAILABLE`,
  `GAME/SERVER UP TO DATE`, `... (mirror behind)`, `... CHECK FAILED`, `... BUILD UNKNOWN`.
- Every field is an explicit `key: value` line; unknown facts render `(unknown)` instead of
  disappearing. Stamps render `YYYY-mm-dd HH:MM UTC` on purpose (a diagnostic surface must compare
  across machines).
- JSON keeps `check` (`current|available|newer|failed|disabled|unchecked|unknown`) and **adds
  `action`** (`none|update-client|update-client-then-setup-data|update-server|...|retry-check|enable-check`):
  `check` says what was found, `action` says what to do.
- The report ends with the same cached engine/pak fingerprint `imc status` prints (`Engine:`,
  `Game version:`, `Game paks:`, `Engine gate:`); `--json` adds top-level `engine`. A missing or
  fabricated game is `unknown` and is never cached (0.1.139).
- Exit code is informational **0** in every report state — scripts read the JSON. Usage errors stay 1.

## Source

app-agents-md-2026-12-02 — section
`## Week/date conventions`.
