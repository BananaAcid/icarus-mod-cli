---
type: entity
area: ue4ss
updated: 2026-12-20
sources: [2026-12-18-todos-ue4ss, 2026-12-18-todos-ue4ss-fixes, app-changelog-2026-12-02, 2026-12-19-json-layout-spec, 2026-12-19-json-layout-spec-extension]
as-of: 0.2.231
---

# UE4SS assets - pack, bundle, extract, repack and deploy

UE4SS **components** (mod folders with `Scripts/*.lua` and/or `dlls/*.dll`) are carried through `imc pack`, `imc mods extract`, repack and `imc deploy` since 0.2.206 (decisions D1-D14 of the retired plan, verbatim: 2026-12-18-todos-ue4ss). 0.2.207 adds the fixes D-FIX-1..9: shared loader filter + extraction drop, no-merge bundle child names, copy-as-is single-mod `.pak`, pure-UE4SS not a bundle merge contributor, contiguous bundle archive numbers, deploy skipped-inner-archive warning, local mirror prune and uncompressed `--withpath` layout. 0.2.231 adds **root-as-component**: a scanned folder that directly contains `Scripts/*.lua` and/or `dlls/*.dll` (DLL-only = `cpp`) is itself the component, including when the pack/deploy input folder or an archive root is the component. The UE4SS core installer is separate: [UE4SS support](imc-ue4ss-support.md). Still out of scope: installing or removing individual UE4SS mods, non-Icarus game profiles, legacy v3 layout management.

## Component detection

`app/platform/ue4ss_mod_folders.ts` owns the detector (`findUe4ssComponents()`, `isUe4ssComponentDir()`, `componentKindOf()`, `canonicalComponentRel()`, `resolveUe4ssComponents()`, `isRootUe4ssComponentDir()`, `readImportManifest()`, `writeImportManifest()`, `listComponentFiles()`, `countComponentFiles()`, shared loader predicates `isLoaderFileName()` / `isLoaderFolderName()`, `dropExtractedLoaderFiles()`):

- Walk every subdirectory except `data/` and `_imc/`; a directory directly containing `Scripts\*.lua` (case-insensitive) and/or `dlls\*.dll` is a component. Kind is `lua`, `cpp` or `lua+cpp`; the folder name is the UE4SS mod name (case preserved). Do not descend into a found component.
- **Root-as-component (0.2.231):** the scanned directory itself is also a component when it directly contains `Scripts\*.lua` and/or `dlls\*.dll` (DLL-only folders are `cpp`). Its name is `options.rootName` when given (staging/archive/temp roots), else the folder basename; the basename AND effective name must not be `data`, `_imc`, `ue4ss`, `ue4ss mods`, a loader folder (`UE4SS_SDK_Backends`) or a framework mod name. `skipTopDirs` suppresses root detection entirely (bundle/container child scans, `normalizeExtractedBundle`/`extractRootUe4ssComponents`). Canonical destination stays `ue4ss/<Name>`. `listComponentFiles()` on a root component skips top-level metadata files (`*.EXMOD`, `.imc-import.json`, `.bundle.json`, `.modbundle.json`, `.modpack.json`).
- **Loader/framework set (D13, one rule everywhere):** files matched by basename case-insensitively: `dwmapi.dll`, `UE4SS.dll`, `UE4SS-settings.ini`, `UE4SS.log`, `mods.txt`, `*.dmp`; folder `UE4SS_SDK_Backends/` (never descended). `listComponentFiles()`, `countComponentFiles()` and `hashTree()` skip them, so every consumer (pack containers, bundle, side carry, deploy copy) is loader-free and `ue4ssComponentsEqual()` ignores a loader-only difference. Framework mod names (`UE4SS_FRAMEWORK_MODS`: `shared`, `Keybinds`, `BPML_GenericFunctions`, `BPModLoaderMod`, `CheatManagerEnablerMod`, `ConsoleCommandsMod`, `ConsoleEnablerMod`, `LineTraceMod`, `SplitScreenMod`, `ActorDumperMod`, `jsbLuaProfilerMod`) are never components (diagnostics `skippedFramework`/`skippedLoader`).
- The canonical relative path is `ue4ss/<Name>` (idempotent for already-canonical folders; game-folder `.../ue4ss/Mods/<Name>` and wrapper buckets resolve to the same component).
- `.imc-import.json` (schema 1: `{schemaVersion:1, source, ue4ss:[{name,kind,path}], conflicts?}`) is read first when present; a missing sidecar falls back to the detector. `resolveUe4ssComponents()` dedupes identical folders and keeps the first in rank order for differing ones (conflict record `{name, file, kept, skipped}`).

## Pack containers

Normal types (`none|minimal|exmod|mixed|patch`) carry components at the container root as `ue4ss/<Name>/...`, outside the type matrix: never inside `Paks/`, `_imc/` or the EXMOD spec, and excluded from payload collection. Component lists are loader-free (D13). `.modpack.json` gains `ue4ss: [{name, kind}]` only when components are present; no components keeps the output byte-identical (no empty folder, no new key). `--json` adds `ue4ss: [{name, kind, folder, entries}]` and `conflicts` only when non-empty. Differing same-name components warn; the first in rank order wins. A **root-component** input (the input folder itself is the component) contributes zero payload: the whole folder is the component, its EXMOD synthesis is skipped (identity falls back to the folder name) and it ships under `ue4ss/<Name>/` like any other component. The same applies to `--type bundle`: the root component emits as a pure-UE4SS folder at the zip root `<Name>/...` with no archive and no synthesized `.EXMOD` inside it (`DllSelf/dlls/main.dll` + `enabled.txt` + `.bundle.json` only).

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
- UE4SS folders sit at the zip **root** (`<Name>/...`), unprefixed, never inside an inner archive or `.pak`; loader-free.
- `.bundle.json` (schema 1, `kind: "imc-bundle"`) is written last: `{schemaVersion, kind, name, createdAt, mods:[{order, name, id?, version?, type, archive?, ue4ss?:[{name,kind}]}], ue4ss?: [{name, kind, path}]}` - shape unchanged in 0.2.207. Readers ignore unknown keys; a missing manifest falls back to content detection; `mods[]` order wins. Physical ZIP entry order is NOT guaranteed (7z sorts alphabetically) - `.bundle.json` is the order authority.
- A bundle with no archive and no component exits `3` with `bundle needs at least one mod archive or component`.
- `--json`: streamed `mods` document (input mod name strings) whose closing nested summary for a
  bundle is `{type:"bundle", name, container, containerType:"bundlezip", ext, entries, bytes,
  withData, week, delta:null, ue4ss:[{name,kind,folder,entries}], conflicts:[...] (always an
  array), bundle:{mods, file, archives}, warnings}`.

## Extraction

`imc mods extract` routes `.bundle.zip` as an archive. Every extraction path normalizes components to canonical `ue4ss/<Name>/` at the extracted mod root **before** layout flattening (`ue4ss/` is reserved and never flattened or collapsed):

- **Loader drop on every mod extraction (WP-0 / D-FIX-1):** `extractModArchive` calls `dropExtractedLoaderFiles(outDir)` on `result.ok` (before bundle handling), covering plain zip/7z/pak extraction, embedded archive expansion, `mods extract`, pack auto-extract and `unpack`. It removes the D13 loader files and `UE4SS_SDK_Backends/` except under `data/` and `_imc/` (payload `mods.txt` etc. untouched) and never sweeps other empty folders. Not inside `extractZip` (core install/update/uninstall use it directly); **not retroactive** on existing extracted trees.
- 367 style keeps `ue4ss/MkHatersBags/{Scripts,dlls,...}`; 377 style strips the `UE4SS Mods/` bucket; bundle children lose the `NN_` prefix only under the WP-1 rule; game-folder buckets (`.../ue4ss/Mods/<Name>`) follow the same rule.
- **No-merge bundle child names (WP-1 / D-FIX-6):** one shared resolver `resolveModBundleChildFolders(dir, marker)` in `app/platform/archives.ts` returns each marker entry's original, stripped candidate and chosen on-disk folder. `NN_` is stripped only when the candidate is non-empty, **unique among bundle children** (no other entry's base or stripped name matches case-insensitively) and has **no other top-level collision** (entry other than its own folder); otherwise `01_Teleporter`/`02_Teleporter` stay separate and are never merged. Rename uses `fs.renameSync` (temp name for case-only renames; copy+remove fallback; failure warns and keeps the original). `normalizeExtractedBundle` / `extractRootUe4ssComponents` skip sets use **actual on-disk** child names only; `main.ts` bundle expansion (`expandModBundleSources` / `applyParentBundleAttribution`) uses the same resolver instead of local duplicates. Legacy already-merged trees keep a best-effort fallback and warn when two entries map to one folder.
- **Re-extract idempotency:** `extractModArchive` snapshots prior stripped child folders from the existing marker before extraction and removes a stale stripped folder when the fresh `<NN>_<Name>` matches the same marker entry, so re-extracting a bundle replaces the same child instead of duplicating it.
- **Root-as-component extraction (0.2.231):** a zip/folder whose extracted root directly contains `Scripts/*.lua` and/or `dlls/*.dll` is relocated by `normalizeExtractedUe4ss(rootDir, label, skipTopDirs?, rootName?)` to `<root>/ue4ss/<Name>/` (everything except top-level `ue4ss/`, `.imc-import.json`, `.bundle.json`, `.modbundle.json`), including when an existing `ue4ss/` bucket is already present. The name is `nameHint` when the target is a staging folder, else the target folder basename; single embedded archives use the containing mod name and multi embedded bundles use the child folder name. `deploy` archive temp dirs pass the archive stem stripped of IMM `_P`/version/week suffixes (`options.rootName`), because the temp folder basename is `unpack-...`. A synthesized metadata `.EXMOD` lands at the container root, never inside the component folder.
- Empty buckets are removed bottom-up; identical files dedupe, differing files warn and the first in rank order wins (listed in `.imc-import.json` `conflicts`). `.imc-import.json` is written only when components exist; `.bundle.json` / `.modbundle.json` stay at the extracted root. A second run changes nothing (idempotent).
- Human output adds `ue4ss: N mod(s)`; JSON per-name adds `ue4ss:[{name,kind}]` and the summary `extracted[]` carries `ue4ss`.

## Repack

The `.pak` stays data-only. Components are split out before the merge (skipped by payload copy) and carried beside the build at `<app_temp>/repack_build/<build>/ue4ss/<Name>/`; the info line `UE4SS components carried (N): <names> - they are not inside the pak` is printed. Side carry uses the shared loader-free listing (D13: no stray loader files land in `<build>/ue4ss/`). `--deploy` copies those side components and runs the core check (below). A container output re-emits components per the pack layouts (`.MODPACKZ` recipe `ue4ss`/`.bundle.json`/detector; a recipe-less container with components warns once). Plain repack `--json` is unchanged. A **root-component** source forces `payloadRoot = src.dir`, skips `synthesizeModinfoExmod` (a spec must never be written inside the component; identity falls back to the folder name), guards payload/table/asset collectors against the whole folder, and contributes zero `_imc/` artifacts.

**Bundle input attribution (§10.6)**: `.bundle.json` attributes root components to each mod's `mods[].ue4ss`; packing **one extracted child** inherits only its attributed components (packing the whole extracted bundle carries both). Unknown attribution (no matching manifest entry) warns `bundle child ... has unknown UE4SS attribution ... - parent components are not included: ...` and includes none.

## Deploying components

`imc deploy` / `imc <mod> --deploy` accept an artifact with paks **and/or** components; a pure-UE4SS mod (zero paks, components present) is valid and no `.pak` is synthesized. Zero of both stays the existing "no artifact" error. A **root-component** input folder (direct `Scripts/*.lua`/`dlls/*.dll`) and a root-component archive both resolve as one component: the folder basename, or the archive stem stripped of IMM `_P`/version/week suffixes (`DllPkgMod_P.zip` → `DllPkgMod`).

- **Layouts:** local game target components → `<Win64>/ue4ss/Mods/<Name>/` (paks stay flat in the configured mods folder); local non-game target → `<target>/ue4ss/<Name>/` without `--withpath`, `<target>/Icarus/Binaries/Win64/ue4ss/Mods/<Name>/` with it; remote uploads → `<target>/ue4ss/<Name>/` without `--withpath`, `Icarus/Binaries/Win64/ue4ss/Mods/<Name>/` with it or inside a `--withpath` archive. Full matrix: [deploy](imc-deploy.md#deploy-layout-matrix-02207).
- Copy keeps `enabled.txt`, `config.lua`, `config.default.lua`, assets and READMEs; on update a player `config.lua` is **kept** and the source `config.default.lua` is refreshed. Lists are loader-free (D13).
- **Mirror prune (WP-6 / D-FIX-2, local targets only):** after copying, `copyUe4ssComponent()` removes every destination file the source no longer ships and prunes empty subfolders; a top-level `config.lua` is always protected (even when the source ships none), a stale `config.default.lua` is removed. Removals are logged (one `removed <N> stale file(s): ...` line per component) and returned as `CopyComponentResult.removed` (forward-slash relative paths sorted; JSON `ue4ss[].removed` only when non-empty). `Mods/` root, `mods.txt`, other mods and the core are untouched; remote uploads have no prune.
- Never edits `mods.txt`: a component without `enabled.txt` prints `UE4SS <Name> has no enabled.txt - add "<Name> : 1" to <mods.txt>` as info. A component with `dlls/*.dll` warns `restart the game`.
- **Skipped inner archives (WP-5 / D-FIX-8):** when deploying a container/`.bundle.zip`, inner archives that yield no `.pak` and no component (e.g. spec/data-only `.EXMODZ`/`.patch.zip`) are recorded; deploy still deploys root paks/components, never repacks, warns `Deploy: WARNING: <mod>: skipped inner archive(s) with no deployable .pak or UE4SS component (deploy never repacks): ...` and reports non-empty-only `mods[].skippedArchives` (deduplicated basenames, deterministic order). The top-level archive itself is never recorded; `ok`/exit semantics are unchanged.
- Remote/server targets print one reminder line: deploy never installs the core remotely; run `imc setup ue4ss` on the server host (Lua/C++ add-ons need UE4SS on the server and on players).
- JSON `summary` adds `mods[].ue4ss:[{name,kind}]`, `mods[].skippedArchives` (non-empty only), `ue4ss:[{name,kind,target,ok,error?,removed?}]` (`removed` non-empty only; a compressed upload records the archive target), and `core:{state, managed, version, command}` when components were carried (upload attempts stream as `deployed` rows). Human output adds `UE4SS <Name> -> <target> (<kind>)` per component.

### Deploy core check (D2)

Runs only when the deploy carries components, on local targets. Deploy never installs or edits the core; it still copies the mod folders and prints exactly one core line:

| detection | level | line |
| --- | --- | --- |
| `installed` + managed, and `installed+legacy` + managed (#9 doc-only: v4 core is there) | info | `UE4SS enabled (<ver>)` |
| `installed` + unmanaged | warn | `UE4SS is installed but not managed by imc - run: imc setup ue4ss now --force` |
| `none` | warn | `UE4SS is not deployed - the mod's Lua/C++ will not load; run: imc setup ue4ss now` |
| `partial` / `legacy+partial` (#10b additions beyond the plan table) | warn | `UE4SS is incomplete - run: imc setup ue4ss now --force` |
| `legacy*` (no v4) | warn | `legacy UE4SS layout detected - run: imc setup ue4ss now` |

## Code map and tests

- `app/platform/ue4ss_mod_folders.ts` (detector, import manifest, `isLoaderFileName`/`isLoaderFolderName`/`dropExtractedLoaderFiles`), `app/asset/pack_bundle.ts` (`.bundle.json` schema v1 writer/reader, `bundleOrderPrefix()`), `app/platform/ue4ss_deploy.ts` (`componentHasCppDll()`, `copyUe4ssComponent()` + mirror prune, `ue4ssCoreCheck()`), `app/asset/pack_container.ts` (root `ue4ss/` plan/recipe/JSON), `app/commands/repack.ts` (bundle branch: `archiveSeq`, copy-as-is, contributor filter, side carry, attribution), `app/main.ts` (`sourcePakPath`, bundle attribution via shared resolver), `app/commands/deploy.ts` (layout matrix, skipped inner archives, `removed` JSON), `app/commands/mods_extract.ts`, `app/platform/archives.ts` (`resolveModBundleChildFolders`, loader drop, re-extract replacement), `app/mods/mod_files.ts` (`bundlezip`).
- `tests/test_ue4ss_units.mjs` (90 units: detector, root-as-component detection/normalization R1-R17, loader predicates/drop, mirror prune, manifest, deploy copy/core table, archive-kind suffix/order), `tests/probe_ue4ss_pack_e2e.mjs` (200 e2e checks S1-S8 + S4b: grammar refusals, container root `ue4ss/` loader-free, bundle copy-as-is/contiguous numbers/pure contributor, extraction no-merge/loader drop/idempotence, repack side carry/container re-emit/attribution, deploy mirror prune/skipped archives/layout matrix, root-as-component pure bundle/mixed container/zip extraction/root folder + archive deploy; offline sandbox, real dump read-only, never the real game folder). Other gates: `test_deploy_command` 13, `probe_deploy` 56, `probe_command_help` 130, `probe_command_golden` 27, `test_mcp_server` 160. Help/MCP synced: `usage.ts`, `mcp_server.ts`.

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
- **Not unified:** the two deploy layout-prefix copies (archive vs uncompressed loop) are logged in
  `app/TODO_CLEANUP.md`, not merged.
- **Changelog source snapshot:** `wiki/sources/app-changelog-2026-12-02.md` stays frozen pre-0.2.205
  (0.2.206/0.2.207 did not append either; the lint's frozen-snapshot warnings are unchanged).

## Related pages

[UE4SS support](imc-ue4ss-support.md) · [pack command](imc-pack-command.md) · [pack flow](imc-pack-flow.md) · [deploy](imc-deploy.md)
