---
type: entity
area: scripts
updated: 2026-12-02
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.1.101
---

# Script and patch channels — laanp `*_Script.txt` and CrystalFerrai `cfp`

Two declarative channels that edit game tables at merge time instead of shipping whole files.

## laanp scripts (F-06)

laanp's paks ship a `*_Script.txt` (his Icarus Game Manager script language) instead of an `*.EXMOD`.

```text
' Icarus Mod Manager Script File for:      ← apostrophe lines = comments (also the metadata header)
' <ModName>[_v<version>][_w<week>]
\data\Prospects\D_ProspectList.json        ← section: /data/<Dir>/<File>.json
	ChangeValue("Rows", "Outpost006_Olympus", "bIsOpenWorld", "true", "false")
```

**Grammar**: `ChangeValue(["Rows",] "<RowName>", "<FieldName>", "<old>", "<new>")` — the **last**
argument is the new value. Quoted `"true"`/`"false"` bake as booleans; quoted numbers deliberately
stay strings (no ID mangling); unquoted literals parse as booleans/numbers. Section order defines
application order. `exmodCurrentFileToDataRel()` maps `CurrentFile "<Dir>-<File>.json"` where **every
dash is a directory separator** and the last segment is the file name.

**Format source**: IMM consumes laanp's *shipped* `.EXMOD`; the script grammar is laanp's authoring
format, documented by the workbook's own template and help text (`ref/LAANP_SCRIPT_SECS.md`). This CLI
implements the parser and verb engine in `app/asset/laanp_parser.ts`.

### The F-06 policy

- **Scripts are NEVER translated into EXMOD Rows** — not even fully translatable ones. The old
  translation paths are retired and deleted.
- Every script mod gets a **basic-info EXMOD** (`Rows: []`, `Level2: "True"`, author only from its own
  `modinfo.json` sidecar).
- Script changes are honored **only** by the pack/merge-time in-memory patcher
  (`app/laanp_parser.ts`: `laanpParser` + `applyLaanpDump`, 15 verbs). Unknown verbs warn and skip —
  if laanp extends the format it degrades safely instead of corrupting a table.
- The engine is a **static import** since v1.0.58; the `laanp_script_enable` gate gates only the
  patcher pass, never module loading.

### Failure matrix

| situation | outcome |
| --- | --- |
| order clash (a table would replay scripts-first after a later mod's deltas) | stderr naming mods + file, **exit 3** unless `--force` (then scripts-first replay with a logged deviation) |
| game dump missing from setup cache | stderr warning + patch on the first script mod's baked fallback base (counted: `Game dump fallbacks: N`) |
| neither dump nor baked base | table skipped, shipped baked copy rides along (counted: `Missing table bases: N`) |

### `laanp_script_enable` is 3-valued (v1.0.51)

| value | meaning |
| --- | --- |
| `false` | scripts inert; a mod's EXMOD rows apply where it has any, prebaked tables ship as-is |
| `true` (default) | **script-only for tables a script covers**: that mod's rows for those tables are ignored and its prebaked dumps dropped, so the merge re-applies relative edits onto the CURRENT dump — new game rows/fields are inherited instead of overwritten by a stale bake |
| `'mixed'` | both channels: script first, then the mod's baked EXMOD rows (the bake wins on overlap) |

Decision: *"we always prefer relative handling above absolute"* — that is the point of merging against
game data, and what makes the result better than IMM's. The channel is **per table**, not per mod.

In `'script'` mode the ignored rows are also **filtered out of the produced merged EXMOD**, otherwise
the pak's spec would claim edits its shipped tables do not carry.

**Discovery contract**: `discoverConfig()` seeds the key from the package.json default via
`laanpScriptSeed()` and preserves an explicit boolean or `'mixed'`. **Never hardcode a value there** —
the old `laanp_script_enable: false` literal made every discovery regenerate a sparse `false` override,
silently switching the patcher off (real incident: a 14-mod merge lost a table entirely).

## CrystalFerrai `.patch` channel (`cfp`)

A CF mod is a zip of `mod.info` (`schema_version: 1`) + `*.patch` documents + optional bare `_P.pak`.
The two are INDEPENDENT channels: `.pak` rides the normal extraction/merge path, `.patch` is applied
against the *current* game data/asset. Normative format spec: `ref/CrystalFerrai_PATCH.md`. The
upstream author cook flow and the UAssetAPI Actor mechanics are on
[uasset authoring](uasset-authoring-and-patching.md).

- **Ownership**: `app/crystalferrai_parser.ts` parses + executes (pure); `main.ts` owns the merge plan.
- **Identity + never packed**: `mod.info` is the preferred synthesized-EXMOD identity, ahead of the
  `.modinfo.json` sidecar and the file name. `copyModPayload` skips `*.patch` and `mod.info`.
- **Modbundle scoping (v0.1.71)**: a modbundle root scans `rootOnly` + `excludeDirs`. Without it the
  root borrowed the first child's `mod.info` identity AND re-applied every child patch a second time.
- **Per-file soft failure**: a bad `mod.info`/`*.patch` is reported and skipped; every other patch
  still loads and the mod still merges.
- **Table channel = ordered per-table contributors**, not an add→rows / alter→post-merge split.
  `LaanpTableContrib` gained `kind: 'cf' | 'override'` + `seq`; merge order is the pair `(mod, seq)`
  with `override=0, script=10, delta=20, cf-Json=30, cf-DataTable=40`. That reproduces both verified
  orders: laanp's script-before-delta, and upstream's per-target `Json` before `DataTable`.
- **Delta routing covers CF tables (v0.1.73)**: a delta routes into `tableContribs` whenever the table
  is already in the plan (`tableContribs.has(routedKey)`, not the old laanp-only set). Before this, a
  table patched by CF AND by an EXMOD delta was written twice and the delta rows were silently dropped.
- **Seed ladder** per table: first-position `override` → current game dump → build-tree copy → first
  script contributor's baked dump. None → skip + stderr line.
- **`DataTable` semantics** (faithful `DataTableIntegrator.Integrate` port): `rowMap` from `Rows[]`
  keyed by string `Name`; `add` skipped when the row exists, rejected when `value` carries its own
  `Name`; `remove` is a no-op when absent; `alter` targets `Defaults` when `row` is null; unknown `op`
  is an error line, never a crash.
- **Legacy `Json`**: whole-table RFC 6902 op-lists applied by `rfc6902`'s `applyPatch`.
- **Per-op-list atomicity is a documented deviation**: upstream partially mutates; `cfp` deep-clones
  and restores on failure, so a bad patch can never leave a table half-mutated. Strictly safer.
- **Actor channel**: ONE integration per target across all mods (`properties` + `components`
  concatenated in merge order), writing back only `.uasset` + `.uexp`.
- **Cooked-source ladder** per target — the GAME pair is always resolved, never a mod payload:
  1. `game_assets_dir` (unpacked tree, config key, `null` default; relative resolves under `APP_TEMP`);
  2. the game paks — lazy `repak list` index over `<icarus_content_path>/Paks/*.pak` (~140 ms/pak,
     stops as soon as the last target resolves), then ONE grouped `repak unpack -i` per pak.
- **Actor property creation** is the upstream scalar subset (`Bool`, `Float`, `Double`, `Int*`,
  `UInt*`, `Name`, `Str`, `Object`/`Interface`); `Array`/`Set`/`Map`/`Struct`/`Text`/`Enum`/`Delegate`
  return `<Type> is not supported`. Corpus reality: all six `Actor` patches in the 19 released mods
  carry `props=0` (components only).
- **`AssetCopy`**: the wasm `uw_copy_asset` rewrites the NAME MAP and nothing else. First matching
  rule wins: entries containing the old `/Game/...` path get it replaced; else entries containing the
  bare file name get the new bare name. CONTAINS is case-insensitive, REPLACE is case-sensitive.
  Copies chain A→B→C.
- **Wasm backend**: `ref/uasset-wasm` is a `wasm32-unknown-unknown` crate with plain
  `#[no_mangle] extern "C"` exports and a length-prefixed result buffer — no wasm-bindgen. The
  compiled module is a **committed artifact** (`app/ue4/uasset_wasm.wasm`); refresh with
  `bun run wasm:sync`, never hand-edit. `main.ts` imports the loader lazily so a run without `Actor`
  patches never instantiates the 2.2 MB module.
- **Measured ground truth — Icarus assets carry NO engine version**: every sampled asset is an
  unversioned cook (`FileVersionUE4 = 0`, empty custom-version container, no `++UE4+Release-*`
  string). Only `LegacyFileVersion` (-7 = UE4 unversioned, ≤ -8 = UE5) survives. `engineVersionOf` is
  header-only on purpose — a mismatched package can send the full parser into a very long loop.
- **`mod.info` `id` uniqueness IS enforced (v0.1.70)** — exit 3, ordinal comparison, `--force` never
  bypasses it. Upstream treats two mods with the same `id` as ONE mod, so a duplicate could never be
  applied twice there; here it would inject Actor components twice and replay non-idempotent `Json`
  ops.
- **Embedded-pak mount preservation**: embedded mod paks are unpacked with repak's default strip
  prefix, so entries keep `Icarus/Content/...` and only that skeleton is removed. A deeper mount keeps
  its subpath — CF mods mount `…/Mods/<Mod>/` and `CaveMap` mounts `…/PROC/MapTextures/`; flattening
  broke the component import silently.
- **`imc convert` (v0.1.103) is the mirror of this channel** — derive `.patch`/EXMOD from a mod
  that ships whole files. Tables became slice 1 (v0.1.102); cooked assets became slice 2 (v0.1.103:
  `uw_asset_json` + the TypeScript `Actor` diff). Full contract: [imc convert](imc-convert.md) and
  [convert assets](imc-convert-assets.md). The older `imc reverse` idea is retired;
  `convert --format exmod` is its successor.

## Source

app-agents-md-2026-12-02 — sections
`## IMM Script files` and `## CrystalFerrai patch channel (cfp)`.
