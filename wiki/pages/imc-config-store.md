---
type: entity
area: config
updated: 2026-12-27
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-23-todos-ue4ss-rework]
as-of: 0.3.245
---

# Config store and caches

## The ladder (binding)

```
package.json → config          read-only defaults, never written by the app
   ↓ deepMergeConfig
<selected base>\config.json    live store: SPARSE overrides, user-owned
   ↓ deepMergeConfig
--config/-c <file>             JSON overlay, in memory only, never persisted
```

`CFG` is exactly `deepMergeConfig(pkg.config, CONFIG_STORE_JSON)` then `applyConfigOverride`.

**Keyed-array merge**: an array key merges **per entry** when both sides are non-empty object arrays
and one allowlist identity field (`name`, `id`, `key`) exists in every entry of both sides. Merged
lists are unique by identity; same identity + different content updates in place (later layer wins,
base position kept); unknown identities are appended. Otherwise (scalar arrays, `[]`-to-clear,
missing identity fields) the overlay replaces wholesale — legacy semantics.

**Exception — `config.registries` (0.2.187)**: the repo-source list is ALWAYS replaced wholesale
(store/overlay array wins, `[]` = none). It is an ordered `{type, url, name}` list where order and
membership are the user's, so per-entry `name` merging would resurrect deleted entries and reorder
nothing. `writeConfigStoreDiff` also keeps a store `registries` value verbatim; the retired
`dl_repo*` keys are dropped from the store on the next write (no value migration).

## Store bootstrap

Runs first at module top, before anything reads config. The base directory is chosen by
`permissibleBaseIn()` (one selection shared by the store, `prompts.json`, `registry.json` and the
app-temp fallback):

1. `config.permissible_path_overwrite` = `"appdir"` | `"home"` | `"sysappdata"`, when that base is
   writable. The store's own value overrides the package.json default; the `--config` overlay is
   never consulted (bootstrap runs before CFG).
2. else the first **existing** `config.json` (home → per-user data dir → app dir) whose base is
   writable;
3. else the first **writable** creation slot (app dir → home → per-user data dir);
4. else the app dir (the create write then reports the real error).

Bases: `appdir` = `<appdir>`; `home` = `~/.config/<package.json name>` (sanitized by
`storePkgNameDir`); `sysappdata` = `%LOCALAPPDATA%\<name>` (macOS `~/Library/Application
Support/<name>`; elsewhere `$XDG_DATA_HOME/<name>` or `~/.local/share/<name>`).

The selected base is used for the store and for newly created companion files; existing
`prompts.json`/`registry.json` files are still read from every Config-Location. When no store
exists, a thin `{}` is created in the selected base; a write failure walks the remaining bases.
"Exists" means an actual **file** — a directory squatting on the path counts as uncreatable.
Invalid JSON or an array top level is a **hard error** (exit 1); defaults stay live.

The bootstrap notice is **silent by default**: `Config store initialized: <path>` prints only when
debug is on, and only on the run that created the file.

## Package defaults in code (single source)

Every default in app code derives from `package.json` `config` - never a hardcoded duplicate
(2026-12-19):

- leaf modules use a static JSON import (`import PKG from '../../package.json' with { type: 'json' }`),
  which Bun bundles into compiled binaries: `repos/repo_parsers.ts` (`appTemp` =
  `app_temp_dir` resolved against the app dir, null/empty -> `<appdir>\.temp`; `infoCacheTimeoutMin`
  = `info_cache_timeout`, fallback 1440; `debug`), `core/config_keys.ts` (`DEFAULT_PAK_TOOL`,
  `NEXUSMODS_BROWSER_CHOICES`, `DEFAULT_NEXUSMODS_BROWSER`, `DEFAULT_ASSET_BACKEND`,
  `DEFAULT_ARCHIVE_BACKEND` / `ARCHIVE_BACKEND_NAMES`, `DEFAULT_FORCE_RECOVERABLE`,
  `DEFAULT_ADD_MODPACK_TAG` for config `add_modpack_tag`),
  `platform/mcp_server.ts` (`MCP_HTTP_DEFAULT_HOST`,
  `MCP_HTTP_DEFAULT_PORT`), `platform/ue4ss.ts` (`UE4SS_FALLBACK_VERSION`, `UE4SS_RELEASES` built-in
  4.0.0 fallback), `platform/ue4ss_deploy.ts`, `engine/steamcmd.ts` (`steamcmd_cache_timeout`), `repos/nexus_update.ts`,
  `commands/repack.ts` and `asset/uasset_merge.ts` (`force_recoverable` / `asset_backend`).
- `main.ts` keeps `loadPkg()` (embedded `PKG_EMBEDDED` in compiled builds, fresh `package.json`
  read in source runs) and derives `pkgConfigDefaults()`, `pkgDefault(key)` and
  `pkgDefaultString(key)`: `DEFAULT_APP_TEMP_REL` (`app_temp_dir`), `app_temp_dir`,
  `icarus_content_mod_path`, `pak_output_dir`, every `tempDirFromConfig()` default, cache-timeout
  fallbacks and warning text, `laanp_script_enable` seeding and both `discoverConfig()` seeds.
- The real CLI pushes the store-resolved `APP_TEMP` and lazy `CFG` probes into the repo parsers
  (`setRepoParserContext`), so parser caches (`modinfo_cache`, `readme_cache`) land under the same
  `<app_temp_dir>` as every other cache. A bare module keeps the package-derived fallbacks for unit
  tests.

Remaining literals are only fallbacks when the package value is missing/invalid, enum/grammar
values, CLI flag defaults (`convert --format auto`) or release metadata (`UE4SS_RELEASES`, the
built-in 4.0.0 fallback; the live catalog is GitHub releases).

## Who reuses the ladder

`permissiblePath(rel)` = `join(selected base, rel)` is the ONE resolver. The three bases and their
tiers are not private to `config.json`:

| File / decision | Tiers | Difference from the store |
| --- | --- | --- |
| `config.json` | selected base (above) | created as `{}` when absent; failure is fatal |
| `prompts.json` | `<appdir>`, `~/.config/<name>`, per-user data dir | all three read-only, merged over the packaged prompts (later file wins); never created |
| `registry.json` | `<appdir>`, `~/.config/<name>`, per-user data dir | read from the first real file; the template write goes to `permissiblePath`, never clobbers, and is non-fatal |
| app temp root | config `app_temp_dir` (default `<appdir>\.cache`; null = `<appdir>\.temp`) | an UNTOUCHED shipped default that is unwritable uses the SAME relative folder under the selected base, then the per-user data dir, and persists the choice; explicit values are never redirected |

The `registry.json` readers/writers cite the store rules verbatim. `sysappdata` is the platform data
dir (`perUserDataDir`), not `~/.config`; that is why the temp fallback can be
`%LOCALAPPDATA%\<name>\.cache` even when the store lives in `~/.config`.

## Temp sub-folders (`tempDirFromConfig`) (0.2.176)

The CLI-owned folders under the temp root share one resolver, `tempDirFromConfig(key, default)`:
null/empty -> `<app_temp_dir>\<default>`, relative -> under `app_temp_dir`, absolute -> as-is. A
hand-set key is never rewritten by the app (preserved verbatim by `discoverConfig`).

| key | default folder | used by |
| --- | --- | --- |
| `downloads_dir` | `downloads` | download store |
| `extracted_dir` | `extracted` | `mods extract` / pack resolution |
| `extracted_raw_dir` | `extracted_raw` | `imc unpack` default output root (0.2.232) |
| `converted_dir` | `converted` | `imc convert` default output root |
| `packed_dir` | `packed` | `imc pack` default container output |
| `game_data_dir` | `game_data` | versioned game-data cache |
| `depots_dir` | `depots` | steamcmd depot store |
| `edits_dir` | `edits` | `--edit` handshake files |
| `sevenzip_dir` | `7zip` | `setup 7zip` install root |
| `opencode_dir` | `opencode` | `setup opencode now` internal install root (`opencode(.exe)` + `config/opencode.jsonc`; first `<fix:opencode>` rung) |
| `rclone_dir` | `rclone` | `setup rclone now` cache root (`rclone(.exe)`, pinned `v1.76.1`, reused when its version matches); `imc deploy` resolves a PATH rclone first, then this cached copy |

`imc unpack` defaults to `<extracted_raw_dir>\<bare mod name>` (explicit `--out` wins); `mods extract`
and packing stay on `extracted_dir`.

`pak_output_dir` stays outside this family: it has its own resolver (default
`<app_temp_dir>\repacked`) and serves repack/deploy; `imc pack` containers use `packed_dir`.

`<imc:KEY>` in a local `registry.json` cell resolves a key from this table with the same rule
(`<imc:downloads>` = `downloads_dir`, `app_temp` = the root; the shipped default is the fallback) —
see [repos](imc-repos-and-mergeoptions.md#url-placeholders-registryjson).

The merge/validate half is reused too: `package.json config` is the read-only base,
`--config/-c` deep-merges last with the same invalid-JSON / non-object hard errors (but warns on
unknown keys and never persists), and `discoverConfig` / `setConfigStoreKey` write back through the
sparse diff. Only the store and the overlay are hard-error paths; prompts and registry failures stay
non-fatal.

**Divergence to keep in mind**: the store writes with its own `writeStoreFile` (fixed
`config.json.tmp`, no mkdir); every cache, marker and `registry.json` write uses `writeFileAtomic`
(unique temp per pid/sequence, mkdir by default). Caches (`modinfo_cache`, `readme_cache`,
`repos_cache.json`, `repos_<key>.json`, game-data meta) live under `APP_TEMP`, so they depend on the
store only through `app_temp_dir` - not on the store file's location.

## Sparse-write discipline

App-generated writes persist **only keys whose resolved value differs from the current package.json
defaults** (nested objects diffed recursively; arrays and scalars atomic). Defaults therefore stay
live across app updates, and a fresh `{}` store is invisible. Keys present in the store but unknown
to the defaults survive regeneration verbatim - store-only user keys are never dropped. A key that
equals the current package default (for example a legacy `pack_modmeta: true` or
`app_temp_dir: ".\.cache"`) is therefore dropped on the next write - no false/null override is
regenerated.

## Caches and their invariants

| Mechanism | Contract |
| --- | --- |
| **Atomic writes** (`writeFileAtomic`) | every fetched-then-cached artifact is written to `<file>.download` and renamed only after the complete write; a killed process can never leave a half-written cache under its real name |
| **`.src.json` hint** | the `mij` parser reads the cached branch/filename hint BEFORE the candidate ladder and makes exactly one `httpsGet` attempt — a stale refetch costs 1 request instead of 8+ probes |
| **`.miss.json` (modinfo)** | a total-ladder failure writes a negative marker; within the `info_cache_timeout` window the ladder is skipped entirely (stale disk cache served, else null). Forced fetches bypass the skip but still refresh the marker on failure |
| **`.miss.json` (readme)** | same pattern for readmes; fixed a 15 s silent tail after the search output was already complete |
| **Timing debug** | `CFG.debug`/`IMC_DEBUG` yields `DEBUG https: <url> -> <status> (<ms> ms[, N redirects])` at the transport funnel, per-repo drain timings, and total gather+print time |
| **`mapPool`** | generic pool, width `poolSize()` = 16 default, `IMC_POOL_SIZE` can only LOWER it; results in input order |
| **`startPoolFutures` + `drainFuture`** | results stream as soon as found, in input order; futures are all pre-created at return (a slot-hole bug once crashed the readme map) |
| **Fully-async caches** | cache read paths run on `fs.promises`; the sync side (`writeFileAtomic`) is deliberately still synchronous so an atomic rename never interleaves |
| **Freshness short-circuit** | non-empty defaults with `package.json` touched <5 min ago, or a non-empty store touched <5 min ago, skips probing and rewriting. A fresh-but-EMPTY store does not short-circuit |
| **Pre-CFG bindings** | `resolveAppTempDir`/`APP_TEMP` read `resolveConfigRaw(key)` = defaults ⊕ store, never the `--config` overlay |

## UE4SS keys (0.2.205; pin 0.2.233)

`ue4ss_core_version` (default `null` = unpinned = `latest`) is the core version pin written by
`setup ue4ss --pin [<version>]` and cleared by `--unpin`; a non-empty value is normalized as a
version (`v` prefix stripped) and an invalid shape throws `unsupported-version` (exit `1`) when a
consumer reads it. Precedence for a required core: `--with-ue4ss` → container `core.version` →
this pin → `latest`; the pin is written only after a successful `--pin` install.
`ue4ss_win64_dir` (default `null`) overrides the `<icarus_content_path>\..\Binaries\Win64` folder
derived for `setup ue4ss`, deploy auto-install and `repack --deploy`; an explicit value is used
as-is and never rewritten by the app. Both are plain config keys (no temp sub-folder); the
command's record `<app_temp_dir>/installs/icarus/ue4ss-core.json`, history
`<app_temp_dir>/installs/history.jsonl` and backups `<app_temp_dir>/backups/ue4ss-loader/` live
under the temp root directly, and the verified release zip is cached at
`<app_temp_dir>/downloads/<asset>`.

## Discovery

`discoverConfig()` builds fresh/gold values with the machine probes, preserves user state from the
**merged** base (defaults ⊕ store), and writes via `writeConfigStoreDiff(cfg)` — not `savePkg`.
Both seeds start from `{ ...pkgConfigDefaults() }` overlaid with `mergedBase` (all store overrides,
explicit nulls included), so user values survive and equal-to-default values stay out of the
sparse store:

- **early no-content path** (`Steam/Icarus content path not found`): sets the discovered manager,
  null content path, UnrealPak path and Steam libraries, then writes the sparse diff and throws the
  expected error telling the user to set `icarus_content_path` in the config store.
- **full regeneration**: starts from the same merged base, resets the conditional-seed keys
  (`ue4ss_core_version`, `sevenzip_path`, `info_cache_timeout`, `repo_cache_timeout`), sets
  `laanp_script_enable` from `laanpScriptSeed(pkgDefault('laanp_script_enable'))`, seeds
  `harnesses` from `HARNESS_DEFAULTS`, and resets the user-owned dir keys (`pak_output_dir`,
  `app_temp_dir`, the temp sub-folder keys, `game_data_path`, `game_assets_dir`,
  `icarus_content_mod_path`, `ue4ss_win64_dir`) to their package defaults; `preservedConfig` then
  re-applies legacy `unrealpak_modmeta` -> `pack_modmeta`, boolean/mixed `laanp_script_enable`,
  non-empty timeout/`ue4ss_core_version` strings (the version pin), array `harnesses`, non-empty dir strings or an
  explicit store `null` for the user dir keys, and an existing `unrealpak_path`/`sevenzip_path`.
  Discovered machine fields overwrite their defaults; a store `registries` array replaces the
  package list (else `[]`); then the sparse diff is written.

`setup unrealpak`'s found-exe preference goes through
`setConfigStoreKey('unrealpak_path', found)`.

**Install discovery sources (0.3.244–0.3.245, `engine/game_discovery.ts`)**: `discoverConfig()` first runs
the historical Windows path (registry `HKLM\SOFTWARE\Wow6432Node\Valve\Steam` `InstallPath` +
`libraryfolders.vdf` `"path"` entries from `discoverSteamLibraries()`, then `findIcarusInLibraries()`;
`engine/steamcmd.ts` `findSteamLibraries()` now delegates to the same `discoverSteamLibraries()`).
Only when that finds nothing, `findLinuxIcarusInstall()` adds the Linux/Wine/Proton sources
(client before server, deduped by content path, first match wins; early error text unchanged):

- **Steam** (native `~/.local/share/Steam`, legacy `~/.steam/steam`, Flatpak
  `~/.var/app/com.valvesoftware.Steam/.local/share/Steam`, Snap
  `~/snap/steam/common/.local/share/Steam`) + every `"path"` in their `libraryfolders.vdf`:
  `appmanifest_1149460.acf` (client) / `appmanifest_2089300.acf` (server) `installdir` resolves
  `<lib>/steamapps/common/<installdir>/Icarus/Content`; manifest-less `common/Icarus` /
  `common/Icarus Dedicated Server` folders are a fallback.
- **Lutris** (native `~/.local/share/lutris/pga.db` + `~/.config/lutris/games/`, Flatpak
  `~/.var/app/net.lutris.Lutris/data/lutris/pga.db` + `config/lutris/games/`): SQL
  `SELECT directory, configpath FROM games WHERE slug LIKE '%icarus%' OR name LIKE '%icarus%'`;
  `directory` walked up to `Icarus/Content` first, else `game.exe` (with `game.prefix` /
  `game.working_dir`, drive paths under `<prefix>/drive_c`) walked up; YAML-only sweep when no rows.
- **SteamCMD / standalone server dirs** (`~/Steam`, `~/.local/share/SteamCMD`, `/opt/icarus*`,
  `/srv/icarus*`, `/opt/steamcmd`, `/srv/steamcmd`) scanned (bounded) for
  `IcarusServer-Win64-Shipping.exe` / `Icarus-Win64-Shipping.exe` / `appmanifest_<appid>.acf`.
- **Bottles** (native `~/.local/share/bottles/bottles/*/bottle.yml`, Flatpak
  `~/.var/app/com.usebottles.bottles/data/bottles/bottles/*/bottle.yml`):
  `External_Programs` `path:` entries (drive-letter paths under `<bottle>/drive_<letter>`, top-level
  `Path:` else the bottle folder, Wine casing resolved case-insensitively).
- **Heroic Games Launcher** (native `~/.config/heroic`, Flatpak
  `~/.var/app/com.heroicgameslauncher.hgl/config/heroic`; source `heroic`): installed libraries
  `legendaryConfig/legendary/installed.json` (Epic/Legendary, object keyed by app name),
  `gog_store/installed.json` (`{ "installed": [...] }`), `nile_config/nile/installed.json`
  (Amazon/Nile array of `{ id, path }`) and `sideload_apps/library.json` (`{ "games": [...] }` with
  `install.executable` / `install.install_path` / `folder_name`), plus standalone
  `~/.config/legendary/installed.json` (and the Flatpak `config/legendary/` path). Per-game
  `GamesConfig/<appName>.json` supplies `winePrefix` / `targetExe`; `config.json`
  `defaultSettings.defaultInstallPath` (default `~/Games/Heroic`) and `defaultWinePrefixDir`
  (default `~/Games/Heroic/Prefixes`) base relative install/folder paths. Windows drive paths
  resolve under `<prefix>/drive_c` (or `<prefix>/dosdevices/<letter>:`) case-insensitively. A
  GamesConfig whose `targetExe`/`winePrefix` names Icarus is resolved even without a library entry,
  and a name-filtered sweep of the default install/prefix folders (`*icarus*`) catches library
  managers without a readable `installed.json` and leftover folders.
- **UMU launcher** (`umu_run.py check_env()` defaults; source `umu`): `~/Games/umu/<GAMEID>` when
  only `GAMEID` is set (`umu-default` if unset), and `~/Games/<store>` when `STORE` is set
  (`amazon`, `battlenet`, `ea`, `egs`, `gog`, `humble`, `itchio`, `steam`, `ubisoft`,
  `zoomplatform`, `none`). Both read `drive_c` (UMU's `pfx` symlink points at the prefix root) and
  skip the Windows system/user folders. A custom `WINEPREFIX` is only found through Heroic's
  `GamesConfig` (source `heroic`), not by a general home sweep.

Content-root contract for every source: `icarus_content_path` = `<installRoot>/Icarus/Content`
(client and dedicated server); the shipping exe sits at `<installRoot>/Icarus/Binaries/Win64/...`.
Sources are `steam`, `lutris`, `steamcmd`, `server-dir`, `bottles`, `heroic` and `umu`.
`DiscoveryOptions` (`home`, `platform`, `steamLibraries`, `serverRoots`) is the test seam; the
module only reads fs/SQLite/JSON and never imports `main.ts`.

**Probe gotcha**: Windows `fs.copyFileSync` keeps the SOURCE mtime, so a sandbox app copy made right
after editing `app/package.json` inherits a <5 min pkg and discovery is skipped. Any probe claiming
"regeneration ran" must backdate the sandbox `package.json` explicitly.

## `config_descriptions` mirrors `config` (binding)

The two objects hold the **same keys in the same order** (the `imc config` printer walks the
defaults, so drift mispairs the surface), and every stated default must equal the `config` value.
Never describe the retired `.\temp` layout in a description — use `<app_temp_dir>\...`. `--help`
stays key-free by design, so a description change never needs a help change but **does** require
re-pinning the golden.

## `nxm_forward_timeout` (0.2.226)

`"mm:ss"` auto-close countdown for an OS-launched forwarded-only non-Icarus `nxm://` console window,
default `"00:04"` (4 s), placed after `nexusmods_browser` in both `config` and
`config_descriptions`. `parseMmSsSeconds` (`app/core/utils.ts`) accepts minutes unbounded and
seconds 0-59 (same grammar shape as `parseHhMmMinutes`); `nxmForwardTimeoutSec()` in `app/main.ts`
reads `CFG.nxm_forward_timeout`, falls back to the package default on null/missing, and warns
`Ignoring invalid config.nxm_forward_timeout "<v>" - expected "mm:ss" (e.g. "00:04"). Using default
00:04.` on an invalid non-null value. User-facing handler windows only; `--json`/MCP output and
non-TTY runs never read it for output/hold. Full contract: [imc-url-handler](imc-url-handler.md#console-hold-02192).

## `game_data_path` = the persistent `--data` (v1.0.52)

The config key is the per-run parameter's persistent default, never its overrider:

**precedence: `--data` > config key > `<game_data_dir>\<required_version>` cache**

Both merge call sites pass `args.dataPath || null` and let `openGameData()`'s config branch supply
the key — routing an explicit `--data` through the config branch logged a manual path as
"configured". `openGameData()` is the single provenance reporter (`Using alternative data folder
(override)` / `(config)` / `Using extracted data folder`). When unset the key stays ABSENT from the
sparse store — no `null` override is ever invented.

## `imc config`

Prints `defaults:` (package.json, read-only) + `store:` (path in use, `(fallback ...)` marker when
the store is not in the app dir) + `[store]` markers on overridden values, then the two resolved
runtime keys `gameMods` (deploy folder) and `permissiblePath` (Config-Location base) with
descriptions. `--json` is the effective merged config with those two keys top-level (no `paths`
block; the other directories remain their relative config values).

`--descriptions` emits a `key -> description` map (JSON) or one `key: description` line (text),
including the two runtime keys; `--initial` shows the bundled `package.json` config values with no
store merge and no runtime keys; combined they emit `key -> { description, initial }`. The runtime
keys are computed per run and never written to the store, so their descriptions live in code, not
in `config_descriptions` (which stays a key-for-key mirror of `config`).

On an interactive TTY the text views are colorized through the shared `isColorEnabled()` gate (the
same gate as `--help`; `NO_COLOR` wins, `FORCE_COLOR` overrides, `TERM=dumb`/pipes stay plain);
plain text is byte-identical with ANSI stripped and `--json` is always plain.

**Search (0.3.243)**: `imc config "<term>"` filters **keys and displayed/masked values only**
(descriptions never match): without `*`/`?` it is a case-insensitive substring; with `*`/`?` it is
an anchored, case-insensitive whole-string glob (`*` any run, `?` one character). `--initial`
searches bundled keys only; resolved keys (`gameMods`, `permissiblePath`) match only in the
effective view. No match still exits `0`: `--json` prints `{}` and puts the hint on stderr, text
prints `No config keys or values match "<term>".` plus a hint with a glob example
(`imc config "*path*"`). Only masked values are searchable, so real secrets never match or leak.

**Edits (0.3.243)**: `imc config set <exact_config_key> <json-compatible value>` sets/replaces a
key in the user store (`config.json`) only when the key exists in the bundled `package.json`
`config` (PJC); `imc config reset <exact_config_key>` removes the key so the PJC default applies
again. Unknown keys fail with `Config key "<key>" does not exist in package.json config`
(exit 1); `--descriptions`/`--initial` are refused with both. `set` parses the value with
`JSON.parse` (strings need double quotes) and rejects invalid JSON. `set` ALWAYS writes the key
explicitly - the deliberate exception to the app's sparse-write discipline: a value equal to the
PJC default is kept in `config.json` (the user may want the default pinned/visible) and the
`imc config` display marks any explicitly stored key with `[store]`, even when it equals the
default. Only `reset` removes it; reset of a key not in the store is a no-op with
`alreadyDefault: true` and exit 0. Both preserve unknown store-only keys and key order, drop
retired keys, clear legacy `force_unrealpak` when resetting `pak_tool`, update the in-memory
snapshot and write atomically via `setConfigStoreKeyStrict` / `resetConfigStoreKeyStrict` (throwing
on write failure). Text prints `config set: <key> = <value>   [store]` and
`config reset: <key> = <default>   [default - removed from store]`; `--json` returns
`{action: "set", key, value, changed}` or
`{action: "reset", key, value, alreadyDefault, changed}` (secret values masked). Neither command
ever persists a `-c/--config` overlay.

**Secret masking (0.2.209)**: values whose key name matches
`/(?:api[_-]?key|token|secret|passw(?:or)?d)/i` - including unknown store-only keys such as
`nexusmods_apikey_project_*` - print as `***` when set, in text and `--json`; `null`/unset stays
`null`. `--descriptions` carries no values and `--initial` shows the shipped default (`null` for
`nexusmods_apikey`). The mask is applied to the value view, so unknown store-only secret keys are
covered too and a real key can never appear in a golden/probe capture.

**`nexusmods_apikey` (0.2.209)**: NexusMods API key used by downloads (default `null`); env
`IMC_NEXUSMODS_APIKEY` overrides it, with legacy `IMC_NEXUS_API_KEY` / `<app dir>/credentials.json`
as lower-precedence fallbacks. It is a normal user-owned config key whose value is masked; the
discovery regeneration paths preserve a user-set key (early no-content path and full regeneration).
Nexus download rules: [Nexus link operands](imc-nexus-links.md#credentials-and-redaction).

**`nexusmods_apikey` via `setup nxm-handler` (0.2.209)**: `imc setup nxm-handler <token>` is the
only CLI writer of this key. It writes through the sparse store (`setConfigStoreKey`), so clearing
restores the package default (`null` = key dropped from the sparse store). The API key is **never**
backed up. A real registration snapshots a pre-existing foreign `nxm://` handler registration once
to `<app_temp_dir>/nxm_handler_restore.json` (Windows: raw `reg.exe export` of
`HKCU\Software\Classes\nxm`; Linux: previous `xdg-mime` default desktop id); repeated registrations
keep the original restore file, nothing is written when no handler or imc's own handler was
registered, and a capture error aborts registration. A real `--unregister` clears `nexusmods_apikey`
(`null`, updating the runtime config), restores that saved handler, then removes the restore file.
With no restore file it just removes imc's handler and clears the key. A corrupt restore file makes
`--unregister` warn and leave handler/config/restore file unchanged; registration replaces it when
a foreign handler was captured (and removes it when none/imc's own); a failed restore keeps it for a
retry. `--dry-run` and `setup all` never touch config or the restore file; config/restore-file writes
happen only when the scheme registration step succeeds. Tokens/keys are never printed. Command
contract: [url handler](imc-url-handler.md#nxm-handler-token-and-handler-restore-02209).

## Source

app-agents-md-2026-12-02 — section
`## Config store <appdir>\config.json`.
