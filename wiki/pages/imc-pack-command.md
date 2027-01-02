---
type: entity
area: pack
updated: 2027-01-02
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-18-todos-ue4ss, 2026-12-19-json-layout-spec, 2026-12-19-json-layout-spec-extension, 2026-12-23-todos-ue4ss-rework, 2027-01-01-user-handler-modpak-rework]
as-of: 0.3.248
---

# `imc pack` — container output (no `.pak`)

`imc pack <mod> [<mod> ...] (--type <t> | --preset <p>)` builds a distributable **container** from the exact same merge
that `imc <mod> ...` performs. It is a serialization choice, not a second merge implementation:
`runPackFlow()` is shared through a `PackTarget = 'pak' | 'container'` seam, and the pack tail runs
after `checkBuildAssetEngine()` and before the repak/UnrealPak response file, so no `.pak`, no
deploy, no merged `.md` sidecar and no pak-tool prerequisite apply.

```powershell
imc pack <mod> [<mod> ...] [--preset <jkimm|cfimm|slimm|imcmm> | --type <none|minimal|exmod|mixed|patch|bundle>]
        [--container <exmodz|zip|patchzip|bundlezip|modpackz|patch7z|7z>]
        [--with-path] [--with-ue4ss [<version>]]
        [--name <base>] [--id <id>] [--with-data] [--out <dir|file>] [--json]
        [--week [<n>]] [--modlist <file>] [-f <f> ...]
        [--force] [--force-uassets] [--force-reorder] [--merge-uassets]
        [--edit [<id>] [--editid <setid>]]
```

`pack` is a `MAIN_COMMANDS` keyword (before the usage gate and the pack fall-through), so a mod
literally named `pack` is unreachable — same trade-off as `convert`/`unpack`.

## Types and layout

| `--type` | default container | content | channel |
| --- | --- | --- | --- |
| `exmod` | `<name>.EXMODZ` | payload under `<name>/` + `Extracted Mods/<name>.EXMOD` | EXMOD rows diffed from the merged result vs the game base |
| `mixed` | `<name>.MODPACKZ` | payload + `.modpack.json` + `_imc/<rank> <mod>/` | none; the folders are the offline rebuild source |
| `minimal` | `<name>.MODPACKZ` | payload + `.modpack.json` | none; a repack re-resolves the store |
| `none` (`false`) | `<name>.MODPACKZ` | payload only | none; refused when the merge touched tables unless `--with-data` |
| `patch` | `<name>.patch.zip` | `mod.info` + one `*.patch` per changed table/asset + info-only `<name>.EXMOD` | CrystalFerrai patch set |
| `bundle` | `<name>.bundle.zip` | one numbered per-mod archive at the zip root + UE4SS folders at `ue4ss/Mods/<Name>/` + `.bundle.json` (no merge) | none; for Starlink-style loaders |

## Presets (`--preset`)

`--preset <name>` targets a mod-manager format by expanding to a type + container pair instead of
spelling out `--type`/`--container` (`PACK_PRESETS` in `app/commands/pack.ts`, `parsePackPreset()`,
`resolvePackSelection()`):

| `--preset` | alias | type | container |
| --- | --- | --- | --- |
| `jkimm` | `exmod` | `exmod` | `exmodz` |
| `cfimm` | `patch` | `patch` | `patchzip` |
| `slimm` | `bundle` | `bundle` | `bundlezip` |
| `imcmm` | `modpack` | `patch` | `modpackz` (7z `.MODPACKZ`) |

Names and aliases are trimmed and case-insensitive. **Explicit flags override the preset field by
field**: the preset supplies the defaults, an explicit `--type` replaces only the type, an explicit
`--container` replaces only the envelope (e.g. `--preset jkimm --type mixed` = `mixed` + `exmodz`,
`--preset imcmm --container zip` = `patch` + `zip`), then the invalid-token and `bundle` ↔
`bundlezip` pairing checks run on the resolved selection. An unknown `--preset` value names the
value and lists the canonical names plus `jkimm=exmod, cfimm=patch, slimm=bundle, imcmm=modpack` (exit `1`).
`--preset` is only valid with `imc pack` or `imc deploy` (deploy presets are different names); it
is refused on every other surface like `--type`/`--container`. Without `--preset`, `--type` is
still required (no auto mode).

## Containers (`--container`)

`--container <token>` chooses only the **envelope**; `--type` still decides content and layout, and
all seven tokens are valid with every `--type` **except** the `bundle` ↔ `bundlezip` pair, which are
valid only together (e.g. `--type patch --container zip` writes the CF patch-set layout in a `.zip`).
Detection is case-insensitive; output casing is exact.

| token | suffix | on-disk format |
| --- | --- | --- |
| `exmodz` | `.EXMODZ` | zip |
| `zip` | `.zip` | zip |
| `patchzip` | `.patch.zip` | zip |
| `bundlezip` | `.bundle.zip` | zip |
| `modpackz` | `.MODPACKZ` | **7z** |
| `patch7z` | `.patch.7z` | 7z |
| `7z` | `.7z` | 7z |

Defaults: `exmod` → `exmodz`; `patch` → `patchzip`; `none`/`minimal`/`mixed` → `modpackz`;
`bundle` → `bundlezip`. Cross-flag refusals: `--type bundle requires --container bundlezip` and
`--container bundlezip requires --type bundle`.

- **`.MODPACKZ` is the only modpack container and is 7z**; `.MODPACK7z` / `modpack7z` is removed
  entirely (stale refs/tokens are ignored/rejected; there is no alias).
- **Legacy zip `.MODPACKZ`**: a zip archive named `.MODPACKZ` is still read (unpacked as zip) by
  magic-byte sniffing (`archiveFormatForPath`/`sniffArchiveFormat` in `archive_backend.ts`), never
  by extension alone, and follows the same repack + deploy route as a 7z `.MODPACKZ` on a handler
  modpack trigger.
- **Input-only handler archives**: `modpak7z`/`.MODPAK7z` (7z) and `modpakz`/`.MODPAKZ` (zip) are
  `imc deploy --preset pak7z|pakz` outputs (small handler-deployable archives: `.pak` +
  `ue4ss/` + readme; see [deploy](imc-deploy.md#deploy-presets-03248)). They are valid archive
  surfaces (unpack/extract/repack input, `modinfo.json` `files` keys, `lrp` indexing) but are
  **not** `imc pack --container` tokens.

## UE4SS components and bundles (0.2.206; `ue4ss/Mods/<Name>` 0.2.233)

Components found in the inputs (`ue4ss/Mods/<Name>/` canonical, old `ue4ss/<Name>/` accepted on
read, `.imc-import.json` first, detector fallback) are included automatically (D9, no flag).
Normal containers carry them at the root as `ue4ss/Mods/<Name>/...` (with `--with-path`:
`Icarus/Binaries/Win64/ue4ss/Mods/<Name>/...`) outside the type matrix, and `.modpack.json` gains
`ue4ss: [{name, kind}]` only when present; no components keeps the output byte-identical.
`--type bundle` writes one numbered per-mod archive (`01_<Name>.EXMODZ`/`.patch.zip`/`.MODPACKZ`/`.pak`
by the mod's channel) plus `ue4ss/Mods/<Name>/` folders and `.bundle.json`; a pure-UE4SS mod is a
folder-only record; an empty bundle exits `3` with `bundle needs at least one mod archive or
component`. `--container` may be `.MODPACKZ`; containers whose ecosystem usually ignores UE4SS
content warn once suggesting `.MODPACKZ`.

- **`--with-path`** (alias `--withpath`, shared with deploy; 0.2.233): place components under
  `Icarus/Binaries/Win64/ue4ss/Mods/<Name>/` (bundle root and normal containers alike); with
  `--with-ue4ss` the extracted core sits under `Icarus/Binaries/Win64/` too.
- **`--with-ue4ss [<version>]`** (0.2.233, D-D/D-E/D-F/Q1/Q2/Q3/Q8): include the verified official
  UE4SS release zip (bare = `latest`; `latest` or `x.y.z`; unknown version exits `1` listing
  available versions). Placement is type-dependent: `exmod` → extracted `dwmapi.dll` + `ue4ss/**` at
  the container root; `minimal`/`none`/`mixed`/`patch`/`bundle` → the release zip inside
  `_ue4ss_install/<asset>` (e.g. `_ue4ss_install/UE4SS_v4.0.0.zip`) - with `--with-path` everything
  is extracted at game-root paths (`Icarus/Binaries/Win64/dwmapi.dll` + `.../ue4ss/**`). The chosen
  version/asset is recorded in container metadata (`.modpack.json` recipe `core` / `.bundle.json`
  `core`) and JSON `core`. `_ue4ss_install/` is never payload, never extracted for `.modpack*`, and
  repack carries it idempotently. Only the verified official release is injected (never loader files
  from inputs).
- **Readme notice (D-I/Q6)**: readmes IMC generates carry the bold ⚠️ UE4SS line with the core
  version (explicit → container `core.version` → config pin → installed managed core → `latest`);
  `.modpack*` containers are exempt, EXMODZ carries no content-root `readme.txt`. 2+ mod generated
  readmes also end with the raw `<modpack ... />` tag unless config `add_modpack_tag` is `false`;
  `.modpack.json` `pack.version` is the real merged spec version (e.g. `1.0+2`). Full rules,
  manifest schema and JSON shapes: [UE4SS assets](imc-ue4ss-assets.md).
With the default `archive_backend="wasm"` (0.2.233), 7z containers try installed
7-Zip first and fall back to the embedded 7z wasm module when it is missing or fails; ZIP-shaped
containers use `Bun.Archive`, so no 7-Zip install is required. With `archive_backend="native"`, 7z write/read
requires 7-Zip: a missing tool makes `imc pack` exit `3` naming `imc setup 7zip`, and extraction
reports an error naming `imc setup 7zip`; it never silently falls back to zip. See
[archive backend](imc-archive-backend.md).
The containers are also `modinfo.json` `files` keys and archive suffixes everywhere (see below).

**One channel per type (D18).** No container carries another type's channel: merged
`data/**/*.json` dumps ship only with `--with-data`, `*_Script.txt` exists only inside `mixed`'s
`_imc/`, root `*.patch`/`mod.info` only in `patch`, `_imc/` and `.modpack.json` only in
`mixed`/`minimal`. A root `*.EXMOD` is always replaced by the container identity, never shipped.
The planner (`planPackContainer()`) filters by these rules; it never copies the content root and
adds to it.

**Scripts are baked, never shipped (D19).** IMM does not execute laanp scripts, so every type but
`mixed` bakes the script effect into rows/patches and strips the file. There is **no constituent
eligibility gate** for `pack` (D13): a script or CrystalFerrai mod packs like any other, unlike the
repack `exmod` gate that refuses such constituents.

## Delta generation (the only new logic)

- `exmod` rows are regenerated: each merged table (sorted by relative path) is run through
  `convertTableExmodTarget({force: false})` against `readBaseTableText(gameDataDir, rel)`, then
  `buildExmodDocument(identity, plans)` writes `Extracted Mods/<name>.EXMOD`. Constituent specs are
  never copied. `unchanged` adds nothing.
- `patch` reuses the normal `--recoverable patch` pass (forced by `packMode = 'patch'`, even for one
  mod): `diffTable`/`planTablePatch`/`verifyTablePatch` for tables, `diffAssetJson`/`planActorPatch`/
  `verifyActorJson` for captured game pairs.
- **An inexpressible table is exit `3` (D21), never a silent drop**: the message names the table, its
  reason and the alternatives (`--with-data`, `--type mixed`, `--type patch`). With `--with-data` the
  merged dump ships instead, is listed in `delta.payloadOnly`, and a warning is printed.
- `none` carries no table data at all: a merge that touched tables refuses (exit `3`) unless
  `--with-data` (D23).

## Identity and `--name`

`--name <base>` renames the container **and** the inner identity (D4): the `exmod` payload root,
`Extracted Mods/<name>.EXMOD`, `mod.info`, and the recipe's `pack.base`. The container stem and the
inner `fileName` sanitize spaces to `_`; the display name keeps the resolved base. Placeholders:
`<week>` (the `--week`/cached content week), `<version>` (source spec version, or `1.0` for a merge),
`<name>`/`<basename>` (the default base), `<ext>` (empty). This is `resolveNamedBase()` in
`app/commands/deploy.ts`, the same resolver deploy's `--name` uses.

Default base (`packDefaultBase()`): merged = the merged pack base (`IMC_Merged_Mod`, or the
`--out <file>` base); one mod = the mod's own name. `pack` forces the merged artifact set for a
single mod too (recipe/ledger/`_imc/` staging), so a single-mod container never leaks the source
spec or script into the payload (D24). The merged readme and the "Merged *.EXMOD written" log stay
2+-mod-only.

## `--id`, `type` and the owner ladder

`--id <value>` sets the owner-qualified id written to the `.EXMOD` header and `mod.info`; it is
independent of `--name` (which stays the container/payload-root base). Grammar: `owner/name` = both,
`owner/` = owner only (name derived), bare `name` = name only. Owner ladder: explicit `--id` >
env `IMC_MOD_ID_OWNER` > config `mod_id_owner` (default `null`) > OS user > `imc-convert`. An id that
already carries an owner is preserved verbatim; `--id` only replaces the name when no owner is given.
`--id` is refused (exit `1`) on every command except repack, `pack` and `convert`.

The `patch` info-only `<name>.EXMOD` gains `type: "patch"` immediately after `version` (the merged
repack spec does the same for its effective mode). The `exmod` spec and every `convert` spec stay
type-less. See [generated mod identity](imc-mod-identity.md).

Every container build also bumps the spec `version` `+<n>` build counter and writes a version-keyed
`changed` entry after `type`, continuing from the spec the previous build left in
`repack_build/<build>`. A plain repack has no pack identity, so its bump is prompt-only. See
[version build counter](imc-mod-identity.md#version-build-counter-and-changed-02172).

`imageURL` and `readmeURL` from the single source spec are copied into the generated info-only or
delta `.EXMOD` right after `description` (before `Level2`) when non-empty; absent fields are omitted
and merged identities do not carry them. See
[source display URLs](imc-mod-identity.md#source-display-urls-02189).

## `--out`

- **Trailing `\` or `/` = directory** (created when missing): the file is
  `<identity.fileName><selected-container-ext>`. The default is `packed_dir` (config key, relative
  under `app_temp_dir`, default `<app_temp_dir>\packed`). Repacked `.pak` files keep using
  `pak_output_dir`.
- **Everything else = a file**, kept verbatim. The container extension is appended only when the
  basename has no non-empty extension (trailing dots are stripped first), e.g. `--out D:\dist` writes
  `D:\dist.MODPACKZ` (for `modpackz`) and `--out out\name.` writes `out\name.MODPACKZ`.
  ⚠️ Behaviour change accepted 2026-12-16: directories now require a trailing separator; a bare
  `--out D:\dist` is a file, not a directory.
- An explicit file extension that disagrees with `containerType` is allowed: the file is written
  verbatim and a warning is printed (text mode) and collected in `summary.warnings[]`.
- A re-run overwrites the container (update semantics, like a repack).

## Refusals and exits

Usage errors (exit `1`): missing both `--type` and `--preset`, invalid `--preset`/`--type`/
`--container`, the `bundle` ↔ `bundlezip` cross-flag refusals (on the resolved selection), `--preset`/
`--type`/`--container` outside `pack`, `--recoverable`, `--recover-data-only`, `--deploy`, `--data <dir>` (the
game-data override; `--with-data` is the dump flag), the deploy-only flags (`--target`, `--compress`,
`--readme`, `--secure`). `--with-path` (alias `--withpath`) and
`--with-ue4ss [<version>]` are accepted on `pack` and `deploy` (refused elsewhere, including help).
`--edit`/`--editid`, `--modlist`/stdin and the merge-safety flags (`--force`, `--force-uassets`,
`--force-reorder`, `--merge-uassets`) are supported.

Exit `3`: merge failure, inexpressible table without `--with-data`, `none` with table changes, an
empty bundle (`bundle needs at least one mod archive or component`), a duplicate container entry
(case-insensitive, e.g. a payload folder vs the manifest folder), an archive-write failure, and (on
`archive_backend="native"`) a 7z container when 7-Zip is missing (names `imc setup 7zip`). Exit `0`:
container written.

## `--json`

Stdout is one streamed document: `{"mods": [` with one input mod name string row per mod in
final merge order, `,` lines between rows, then closing `"ok"`/`"error"` and a nested `summary`:

```json
{"mods": [
"A"
,
"B"
],
"ok": true,
"error": null,
"summary":
{"type":"exmod","containerType":"exmodz","name":"IMC_Merged_Mod","container":"<abs path>","ext":".EXMODZ","entries":42,"bytes":12345,"withData":false,"week":"260","mods":["A","B"],"delta":{"rows":12,"patches":0,"dumps":0,"payloadOnly":[]},"warnings":[]}
}
```

`containerType` is the selected container token; `ext` is the **actual output extension** (the
container extension for a directory target; the explicit file's own extension - or the appended
container extension - for a file target). `delta` is `{rows, patches, dumps, payloadOnly[]}` for
`exmod`/`patch` and `null` for `mixed`/`minimal`/`none`/`bundle`. Since 0.2.206 the summary also
carries `ue4ss: [{name, kind, folder, entries}]` and (only when non-empty, except bundles where it is
always an array) `conflicts: [{name, kept, skipped}]`; a bundle emits `type:"bundle"`,
`containerType:"bundlezip"`, `delta:null` and `bundle: {mods, file, archives}`. Since 0.2.233 the
summary carries `core` (`null` when `--with-ue4ss` was not used, else
`{version, asset, placement, folder, entry, verified, sha256}`). A failure closes the
open stream with `ok:false`, `error:["abort","PACK_FAILED","<msg>"]`, summary `container:null`,
`type` and the warnings, exit `3`.
The repack `pak` document is never emitted on this path.

## Archive-kind table and archive surfaces

`app/mods/mod_files.ts` holds the ONE archive-kind table (`ArchiveKind {token, suffix, format}`):
`PACK_CONTAINER_KINDS` (the seven pack containers, `bundlezip`/`.bundle.zip` after `patchzip` and
before `modpackz`, `modpackz` 7z) plus input-only `pak`/`.pak`, `exmod`/`.EXMOD`, `modpak7z`/
`.MODPAK7z` and `modpakz`/`.MODPAKZ` make `ARCHIVE_KINDS`.
`archiveKindForPath()` does case-insensitive **longest-suffix** matching (so `.bundle.zip` is not
`.zip`, `.patch.zip` is not `.zip` and `.patch.7z` is not `.7z`); `stripArchiveSuffix()` removes the
longest recognized suffix; `isArchiveFileName()` tests membership. Everything derives from this
table: `ARCHIVE_PROBE_EXTS`, `ARCHIVE_SUFFIX_RE`, the `pickModFile()` key ladder
(`exmodz > bundlezip > zip > modpackz > patchzip > patch7z > 7z > exmod > pak > nexus >
any other archive-looking key > legacy flat file`), `mirPayloadExt()`, `lrp` folder/file scanning, operand
id/base-name stripping, download URL kind detection, verification (`PK` for zip, `37 7A BC AF 27 1C`
for 7z), extraction routing, embedded-archive discovery, pin candidates, merged-download detection,
the GitHub release asset filter, deploy archive probing, dependency/mod match stripping and the help
`<mod>` variations. `imc unpack`, `imc mods extract` and a repack (the file itself, or its unpacked
tree) all work for every container. A `.MODPACKZ`/`.MODPAK7z` archive whose bytes are actually ZIP
is sniffed and read as zip (legacy `.MODPACKZ` compatibility; the sniff only picks the unpack, and a
handler modpack trigger repacks + deploys legacy zip `.MODPACKZ` like 7z).

`writeArchiveStaged()` (`app/platform/archive_backend.ts`) is the CFG-aware writer used by pack
containers and deploy: on `wasm` it tries installed 7-Zip first for 7z with the embedded wasm module
as fallback, writes zip through `Bun.Archive` and falls back to the native ladder on unsupported
errors; on `native` it delegates to `writeStagedArchive()`/`writeZipArchive()` unchanged.
`writeZipArchive()` in `app/platform/zip_tools.ts` owns the native ladder: zip uses 7z `-tzip` →
Info-ZIP `zip -@` → bsdtar `--format=zip`; `format: '7z'` uses only 7z `-t7z` and fails naming
`imc setup 7zip` when 7-Zip is absent. Invariants: the stale archive is removed before every rung,
success is exit `<= 1` **and** a non-empty file, the file list goes to the tool's stdin (never a
shell string), and `bsdtar -a` is never used (it keys the format off the extension). Extraction routes
7z containers through native 7-Zip first with the wasm module as fallback (`only7z`), never a zip
fallback.

## Code map

- `app/commands/pack.ts` - grammar only: `PACK_TYPES`, `PackType`, `parsePackType()`,
  `PACK_CONTAINERS`, `PackContainer`, `parsePackContainer()`, `PACK_PRESETS`, `PackPresetName`,
  `parsePackPreset()`, `resolvePackSelection()`, `defaultPackContainer()`,
  `packContainerExt()`, `packContainerFormat()`,
  `packOutLooksLikeFile()`/`packOutHasExt()`/`packOutFileName()`/`packOutExtMismatch()`,
  `packDefaultBase()`, `packCommandProblem()`. Never imports `main.ts`.
- `app/mods/mod_files.ts` — the ONE archive-kind table and every derived archive surface (probe
  ladder, suffix regex, `pickModFile()` ladder, kind/suffix helpers).
- `app/asset/pack_bundle.ts` — `.bundle.json` schema v1 (`BUNDLE_MANIFEST_NAME`, `BUNDLE_SCHEMA_VERSION`,
  `bundleOrderPrefix()`, `buildBundleManifestText()`, `readBundleManifest()`, `normalizeBundleManifest()`).
- `app/asset/pack_container.ts` — planner/writer/delta: `planPackContainer()`, `writePackContainer()`,
  `planExmodDeltas()`, `packInfoSpec()`, `collectContentFiles()`; `ue4ss/Mods/<Name>/` (or
  `Icarus/Binaries/Win64/ue4ss/Mods/<Name>/` with `--with-path`) plan entries, `--with-ue4ss` core
  entries (`dwmapi.dll` + `ue4ss/**` or `_ue4ss_install/<asset>`), recipe `ue4ss`/`core` keys and
  JSON `ue4ss`/`conflicts`/`core`. `writePackContainer()` stages the
  whole plan into a throwaway `imc-pack-*` dir under the OS temp dir — hardlink when possible, copy
  otherwise, in-memory bytes for generated files — and hands that dir to `writeArchiveStaged()`
  (`platform/archive_backend.ts`, CFG-aware 7z native-first with wasm fallback / `Bun.Archive` zip
  with native fallback) as its
  `cwd`, so no source tree is written to and the archive's entry names come from the stage root. The
  stage is removed in a `finally`; an empty plan throws, and a failed write never leaves a partial
  archive because the writer removes the target before each rung.
- `app/commands/pack.ts` — `runPackCommand()`/`resolvePackBaseName()`/`buildPackIdentity()` (the
  identity helpers moved here in rework phase 5c).
- `app/commands/repack.ts` — `runRepackCommand()`: the `PackTarget` seam (container tail, the
  `.MODPACKZ` surface) shared with the bare repack; the `bundle` branch (numbered per-mod inner
  builds, root components, `.bundle.json`).
- `app/platform/ue4ss_mod_folders.ts` — component detector/manifest; see
  [UE4SS assets](imc-ue4ss-assets.md).
- `app/platform/mcp_server.ts` — typed tool `imc_pack_container` (separate from `imc_pack`, which
  stays the repack path); `mods` is the only required field — `preset` (canonical names + aliases
  enum) and/or `type` (`bundle` included) must be supplied, else the handler throws naming both;
  `container` accepts the eight tokens (`bundlezip` included), with the `bundle` ↔ `bundlezip`
  pairing validated by the CLI after the preset/override merge.

## Tests and probes

- `tests/test_pack_container.mjs` — planner matrix, container grammar/defaults/extensions/formats
  (incl. `bundlezip`, `--type bundle` defaults/refusals, root `ue4ss/` entries, recipe `ue4ss` and
  `conflicts`), `--out` naming + mismatch warning, archive-kind helpers, `mirPayloadExt`/`resolveMirDoc`
  keys, 7z/zip verification magic, `planExmodDeltas` (converted / unchanged / refused), `--preset`
  table/alias parsing, `resolvePackSelection()` overrides and preset grammar refusals, input-only
  `modpak7z`/`modpakz` keys, legacy zip `.MODPACKZ` sniffing (234).
- `tests/test_pick_mod_file.mjs` — the `pickModFile()` key ladder.
- `tests/test_ue4ss_units.mjs` (52) and `tests/probe_ue4ss_pack_e2e.mjs` (125) — UE4SS components,
  bundles, extraction normalization, repack side carry and deploy; see
  [UE4SS assets](imc-ue4ss-assets.md#code-map-and-tests).
- `tests/probe_pack_command_e2e.mjs` — every type, `--with-data`, `none` refusals, `--name` +
  placeholders, `--out` dir/file matrix (trailing separator, dotless append, wrong-ext warning),
  grammar/`--container` refusals, all container envelopes (suffix, `containerType`/`ext`,
  magic bytes, 7z unpack, type/container crossing), `.MODPACKZ` (7z) unpack→repack, legacy zip
  `.MODPACKZ` (zip bytes under the name) sniff + repack to a pak (V12z), merged `exmod` deltas,
  `--preset` end-to-end (all four presets + aliases/case, field-wise flag overrides, preset
  refusals; `modpack7z` gone; 156 checks).
- `tests/test_zip_backends.mjs` V20/V21/V22 (51 checks) - `.MODPACKZ` write/re-extract, `only7z` chain,
  `-t7z` writer, `backend`/`durationMs` timing text/report vectors and `backendOutputLabel` canonical
  backend labels; `tests/test_repo_parsers.mjs` L-series - `lrp` new container keys; `tests/test_mcp_server.mjs`
  — `imc_pack_container` argv vectors; help/golden probes pin the usage rows.

## Links

[pack flow](imc-pack-flow.md) · [scripts and CF](imc-scripts-and-cf.md) ·
[repackability](imc-repackability.md) · [UE4SS assets](imc-ue4ss-assets.md) ·
[deploy](imc-deploy.md) · [terminology](imc-terminology.md) · [MCP server](imc-mcp-server.md)
