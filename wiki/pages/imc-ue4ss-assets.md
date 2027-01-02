---
type: entity
area: ue4ss
updated: 2027-01-02
sources: [2026-12-18-todos-ue4ss, 2026-12-18-todos-ue4ss-fixes, app-changelog-2026-12-02, 2026-12-19-json-layout-spec, 2026-12-19-json-layout-spec-extension, 2026-12-23-todos-ue4ss-rework, 2027-01-01-user-handler-modpak-rework]
as-of: 0.3.248
---

# UE4SS assets - pack, bundle, extract, repack and deploy

UE4SS **components** (mod folders with `Scripts/*.lua` and/or `dlls/*.dll`) are carried through `imc pack`, `imc mods extract`, repack and `imc deploy` since 0.2.206 (decisions D1-D14 of the retired plan, verbatim: 2026-12-18-todos-ue4ss). 0.2.207 adds D-FIX-1..9. 0.2.231 adds **root-as-component**: a scanned folder that directly contains `Scripts/*.lua` and/or `dlls/*.dll` (DLL-only = `cpp`) is itself the component, including when the pack/deploy input folder or an archive root is the component. 0.2.233 (UE4SS rework, plan 2026-12-23-todos-ue4ss-rework D-A..D-K/Q1-Q8) changes the canonical layout to **`ue4ss/Mods/<Name>`**, renames `--withpath` to `--with-path` (alias kept) and adds `--with-ue4ss [<version>]` core inclusion, deploy core auto-install, the setup pin grammar and the readme ⚠️ notice. The UE4SS core installer itself: [UE4SS support](imc-ue4ss-support.md). Still out of scope: installing or removing individual UE4SS mods, non-Icarus game profiles, legacy v3 layout management.

> [!warning] Superseded (0.2.233, rework D-B/B1/C/E/F)
> Reversed rules from the 0.2.206/0.2.207 record: canonical emit is now `ue4ss/Mods/<Name>` (old
> `ue4ss/<Name>` is still accepted on read, Q7); bundle root is `ue4ss/Mods/<Name>` (not loose
> `<Name>/`); `--withpath` became `--with-path` (`--withpath` alias); D2 "deploy never installs the
> core" is reversed - deploy auto-installs/updates a local game core and uploads the core remotely
> with `--with-path`; D13 still strips loader files from user inputs, but a **verified official
> release zip** can be injected opt-in via `--with-ue4ss` (never a pass-through).

## Component detection

`app/platform/ue4ss_mod_folders.ts` owns the detector (`findUe4ssComponents()`, `isUe4ssComponentDir()`, `componentKindOf()`, `canonicalComponentRel()`, `resolveUe4ssComponents()`, `isRootUe4ssComponentDir()`, `readImportManifest()`, `writeImportManifest()`, `listComponentFiles()`, `countComponentFiles()`, shared loader predicates `isLoaderFileName()` / `isLoaderFolderName()`, `dropExtractedLoaderFiles()`):

- Walk every subdirectory except `data/`, `_imc/` and `_ue4ss_install/`; a directory directly containing `Scripts\*.lua` (case-insensitive) and/or `dlls\*.dll` is a component. Kind is `lua`, `cpp` or `lua+cpp`; the folder name is the UE4SS mod name (case preserved). Do not descend into a found component.
- **Root-as-component (0.2.231):** the scanned directory itself is also a component when it directly contains `Scripts\*.lua` and/or `dlls\*.dll` (DLL-only folders are `cpp`). Its name is `options.rootName` when given (staging/archive/temp roots), else the folder basename; the basename AND effective name must not be `data`, `_imc`, `ue4ss`, `ue4ss mods`, `_ue4ss_install`, a loader folder (`UE4SS_SDK_Backends`) or a framework mod name. `skipTopDirs` suppresses root detection entirely (bundle/container child scans, `normalizeExtractedBundle`/`extractRootUe4ssComponents`). `listComponentFiles()` on a root component skips top-level metadata files (`*.EXMOD`, `.imc-import.json`, `.bundle.json`, `.modbundle.json`, `.modpack.json`).
- **Loader/framework set (D13, user inputs only):** files matched by basename case-insensitively: `dwmapi.dll`, `UE4SS.dll`, `UE4SS-settings.ini`, `UE4SS.log`, `mods.txt`, `*.dmp`; folder `UE4SS_SDK_Backends/` (never descended). `listComponentFiles()`, `countComponentFiles()` and `hashTree()` skip them, so every consumer (pack containers, bundle, side carry, deploy copy) is loader-free and `ue4ssComponentsEqual()` ignores a loader-only difference. Framework mod names (`UE4SS_FRAMEWORK_MODS`: `shared`, `Keybinds`, `BPML_GenericFunctions`, `BPModLoaderMod`, `CheatManagerEnablerMod`, `ConsoleCommandsMod`, `ConsoleEnablerMod`, `LineTraceMod`, `SplitScreenMod`, `ActorDumperMod`, `jsbLuaProfilerMod`) are never components (diagnostics `skippedFramework`/`skippedLoader`).
- The canonical relative path is `ue4ss/Mods/<Name>` (emitted everywhere). Old `ue4ss/<Name>` and `ue4ss mods/<Name>` are accepted on read (Q7; no old-dir migration pass); game-folder `.../ue4ss/Mods/<Name>` and wrapper buckets resolve to the same component.
- `.imc-import.json` (schema 1: `{schemaVersion:1, source, ue4ss:[{name,kind,path}], conflicts?}`) is read first when present; a missing sidecar falls back to the detector. `resolveUe4ssComponents()` dedupes identical folders and keeps the first in rank order for differing ones (conflict record `{name, file, kept, skipped}`).

## Pack containers

Normal types (`none|minimal|exmod|mixed|patch`) carry components at the container root as `ue4ss/Mods/<Name>/...` (or under `Icarus/Binaries/Win64/ue4ss/Mods/<Name>/` with `--with-path`), outside the type matrix: never inside `Paks/`, `_imc/` or the EXMOD spec, and excluded from payload collection. Component lists are loader-free (D13). `.modpack.json` gains `ue4ss: [{name, kind}]` only when components are present; no components keeps the output byte-identical. `--json` adds `ue4ss: [{name, kind, folder, entries}]` and `conflicts` only when non-empty. Differing same-name components warn; the first in rank order wins. A **root-component** input contributes zero payload: the whole folder is the component, its EXMOD synthesis is skipped (identity falls back to the folder name) and it ships under `ue4ss/Mods/<Name>/` like any other component. The same applies to `--type bundle`. A container of a type whose ecosystem usually does not handle UE4SS content themselves (non-`.MODPACKZ`) gets a once-per-run warning suggesting `.MODPACKZ`.

### `--with-ue4ss` core placement

Pack only includes the **verified official release zip** (D-K: never loader files from inputs). Bare = `latest`; accept `4.0.0`/`v4.0.0`; `--with-ue4ss=<ver>` always takes a value; a following non-version operand stays positional; unknown version exits 1 listing available versions. Core placement is type-dependent (`packCorePlacement(type, withPath)`):

| type | without `--with-path` | with `--with-path` |
| --- | --- | --- |
| `exmod` | extracted at the container root: `dwmapi.dll` + `ue4ss/**` | extracted at game-root paths: `Icarus/Binaries/Win64/dwmapi.dll` + `Icarus/Binaries/Win64/ue4ss/**` |
| `minimal` / `none` / `mixed` / `patch` / `bundle` | the release zip inside `_ue4ss_install/<asset>` (e.g. `_ue4ss_install/UE4SS_v4.0.0.zip`) | extracted at game-root paths |

- `_ue4ss_install/` is never payload/component source, never extracted for `.modpack*`, and repack is idempotent: an existing `_ue4ss_install/` is carried and never double-nested; a repack without `--with-ue4ss` drops it. `_ue4ss_install` is a reserved basename.
- Chosen version/asset is recorded in container metadata (`.modpack.json` recipe `core` / `.bundle.json` `core`) and result JSON `core: {version, asset, placement, folder, entry, verified, sha256}`; log line `UE4SS <ver> core: <where> (<asset>[, verified])`.
- Version precedence for readme notice / deploy: `--with-ue4ss` → container `core.version` → config pin (`ue4ss_core_version`) → `latest`.
- Bundle `--with-ue4ss`: bundles are `bundle` type, so without `--with-path` the zip goes to `_ue4ss_install/<asset>` at the zip root; `.bundle.json` `core` records it; `ue4ss/Mods/<Name>/` components stay at the zip root.

## Bundle

One type ↔ one container: `--type bundle requires --container bundlezip` and `--container bundlezip requires --type bundle`; `.bundle.zip` is the ZIP-shaped archive kind added to `PACK_CONTAINER_KINDS` after `patchzip` before `modpackz` (longest-suffix matching beats `.zip`, and `bundlezip` sits right after `exmodz` in the `pickModFile()` key ladder). No cross-mod merge; each mod emits one numbered per-mod archive at the zip root:

| mod carries | inner archive |
| --- | --- |
| EXMOD data rows | `NN_<Name>.EXMODZ` |
| CrystalFerrai patch | `NN_<Name>.patch.zip` |
| table dumps / mixed | `NN_<Name>.MODPACKZ` |
| pak / payload only | `NN_<Name>.pak` |
| pure UE4SS (no data, no patch, no payload) | none - folder only |

- Order = resolved rank order; **archive numbers are contiguous over emitted archives** (`01_`, `02_`, …; `100_` from the 100th): a separate `archiveSeq` increments only when an archive is emitted, while manifest `mods[].order` stays the record order `1..N` (pure-UE4SS records consume no archive number). Multi-mod inputs expand first.
- **Copy-as-is (WP-2 / D-FIX-4):** a payload-only mod whose resolved input is itself a single-mod `.pak` (field `sourcePakPath` threaded from `tryExtractFile` → `resolveModSource` → `ModSource`, never copied into synthetic bundle or constituent sources; added to both `ModSource` structural copies) is copied **byte-for-byte** to `NN_<Name>.pak` (`fs.copyFileSync`, no re-extract/repack; original bytes and version stamp preserved). A vanished recorded path warns and falls back to the rebuild; folders/containers keep rebuilding.
- **Pure-UE4SS record (WP-3 / D-FIX-7):** a pure-UE4SS input is folder-only (`type: "ue4ss"`, no `archive`) and is **not** a merge contributor (`bundlePureUe4ss`; `mergeSources`/`mergeSpecs` drive merged mode, identity, base name and the mode loop). 1 data + 1 pure keeps the data mod's single-mod identity; 2 data + 1 pure merges only the 2 data mods. A pure-only bundle has no archives and keeps its historical single-record name (`mergeSources` empty fallback).
- UE4SS folders sit at the zip **root** as `ue4ss/Mods/<Name>/...`, unprefixed, never inside an inner archive or `.pak`; loader-free. With `--with-path`: `Icarus/Binaries/Win64/ue4ss/Mods/<Name>/...`.
- `.bundle.json` (schema 1, `kind: "imc-bundle"`) is written last: `{schemaVersion, kind, name, createdAt, mods:[{order, name, id?, version?, type, archive?, ue4ss?:[{name,kind}]}], ue4ss?: [{name, kind, path}], core?: {version, asset}}` - readers ignore unknown keys; a missing manifest falls back to content detection; `mods[]` order wins. Physical ZIP entry order is NOT guaranteed (7z sorts alphabetically) - `.bundle.json` is the order authority.
- A bundle with no archive and no component exits `3` with `bundle needs at least one mod archive or component`.
- `--json`: streamed `mods` document (input mod name strings) whose closing nested summary for a
  bundle is `{type:"bundle", name, container, containerType:"bundlezip", ext, entries, bytes,
  withData, week, delta:null, ue4ss:[{name,kind,folder,entries}], conflicts:[...] (always an
  array), bundle:{mods, file, archives}, core?, warnings}`.

## Extraction

`imc mods extract` routes `.bundle.zip` as an archive. Every extraction path normalizes components to canonical `ue4ss/Mods/<Name>/` at the extracted mod root **before** layout flattening (`ue4ss/` is reserved and never flattened or collapsed); old `ue4ss/<Name>/` and `ue4ss mods/<Name>/` buckets are accepted on read and normalized to `ue4ss/Mods/<Name>/`:

- **Loader drop on every mod extraction (WP-0 / D-FIX-1):** `extractModArchive` calls `dropExtractedLoaderFiles(outDir)` on `result.ok` (before bundle handling), covering plain zip/7z/pak extraction, embedded archive expansion, `mods extract`, pack auto-extract and `unpack`. It removes the D13 loader files and `UE4SS_SDK_Backends/` except under `data/`, `_imc/` and `_ue4ss_install/` (payload `mods.txt` etc. untouched) and never sweeps other empty folders. Not inside `extractZip` (core install/update/uninstall use it directly); **not retroactive** on existing extracted trees.
- 367 style keeps `ue4ss/Mods/MkHatersBags/{Scripts,dlls,...}`; 377 style strips the `UE4SS Mods/` bucket; bundle children lose the `NN_` prefix only under the WP-1 rule; game-folder buckets (`.../ue4ss/Mods/<Name>`) follow the same rule.
- **No-merge bundle child names (WP-1 / D-FIX-6):** one shared resolver `resolveModBundleChildFolders(dir, marker)` in `app/platform/archives.ts` returns each marker entry's original, stripped candidate and chosen on-disk folder. `NN_` is stripped only when the candidate is non-empty, **unique among bundle children** (no other entry's base or stripped name matches case-insensitively) and has **no other top-level collision** (entry other than its own folder); otherwise `01_Teleporter`/`02_Teleporter` stay separate and are never merged. Rename uses `fs.renameSync` (temp name for case-only renames; copy+remove fallback; failure warns and keeps the original). `normalizeExtractedBundle` / `extractRootUe4ssComponents` skip sets use **actual on-disk** child names only; `main.ts` bundle expansion (`expandModBundleSources` / `applyParentBundleAttribution`) uses the same resolver instead of local duplicates. Legacy already-merged trees keep a best-effort fallback and warn when two entries map to one folder.
- **Re-extract idempotency:** `extractModArchive` snapshots prior stripped child folders from the existing marker before extraction and removes a stale stripped folder when the fresh `<NN>_<Name>` matches the same marker entry, so re-extracting a bundle replaces the same child instead of duplicating it.
- **Root-as-component extraction (0.2.231):** a zip/folder whose extracted root directly contains `Scripts/*.lua` and/or `dlls/*.dll` is relocated by `normalizeExtractedUe4ss(rootDir, label, skipTopDirs?, rootName?)` to `<root>/ue4ss/Mods/<Name>/` (everything except top-level `ue4ss/`, `.imc-import.json`, `.bundle.json`, `.modbundle.json`), including when an existing `ue4ss/` bucket is already present. The name is `nameHint` when the target is a staging folder, else the target folder basename; single embedded archives use the containing mod name and multi embedded bundles use the child folder name. `deploy` archive temp dirs pass the archive stem stripped of IMM `_P`/version/week suffixes (`options.rootName`), because the temp folder basename is `unpack-...`. A synthesized metadata `.EXMOD` lands at the container root, never inside the component folder.
- Empty buckets are removed bottom-up; identical files dedupe, differing files warn and the first in rank order wins (listed in `.imc-import.json` `conflicts`). `.imc-import.json` is written only when components exist; `.bundle.json` / `.modbundle.json` stay at the extracted root. A second run changes nothing (idempotent).
- Human output adds `ue4ss: N mod(s)`; JSON per-name adds `ue4ss:[{name,kind}]` and the summary `extracted[]` carries `ue4ss`.

## Repack

The `.pak` stays data-only. Components are split out before the merge (skipped by payload copy) and carried beside the build at `<app_temp>/repack_build/<build>/ue4ss/Mods/<Name>/`; the info line `UE4SS components carried (N): <names> - they are not inside the pak` is printed. Side carry uses the shared loader-free listing (D13: no stray loader files land in `<build>/ue4ss/`). `--deploy` copies those side components and auto-installs/updates the local game core (D-G1; see below). A container output re-emits components per the pack layouts (`.MODPACKZ` recipe `ue4ss`/`.bundle.json`/detector; a recipe-less container with components warns once). Plain repack `--json` is unchanged. A **root-component** source forces `payloadRoot = src.dir`, skips `synthesizeModinfoExmod` (a spec must never be written inside the component; identity falls back to the folder name), guards payload/table/asset collectors against the whole folder, and contributes zero `_imc/` artifacts. Repacks with `--with-ue4ss` resolve the core, place it per `packCorePlacement(type, withPath)` and drop an existing `_ue4ss_install/` when the flag is absent.

**Bundle input attribution (§10.6)**: `.bundle.json` attributes root components to each mod's `mods[].ue4ss`; packing **one extracted child** inherits only its attributed components (packing the whole extracted bundle carries both). Unknown attribution (no matching manifest entry) warns `bundle child ... has unknown UE4SS attribution ... - parent components are not included: ...` and includes none.

## Readme notice (D-I Q6)

Any readme IMC generates carries the bold line
`**⚠️ UE4SS is required — current UE4SS core version: <v>.**` right below the title
(`ue4ssReadmeNotice(version)` in `app/mods/readme_notice.ts`; version normalized, `v` stripped,
null/empty = `latest`). Applied to deploy `--readme-detailed`, repack merge-order `<pak>.md`,
and the merged-build in-pak `readme.txt`; `parseMergeList` skips notice lines. `.modpack*`
containers are **exempt** (even with `--with-ue4ss`); EXMODZ containers carry no content-root
`readme.txt`; mixed `.MODPACKZ`/`.zip` do. In-pak readme IMM byte parity is intentionally broken.

**Notice version resolution** (`resolveReadmeUe4ssVersion(rt, explicit, cfg)` in
`app/platform/ue4ss.ts`): an explicit version (`--with-ue4ss <ver>` or the container/manifest
`core.version`) wins; else the configured pin `ue4ss_core_version`; else the locally installed
**managed** core version detected on the configured game/Win64 folder (`detectUe4ssInstall`); else
the literal `latest` only when none is known. `latest` is never resolved over the network.

### `<modpack ... />` readme tag

Generated readmes for **2+ mod builds** end with one raw tag line after three newlines (document
newline style: `\r\n` when the text has CRLF, else `\n`; trailing newlines collapse first; no
trailing newline, no HTML comment wrapper):

```text
<modpack version="1.0" createdAt="2026-12-27T10:00:00.000Z" id="owner/IMC_Merged_Mod" week="264" gameBuild="27490282" engine="4.27.2" packMode="minimal" />
```

- Fixed attribute order `version`, `createdAt`, `id`, `week`, `gameBuild`, `engine`, `packMode`;
  null/empty attributes are skipped; values XML-escaped (`& < > "`).
- Values: `version` = merged spec version (`packIdentity.version`, else `1.0`); `createdAt` = manifest
  stamp; `id` = `resolvedModId` (owner-qualified, e.g. `owner/IMC_Merged_Mod`); `week` =
  `game.week`; `gameBuild` = `game.buildId`; `engine` = `game.engine.version || generation`;
  `packMode` = effective mode.
- **Where emitted:** repack merge-order `<pak base>.md` (plain repack, every mode including `none` -
  the tag values come from an in-memory manifest, no recipe file is written for `none`); and
  `deploy --readme-detailed` for 2+ mods: the merge-order sidecar's tag wins (it carries `id`, and
  it is not listed as an item), else the artifact's 2+-constituent `.modpack.json` recipe is used
  with `id` omitted (the recipe schema does not store it). `id` therefore appears on plain-repack
  sidecars / generated paks, not on container-manifest-only tags. Single-mod readmes and the
  in-pak `readme.txt` stay untagged.
- **Config `add_modpack_tag`** (`package.json` `config`, default `true`; reader
  `addModpackTagEnabled()` in `app/core/config_keys.ts`): `false` omits the tag from both the
  repack merge-order `<pak base>.md` and `deploy --readme-detailed` (sidecar tag and recipe
  fallback alike). The ⚠️ UE4SS notice line/version, the `.modpack.json` recipe and
  `pack.version` stay unchanged.
- `parseMergeList` skips the tag line and exposes the parsed values as `MergeListParse.modpack`
  (strings); helpers live in `app/mods/modpack_tag.ts`. `pack.version` in `.modpack.json` is the
  real merged spec version (see [pack flow](imc-pack-flow.md#merged-recipe-modpackjson-p1-2026-12-06)).

## Deploying components

`imc deploy` / `imc <mod> --deploy` accept an artifact with paks **and/or** components; a pure-UE4SS mod (zero paks, components present) is valid and no `.pak` is synthesized. Zero of both stays the existing "no artifact" error. A **root-component** input folder (direct `Scripts/*.lua`/`dlls/*.dll`) and a root-component archive both resolve as one component: the folder basename, or the archive stem stripped of IMM `_P`/version/week suffixes (`DllPkgMod_P.zip` → `DllPkgMod`).

- **Layouts:** local game target components → `<Win64>/ue4ss/Mods/<Name>/` (or the `ModsFolderPath` read from `UE4SS-settings.ini`, D-G2; paks stay flat in the configured mods folder); local non-game target → `<target>/ue4ss/Mods/<Name>/` without `--with-path`, `<target>/Icarus/Binaries/Win64/ue4ss/Mods/<Name>/` with it; remote uploads → `<target>/ue4ss/Mods/<Name>/` without `--with-path`, `Icarus/Binaries/Win64/ue4ss/Mods/<Name>/` with it or inside a `--with-path` archive. Full matrix: [deploy](imc-deploy.md#deploy-layout-matrix-02207-02233-paths).
- Copy keeps `enabled.txt`, `config.lua`, `config.default.lua`, assets and READMEs; on update a player `config.lua` is **kept** and the source `config.default.lua` is refreshed. Lists are loader-free (D13).
- **Mirror prune (WP-6 / D-FIX-2, local targets only):** after copying, `copyUe4ssComponent()` removes every destination file the source no longer ships and prunes empty subfolders; a top-level `config.lua` is always protected (even when the source ships none), a stale `config.default.lua` is removed. Removals are logged (one `removed <N> stale file(s): ...` line per component) and returned as `CopyComponentResult.removed` (forward-slash relative paths sorted; JSON `ue4ss[].removed` only when non-empty). `Mods/` root, `mods.txt`, other mods and the core are untouched; remote uploads have no prune.
- Never edits `mods.txt` (D-J): a component without `enabled.txt` prints `UE4SS <Name> has no enabled.txt - add "<Name> : 1" to <mods.txt>` as info. A component with `dlls/*.dll` warns `restart the game`.
- **Skipped inner archives (WP-5 / D-FIX-8):** when deploying a container/`.bundle.zip`, inner archives that yield no `.pak` and no component (e.g. spec/data-only `.EXMODZ`/`.patch.zip`) are recorded; deploy still deploys root paks/components, never repacks, warns `[Deploy] WARNING: <mod>: skipped inner archive(s) with no deployable .pak or UE4SS component (deploy never repacks): ...` (human mode; `--json` stderr keeps the raw `Deploy: WARNING:` prefix) and reports non-empty-only `mods[].skippedArchives` (deduplicated basenames, deterministic order). The top-level archive itself is never recorded; `ok`/exit semantics are unchanged.
- JSON `summary` adds `mods[].ue4ss:[{name,kind}]`, `mods[].skippedArchives` (non-empty only), `ue4ss:[{name,kind,target,ok,error?,removed?}]` (`removed` non-empty only; a compressed upload records the archive target), `withUe4ss`, optional `coreInclude {version, asset, source, verified, sha256, targets[{target, placement, ok, error?, skipped?, version?}]}` when `--with-ue4ss` was given, `coreAuto[]` when a local game core action ran (`{target, action, version, previousVersion, ok, error?}`) and `core {state, action, version, previousVersion, command, targets[]}` (state `installed`/`failed`, command `imc setup ue4ss latest --force` on failure) only when a local game core auto-install ran. Human output adds `UE4SS <Name> -> <target> (<kind>)` per component.

### Deploy core auto-install

Runs when the deploy carries components, a container records a core version, or `--with-ue4ss` is given.

- **Required version precedence:** `--with-ue4ss [<ver>]` → container `core.version` (`.modpack.json` / `.bundle.json`) → config pin (`ue4ss_core_version`) → `latest`.
- **Local game / gameserver targets:** `UE4SS-settings.ini` `ModsFolderPath` (first non-empty, resolved against `<Win64>`; fallback `<Win64>/ue4ss/Mods`) selects the component destination (D-G2). If the installed core is missing, mismatched (upgrade/downgrade), or incomplete, `installUe4ssCore({trigger:'deploy-auto', force:false, version})` installs/updates it from the verified `<app_temp>/downloads/<asset>` cache or downloads it (D-G). An unmanaged install is refused (`imc setup ue4ss latest --force` hint), the component copy is skipped, and the failure is counted as an attempted target (partial exit 2). A matching managed core logs `UE4SS enabled (<ver>)` with no install.
- **Local non-game folder target:** `--with-ue4ss` copies extracted core files to the folder root (`dwmapi.dll` + `ue4ss/**`), or under `Icarus/Binaries/Win64/` with `--with-path` (Q8); no game-folder install.
- **Compressed archive:** `--with-ue4ss` embeds the core in the archive - root (`dwmapi.dll` + `ue4ss/**`) without `--with-path`, game-root paths with it (D-E).
- **Handler archives:** deploy presets `pak7z`/`pakz` (`.MODPAK7z`/`.MODPAKZ`, 0.3.248) always carry components at `ue4ss/Mods/<Name>/` and ignore `--with-path` (a notice is printed when it was passed); see [deploy presets](imc-deploy.md#deploy-presets-03248).
- **Remote targets:** without `--with-path` the core is not uploaded; one reminder line (`remote UE4SS core is not installed by deploy - run "imc setup ue4ss" on the server host; Lua/C++ add-ons ... need UE4SS on the server and on players`) and a skipped `coreInclude.targets[]` entry. With `--with-path` the verified core files are uploaded from the same cache to `<target>/Icarus/Binaries/Win64/<rel>` (auto-resolved when only components/containers need it).
- `deploy`/`repack --deploy` never write `mods.txt`. Container metadata `core` also feeds the readme notice version. Plain repack `--deploy` has no `--with-ue4ss`/container-version input: it resolves the required core from the config pin (`latest` when unpinned) and, on failure, logs `UE4SS core auto-install failed: <msg> - side components were not deployed` and skips the side components (pack exit code unchanged; `repack__tail.ts`).

## Code map and tests

- `app/platform/ue4ss_mod_folders.ts` (detector, import manifest, `canonicalComponentRel()` → `ue4ss/Mods/<Name>`, `isLoaderFileName`/`isLoaderFolderName`/`dropExtractedLoaderFiles`), `app/platform/ue4ss_core_include.ts` (`Ue4ssCorePlacement`, `resolveUe4ssCoreInclude()`, `packCorePlacement()`, `corePlacementEntries()`, `coreIncludeLogLine()`), `app/mods/readme_notice.ts` (`ue4ssReadmeNotice()`, `isUe4ssReadmeNotice()`, `insertUe4ssReadmeNotice()`), `app/asset/pack_bundle.ts` (`.bundle.json` schema v1 writer/reader incl. `core`, `bundleOrderPrefix()`), `app/platform/ue4ss_deploy.ts` (`componentHasCppDll()`, `copyUe4ssComponent()` + mirror prune, `ue4ssCoreCheck()`), `app/platform/ue4ss_ini.ts` (`iniModsFolderPath()`), `app/asset/pack_container.ts` (`ue4ss/Mods` plan/recipe/JSON, `core` entries), `app/commands/repack.ts` + `repack__*.ts` (bundle branch, side carry, attribution, `--deploy` auto-install in `repack__tail.ts`), `app/main.ts` (`sourcePakPath`, bundle attribution via shared resolver), `app/commands/deploy.ts` (`deployLayout()`, `ensureGameCore`, core auto-install, `--with-ue4ss` placement, layout matrix, skipped inner archives, `removed`/`coreAuto`/`coreInclude` JSON), `app/commands/mods_extract.ts`, `app/platform/archives.ts` (`resolveModBundleChildFolders`, loader drop, re-extract replacement, `normalizeExtractedUe4ss`).
- `app/mods/modpack_tag.ts` (`modpackTagLine()`, `appendModpackTag()`, `parseModpackTagLine()`, `parseModpackTag()`, `modpackTagInfoFromManifest()`); `app/core/config_keys.ts` (`DEFAULT_ADD_MODPACK_TAG`, `addModpackTagEnabled()`).
- `tests/test_ue4ss_units.mjs` (138 units: detector, root-as-component, loader predicates/drop, mirror prune, manifest, deploy copy/core table, archive kinds, ini `ModsFolderPath`, readme notice, notice version resolution + modpack tag/merge-list + `add_modpack_tag` toggle), `tests/probe_ue4ss_pack_e2e.mjs` (274 e2e checks incl. S9 `--with-ue4ss` matrix + S10 readme notices/versions/tag + `add_modpack_tag=false` repack), `tests/probe_deploy.mjs` (105, incl. D17n-o-p-q-r detailed-readme tag + config toggle + notice versions, D20 deploy presets + compression override), `tests/test_deploy_command.mjs`, `tests/test_pack_container.mjs`, `tests/test_ue4ss_core.mjs`, `tests/probe_setup_ue4ss.mjs`.

## Design record - retired plan (2026-12-18)

The 0.2.207 fixes came from `TODOS_ue4ss_fixes.md` (verbatim:
2026-12-18-todos-ue4ss-fixes); WP-0..WP-7 shipped as
planned except for these findings:

- **Re-extract idempotency (added, not in the plan):** `extractModArchive` snapshots the prior
  stripped child folders from the existing marker and removes a stale stripped folder when the fresh
  `<NN>_<Name>` matches the same marker entry, so re-extracting a bundle replaces the child instead
  of duplicating it.
- **Pure-only bundle identity (deviation):** a pure-only bundle has an empty `mergeSources`, so
  identity falls back to `identitySources = mergeSources.length ? mergeSources : sources` and keeps
  its historical single-record name instead of losing identity.
- **Known limit - re-packing an extracted duplicate-child bundle:** the kept child folders retain
  their `NN_` prefix, so the re-packed inner archives are double-prefixed
  (`01_01_Teleporter.EXMODZ`, `02_02_Teleporter.EXMODZ`). No un-prefixing was added; the e2e test
  pins the actual names.
- **Test isolation:** packing a container input auto-extracts it, so `s3-cont-rebuild` in
  `probe_ue4ss_pack_e2e.mjs` uses its own `extracted_dir` (`BUCKET/s3_cont_extracted`) instead of
  overwriting the shared `extracted/ModE` fixture.
- **Deploy layout prefix copies (resolved 2026-12-21, commit `3b8e640`):** the archive and
  uncompressed upload loops share `deployLayout(withPath, isGameTarget)` (see
  [deploy](imc-deploy.md)); removed from `TODO_CLEANUP.md`.
- **Changelog source snapshot:** `wiki/sources/app-changelog-2026-12-02.md` stays frozen pre-0.2.205
  (0.2.206/0.2.207 did not append either; the lint's frozen-snapshot warnings are unchanged).

## Related pages

[UE4SS support](imc-ue4ss-support.md) · [pack command](imc-pack-command.md) · [pack flow](imc-pack-flow.md) · [deploy](imc-deploy.md)
