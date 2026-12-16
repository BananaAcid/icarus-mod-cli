---
type: entity
area: data
updated: 2026-12-10
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.2.161
---

# Game data cache — direct mode (`use_data_directly`)

## Why

The versioned cache no longer needs the whole ~42 MB data.pak dump on disk during normal work.
`use_data_directly` (default `true`, user-owned) makes the **implicit** preparation paths — `setup
all`, pack auto-preparation, `imc convert --fresh` — write a **meta-only marker**, and a merge pulls
only the tables it actually reads out of `data.pak` via repak single-entry extraction. An explicit
`setup data` is different (0.1.160): it must leave real tables on disk, so it unpacks the full dump
unless a fingerprint-current full dump already exists. `setup data --force` always re-dumps.

Accepted trade-off (user decision): less local disk, potentially slower per merge — the first merge
for a build pays one repak extraction for the missing tables, later merges reuse them.

## Scope

Direct mode applies **only** to the versioned cache `<game_data_dir>\<required_version>`. An explicit
`--data` and config `game_data_path` are always used as-is: no marker, no on-demand extraction,
unchanged provenance lines.

## repak requirement

`useDataDirectly()` = `CFG.use_data_directly !== false && fs.existsSync(REPAK)`. Without repak the run
warns and falls back to the legacy FULL extraction, so UnrealPak-only setups keep working.

## IoStore (0.1.140)

When `.utoc`/`.ucas` files exist under the game `Paks` folder, `extractGameData` refuses up front with
a message naming IoStore (repak cannot read those containers), instead of failing later with a missing
`data.pak`. This covers `setup data`, `setup all` and the pack/merge preparation step. `imc data` is a
listing, so it still works but prints a warning; its `--json` gains a top-level `warnings` array only
in that case. `imc status` reports IoStore in the engine gate (`refuse`).

## Meta

`GameDataMeta.direct?: boolean` — absent/false means a full cache. Key order:
`gameBuildId, buildAt, dataPakSize, dataPakMtime, fileCount, direct, extractedAt`.

In direct mode `fileCount` is the data.pak **entry count** (`repak list -s <mount>`), not a local file
count.

## `setup data` dispatch

`extractGameData(force, explicit)` (0.1.160):

- `force` (from `--force`) → `extractGameDataFull(true)`: ALWAYS a full re-dump, direct mode
  included.
- `explicit` (an explicit `setup data`, not `setup all`) → `extractGameDataFull(false)`: reuses a
  fingerprint-current **full** dump, otherwise purges and unpacks every table. A current
  direct-mode **marker fails the `meta.direct !== true` freshness check**, so it is purged and
  replaced by a full dump — a marker alone is not data.
- otherwise (implicit: `setup all`, pack/convert auto-prepare, convert `--fresh`) → in direct mode
  `prepareDirectGameData()` writes the marker only, else `extractGameDataFull(false)`.

A wrapper (`extractGameData(false)`) is what the pack flow's `prepareGameData` calls, so a merge
never upgrades a marker to a dump.

- **`--force` = full re-dump** (user decision 2026-12-10): direct mode is bypassed with a notice,
  the cache folder is purged, and every table `data.pak` ships is unpacked — `meta.direct` is
  `false`, `fileCount` is the extracted file count. The flag is the recovery path for a missing,
  truncated or corrupt cache and must not depend on a mode switch. It cannot be faked by rewriting
  the marker: the pak tools only write/overwrite, never delete, so only a purge guarantees a stale
  table from an older build cannot survive. A later plain `setup data` keeps and announces the full
  cache.
- A fingerprint-fresh direct marker prints `Data cache current (direct mode, ...)` — only on the
  implicit path; the explicit path never accepts it as current.
- A fingerprint-fresh **legacy full** cache under the same version dir is KEPT and announced —
  deleting a user's dump silently would be rude and the merge works fine on it.
- A stale marker or a direct/full mismatch purges the folder first (tables extracted for an older
  build must never be reused), then writes the marker only on the implicit path. A deleted cache
  folder is recreated by the next `setup data` (or automatically by a pack when direct mode is on)
  without `--force`. Any full extraction purges first too, so the result is exactly the pak
  contents. A missing `data.pak` fails every mode (`Data pak not found ... set
  icarus_content_path`).

Freshness bug fixed: the full-extraction check hardcoded `meta.fileCount === 299` while real builds
ship 302/303 entries, so a current cache re-extracted forever.

## Depot table caches (`setup data --week/--depot`)

A stored depot is **raw** (`depots_dir`, default `.\depots` under `app_temp_dir`, entries named
`depot_w<week>[-k]` with `.depotinfo.json`); it is not a game-data cache. `imc setup data --week <n>`
or `--depot <num|dir>` unpacks that depot's `data.pak` in full (repak) into
`<game_data_dir>/depot_w<n>[-k]` and stamps `.cache.json` with `source:"depot"`, the week and the
manifest id. The raw depot is not copied. `--week` and `--depot` are mutually exclusive; a same-week
cache is reused unless `--force` replaces it with a different manifest.

Those folders are **tables only** (a depot's cooked assets need `convert --depot <dir>` on the depot
root, never the table cache). `gameDataDirFromConfig()` consumers that pick "the installed build" skip
them: `source:"depot"` is not a buildid cache, so they never win a `<buildid>` lookup and are
excluded from the steamcmd update comparison.

## Run-time view

`openGameData(overridePath)` → `GameDataSession {dir, direct, mount, entries}`. The provenance lines
are unchanged; the cache line gains
`| mode: on-demand (repak extracts referenced tables from data.pak)`. A missing/stale versioned cache
is auto-prepared on the IMPLICIT path (marker only), so the first pack works without setup and does
not force a full dump. The data.pak index is built once per run.

`ensureGameTables(session, rels)` extracts only missing tables, in chunks of 100; files already on
disk are skipped, so repeated merges are cheap.

**Case-insensitive entry lookup (v0.1.94)**: the merge plan keys tables by LOWERCASED
`data/<dir>/<file>`, but real pak entries use capitalized dirs (`Building/`, `Items/Types/`) and
`repak unpack -i` matches case-SENSITIVELY — a wrong-case path silently extracts 0 entries at exit 0.
So `ensureGameTables` builds a lowercase→actual-entry map and uses the ACTUAL casing for the disk
existence check, the dedupe key, the `repak unpack -i` arguments and post-extract verification.
Before this, 4 script-only tables fell back to a stale base on every direct-mode merge
(`Game dump fallbacks: 4`).

## `imc data`

Read-only listing of cached builds under `gameDataDirFromConfig()`.

- Text table columns: `id / week / built / cached / files / datasize / gameid`. The id column is
  dynamic (longest id in the listing); the week column always gets 4 spaces before and after so
  `(?)` rows stay aligned.
- **Newest first** (user decision 2026-12-03): rows sort by week descending, unknown week (`null`)
  last, then id descending. The same order applies to the `--json` `data` array.
- Stamps are `YYYY-mm-dd HH:MM:SS` in the **user's local time** by default, or UTC when
  `data_time_userlocal` is `false`. Storage and `--json` stay ISO 8601 UTC.
- `--json` rows: `{id, week, buildAt, cachedAt, files, current, direct, datasize, gameid, dir}`.
- The `*` marker recomputes the live fingerprint (`stat(.../Data/data.pak)`) and compares against the
  meta — exactly `extractGameData`'s freshness test, stat-only, no extraction.
- **A .pak carries no buildid of its own.** The old versionKey lead number was the data.pak's BYTE
  SIZE, not a buildid. The only real buildid evidence is steamcmd's appmanifest, so every new meta
  carries one `gameBuildId` (literal `'N/A'` when unknown, so the field always exists).
- Cache dir names ARE buildids (standard since v1.0.0.34) because `getGameVersionKey()` resolves the
  live appmanifest buildid first; the `<size>-<mtime>` fingerprint name survives only as the offline
  fallback.
- Empty store → stderr `No cached game data folders under: <root> (run imc setup data first)` + exit 0.
  No network.
- **`Depots` section (0.2.161)**: after the build table, one row per `depot_w<week>[-k]` entry found
  under `depots_dir` and `game_data_dir` — name, week, manifest id, whether its tables are cached,
  plus `no tables - run "imc setup data --week n"` for a raw store entry. Text mode skips the build
  header/table entirely when there are no builds. `--json` becomes
  `{week, update, data:[...], depots:[...]}` (the `depots` array is always present).

## `imc week`

Prints ONLY the release-aware current content update week — one bare integer line (`259`), nothing
else, exit 0 (for scripts and status bars). Cache-read only, never fetches, but a cached steamcmd
record that already holds the new update forces the new week. The old `imc data week` sub-surface is
retired.

## `--edit` interaction

The data session is opened BEFORE the prompt and `plannedDataRels` is materialized, so the AI sees
real base tables in `gameDataPath`. The prompt's "Unpacked game DATA.pak" line carries a direct-mode
note, and `prompt_data.gameDataPath` is the session dir. Tables a fix adds after the pause are
extracted by the post-pause merge pass (same union).

## Source

app-agents-md-2026-12-02 — section
`## Game data cache — direct mode` and the `imc data` bullets under `## Layout & main flows`.
