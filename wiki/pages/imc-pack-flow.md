---
type: entity
area: pack
updated: 2027-01-02
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-06-todos-repackability, 2026-12-18-todos-ue4ss, 2026-12-23-todos-ue4ss-rework, 2026-12-24-user-distribution-pack-note, 2027-01-01-user-handler-modpak-rework]
as-of: 0.3.248
---

# Pack flow, naming, modbundles and extraction

## The pack flow

`imc <mods...> [--edit] [--editid <setid>] [--deploy] [--week [<n>]] [--data <dir>] [--out <dir>]`

Builds `repack_build/<buildName>/Icarus/Content/`, merges, packs via repak (primary) or UnrealPak
(fallback), optionally deploys to the game's `Paks/mods` (with a `w<num>` subfolder).

### Container output (`imc pack`, 0.2.169)

`imc pack <mods> --type <none|minimal|exmod|mixed|patch|bundle>` is **not** a repack mode: it is a
separate command that runs the same merge (`runPackFlow()` with `PackTarget = 'container'`) and
serializes the finished tree into one of the seven containers (`.EXMODZ`/`.zip`/`.patch.zip`/
`.bundle.zip`/`.MODPACKZ`/`.patch.7z`/`.7z`, chosen by envelope-only `--container`;
`.MODPACKZ` is **7z**; defaults `.EXMODZ`/`.MODPACKZ`/`.patch.zip`/`.bundle.zip`), stopping before
the response file, the pak backend, the merged `.md` and `--deploy`. `.MODPACK7z` is removed; a
legacy zip `.MODPACKZ` is sniffed by magic bytes, still read (unpacked as zip), and repack + deploy like 7z on a modpack trigger. The `.MODPAK7z`/`.MODPAKZ`
handler archives are `imc deploy --preset pak7z|pakz` outputs (input-only for pack/unpack). Preferred
distribution shape: distribution pack preference. `--type bundle` is the exception to "same merge": it
skips the cross-mod merge and emits one numbered per-mod archive plus `ue4ss/Mods/<Name>/` folders
and `.bundle.json`. No pak tool is required (the engine gate still runs), and the `--recoverable` mode
names are reused as the type vocabulary but are never accepted as flags. Single-mod runs force the
merged artifact set so the source spec/script never leaks into the container. Grammar, the per-type
content matrix, the container matrix, identity/`--name`, `--with-data`, refusals and the JSON
document live on [pack command](imc-pack-command.md); UE4SS components and bundles on
[UE4SS assets](imc-ue4ss-assets.md). Every container is a first-class archive kind everywhere
(`unpack`, `mods extract`, name resolution, deploy probing); since 0.2.233 7z containers try
installed 7-Zip first with the embedded 7z wasm fallback and ZIP-shaped containers use
`Bun.Archive` by default (`archive_backend="wasm"`); with `archive_backend="native"` 7-Zip is
required ([archive backend](imc-archive-backend.md)).

**`runPackFlow()` is the only merge implementation.** `pack` reuses the same resolve → payload →
table → asset → gate helpers as a repack; its tail only consumes the finished tree. Extracting that
merge into a `buildMergedTree()` returning a result object was considered and rejected: the body is
~2.4k lines with ~50 exit sites, so the seam (`PackTarget`) plus a serialization tail is the cheaper,
lower-risk shape. Keep new pack behaviour in the tail or in a helper the repack path also calls — never
clone a merge step into `pack`.

### Pak backend selection (v0.1.113)

`config.pak_tool` is `"repak"` (default) or `"unrealpak"` and picks the backend tried **first**; the
other stays as fallback (`pakToolOrder()`). `setup all` installs repak unless `pak_tool="unrealpak"`,
in which case it installs UnrealPak, and ends by naming the only target it did not trigger (the
unselected pak tool); its final informational `duckcli` and `opencode` reports print a short status
when installed and the full instructions otherwise. `--unpacker` overrides the choice per run
and uses that backend alone. The retired boolean `force_unrealpak` is still read when `pak_tool` is
unset (`true` → `unrealpak`, `false` → `repak`) and is dropped from the sparse store once migrated;
an explicit `pak_tool` always wins, and an invalid value falls back to `repak`.

`setup repak` downloads the pinned v0.2.3 asset for the **current OS/arch** into `app_temp/repak/`
(Windows x64 → `.zip`, Linux x64 → `.tar.xz`) and names it `repak.exe` on Windows, `repak`
elsewhere. On an interactive TTY the download streams to disk and shows the shared live
`Downloading repak v0.2.3 (<total> MB)` progress block on stderr (two-row pip/uv-style block with
bar, `written/total MB`, speed and elapsed, same display as `imc mods download`; `--no-progress` /
`IMC_NO_PROGRESS=1` disables it). v0.2.3 publishes no macOS
or arm64 build: those platforms get a clear error and must
supply the binary at that fixed path (UnrealPak is Windows-only too). When repak is already
installed, `setup repak` now prints the installed `repak --version` next to the pinned release (no
auto-update). `setup repak --check` is the read-only form (exit `0` match, `3` missing/mismatch,
`--json` carries `installed`/`pinned`/`matches`); `--force` removes the binary and re-downloads the
pin. The two are separate runs: `--check` is read-only, so `--check --force` is refused (exit `1`).
`--force` is accepted by `setup data`/`all`/`repak`/`wiki`/`ue4ss` and `setup opencode now` only
(0.1.141; `uassetapi` dropped out in 0.1.145 when it became report-only; `opencode` gains it with
`now` in 0.2.195; `ue4ss` in 0.2.205, where `--force` installs/replaces unmanaged/partial files);
`--latest` is accepted by `setup opencode now` only (0.2.196); `--uninstall`, `--pin` and `--unpin`
are accepted by `setup ue4ss` only (0.2.205, pin grammar 0.2.233); `now` is accepted by `setup opencode` and `setup rclone` only (`now` on `ue4ss` was removed in 0.2.233; `setup rclone now` downloads the pinned rclone release into `rclone_dir` and takes no `--force`/`--latest`). Every other setup target has no `--force`
switch and rejects it rather than ignoring it. `--with-path` (alias `--withpath`) and `--with-ue4ss
[<version>]` are accepted by `imc deploy` and `imc pack` only (0.2.233).

### Engine and pak gate (0.1.136)

The pack writes the pak version the **game** uses, read from `repak info` (`V11` fallback when the
game/repak is unavailable), instead of a hardcoded `V11`. A detected version above repak's ceiling
(`REPAK_MAX_PAK_VERSION = 11`) refuses the repak attempt rather than silently writing V11.

Before packing, the finished build tree's cooked `.uasset` headers are read (fixed header only, no
wasm, no `.uexp`). UE4 assets pass and are packed unmodified; a UE5 asset is refused unless the
**selected** backend can emit that engine (0.1.137: `config.asset_backend`, default the UE4.27
`uasset-wasm`; see [UE5 asset backend](imc-ue5-asset-backend.md#imc-wiring-01137),
[convert assets](imc-convert-assets.md) and [engine compatibility research](imc-engine-compat-research.md)).
Version bytes are **never** rewritten: a header rewrite is not a re-cook.

0.1.140 makes the gate **decision-based**: pack, convert and the merge game base ask the active
backend for `ok`/`recook`/`refuse` instead of "is it UE5?". With the UAssetAPI sidecar a UE5 asset is
a `recook` and the pack proceeds; the wasm backend still refuses. Before the first asset call the
detected generation is handed to the sidecar as `UASSET_WASM2_ENGINE` (the shipped wasm module has no
input). IoStore containers (`.utoc`/`.ucas`) make the data extraction step refuse with a named cause
(repak cannot read them); a loose `_P.pak` may still be ignored by the engine, so the gate reports it.
The tool's format ceiling and the UE5.6+ discovery change are in
[pak-tool readiness](imc-pak-tool-readiness.md).

`imc status` (0.1.138) reports the same detection from a per-build cache: `Engine:`, `Game version:`,
`Game paks:` and `Engine gate:` in the text report, `.engine` in `--json`. The cache is keyed by the
appmanifest buildid, so the one stock-asset header probe runs once per game build; an undetected
engine is `unknown`, never a false refusal. Details:
[engine fingerprint](imc-ue5-asset-backend.md#engine-fingerprint-01138).

Order of operations: **input lists are read at the very top, before the prerequisite gate**, so a
missing/empty/bad list reports the input error first (no environment probing, no network). Then the
prereq gate, sources, `--edit` pause, build, deploy.

Source resolution is **extracted-first** — see [mod resolution](imc-mod-resolution.md).

### Repack inputs (2026-12-06)

The full design record (IMM ground truth, the 0.1.155 audit, decisions D1-D21 and the P0-P3 log) is
[repackability](imc-repackability.md); the sections below are the binding summary.

- **Clean extraction**: the pack flow's auto-extraction unpacks into a sibling staging dir and
  REPLACES `extracted/<name>`; it never merges into an existing tree. Re-extracting an archive used
  to leave stale payload from an older build in the folder, which then rode into the repacked pak.
  `imc mods extract` keeps its merge behavior and its locally-patched destination guard.
- **A folder of `.pak`s is not a mod**: an input holding root `.pak` files or a `w<week>/*.pak`
  layout (a game `Paks/mods` folder) is refused with exit 1 before any spec synthesis. Pass the
  individual pak or the mod archive.
- **Main spec**: one readable `*.EXMOD` wins; with several, exactly one merged-shaped spec
  (`Level2` + non-empty `Mods[]`) wins; anything else aborts with the candidate list — never the
  first glob hit.
- **A merged input is rebuilt, not packed as payload**: a `.modpack.json` recipe is used first
  (constituents in `Rank` order); otherwise a merged-shaped spec's `Mods[]` is expanded by `Rank`
  with a warning. The input pak's baked payload and stale merged `Rows` are dropped. Nested merged
  packs flatten recursively; a cycle or an unresolvable constituent exits 1. `copyModPayload` never
  ships `.modpack.json`.
- **Metadata is never payload**: `mod.info`, `*.patch` and `*.EXMOD` are consumed, and
  `convert-report.md`/`.json` (imc's own diagnostics written beside a converted folder) are skipped
  too, so a converted folder's pak carries the patched tables (plus the build-level spec), not its
  metadata.
- **UE4SS components are split out (0.2.206; side carry `ue4ss/Mods/<Name>` 0.2.233)**:
  `ue4ss/Mods/<Name>/` (canonical; old `ue4ss/<Name>/` and `UE4SS Mods/<Name>/` accepted on read)
  and detected component folders are excluded from the payload copy and never enter the `.pak`;
  `_ue4ss_install/` is never payload. A plain repack carries them beside the build at
  `<app_temp>/repack_build/<build>/ue4ss/Mods/<Name>/` (info line `UE4SS components carried (N): ... -
  they are not inside the pak`). `--deploy` copies them after auto-installing/updating the local
  game core (`installUe4ssCore`, trigger `deploy-auto`; required version = config pin or `latest`;
  failure skips the side components and logs `UE4SS core auto-install failed: <msg> - side components
  were not deployed`) and components land in the `ModsFolderPath`
  from `UE4SS-settings.ini` (else `<Win64>/ue4ss/Mods`). Container output re-emits them per the pack layouts (`.modpack.json`
  `ue4ss`/`core` / `.bundle.json` / detector). Bundle inputs attribute root components per child
  via `.bundle.json` (packing one extracted child inherits only its attributed folders; unknown
  attribution warns and includes none). Details: [UE4SS assets](imc-ue4ss-assets.md#repack).

### Merged recipe (`.modpack.json`, P1 2026-12-06)

- **Merged output only**: a pack with 2+ resolved sources writes exactly one fixed-name
  `Icarus/Content/.modpack.json`; a single-mod pack writes none (it IS the mod and keeps its own
  spec + script). The recipe is build metadata — never payload, never copied next to the pak, never
  deployed, and always regenerated from the build's actual sources (an input's recipe is read as
  that pak's recipe, then discarded). It is written regardless of `pack_modmeta`.
- **`pack` block**: `{base, version, week}` where `version` is the **real** merged spec version
  (`packIdentity.version` - e.g. `1.0+2` after the pack bump - and `1.0` for a plain repack with no
  pack identity), never a hardcoded `1.0`; `createdAt` is the manifest ISO stamp. The same values
  feed the generated readme's `<modpack ... />` tag ([UE4SS assets](imc-ue4ss-assets.md#modpack-readme-tag)).
- **UE4SS recipe key (0.2.206; canonical path 0.2.233)**: a container that carries
  `ue4ss/Mods/<Name>/` folders adds `ue4ss: [{name, kind}]` (and `core` with `--with-ue4ss`); a
  container without components keeps the recipe unchanged. Extraction canonicalizes these folders to
  `ue4ss/Mods/<Name>/` and writes `.imc-import.json`; old `ue4ss/<Name>/` is accepted on read.
- **Recorded per constituent** (`rank` order): `modName` (resolved extracted-folder basename, equal
  to `Mods[].ModName`), `displayName`, `fileName`, `modid` (CrystalFerrai `mod.info` id), `patched`,
  `version`, `week`, `specSha256`, `channels` (`EXMOD`/`LaanpScript`/`CrystalFerraiPatch`/`Payload`),
  `payloadOnly`, and the pin block below. The merged `*.EXMOD` keeps IMM `Mods[]` (folder name + rank);
  `Rows` follows the [output mode](#merged-output-modes-01159) - `[]` for `none`/`minimal`/`mixed`,
  the merged deltas for `exmod`. `channels` is provenance only (a repack never reads it); `payloadOnly` means "no EXMOD
  spec and no CrystalFerrai metadata" (`!spec && !cf`), not "ships only payload" — a spec with zero
  deltas can be `channels:["Payload"]` with `payloadOnly:false`. `game` is a creation stamp (build
  id, content week, engine/pak evidence): `engine` `{generation, version, source}` — `generation`
  from the asset header, `version` the exact build from the game exe's PE version resource
  (`4.27.2`, `source: "game-exe"`; `version`/`source` null when unreadable) — and `pak`
  `{generation, version, iostore}` (legacy pak version + name, IoStore switch; omitted when not
  detected). A repack carries the stamp forward untouched.
- **Pins**: when the mod is in `<downloads>\.imc-pins.json`, record `pinned`, `pinnedVersion`,
  `pinKind`. A permanent pin keeps its stored version; an update-tier pin records the version
  actually packed. `--force` never edits the store.
- **Minimal strips per-mod artifacts**: minimal merged output stages no per-mod `*.EXMOD` and no
  laanp `*_Script.txt` (they are used at merge time, not shipped). The merged spec and the readme
  still ship.
- **Repack resolves by identity**: `id:<modid>` → `fileName` → `modName`, in `Rank` order; an
  unresolved constituent exits 1 with a `Tried:` list. A pinned constituent must supply the exact
  `pinnedVersion` (extracted copy or a `<name>_v<version>` download/`_pinned` archive); missing = exit
  1 (with scanned versions in `Tried:`), unless `--force` builds newest and records `pinned: false`
  + `forcedPin: true`. Non-pinned version drift warns with old/new. A nested recipe whose
  `packMode` differs from the outer output warns and adopts the outer mode.

Legacy packs with no recipe still rebuild from `Mods[]` by `Rank` with a warning, and never re-apply
their stale merged `Rows`.

### Recoverable mode and the ledger (P2/P3, 2026-12-06)

> [!warning] Superseded by [merged output modes](#merged-output-modes-01159)
> The flat, neutral-named `_imc/` staging (`spec.json`, `script.txt`, `mod.info.json`, "never a
> `*.EXMOD`") described by this 0.1.156 section was replaced in 0.1.159 by the four explicit modes;
> legacy `packMode:"recoverable"` recipes still read as `mixed`. The `exact`/`baked` ledger rules
> below still apply.

### Merged output modes (0.1.159)

`--recoverable [false|minimal|exmod|mixed|patch]` picks the shape of a merged output; a bare
`--recoverable` is `auto`. Config `force_recoverable` (default `"minimal"`, `null` = enforce
nothing) is the fallback when no input recipe exists. Precedence: CLI flag > input recipe mode (a
repack adopts it) > config > `minimal`; a repack ignores the config unless a flag overrides it.
`exmod`, `mixed`, `patch` and `none` are mutually exclusive with each other; auto logs which mode it
chose and why. `=` is accepted on every flag; the token after `--recoverable` is consumed only when it
is a valid mode.

| mode | recipe | merged EXMOD `Rows` | `_imc/` | rebuild source |
| --- | --- | --- | --- | --- |
| `none`/`false` | no | `[]` | none | the mod store (IMM-identical) |
| `minimal` (default) | yes | `[]` | none | recipe + mod store |
| `exmod` | yes | merged rows | `<rank> <mod>/<mod>.EXMOD` (shipped specs with real rows) | store preferred, per-mod rows fallback |
| `mixed` | yes | `[]` | full `<rank> <mod>/` folders (spec/script/patch/payload) | the folders only, fully offline |
| `patch` | yes | `[]` (info-only spec) | none | recipe + mod store; the flat `.patch` set is the artifact |

- **`none`** writes no recipe and no `_imc/`: the IMM-identical build. Only the original mods can
  rebuild it. **`minimal`** stores the recipe only; a repack re-resolves every constituent from the
  store, so it is not offline and a now-unavailable mod is a hard failure.
- **`exmod`** also writes the merged deltas into the root `<base>.EXMOD` and copies each
  constituent's own `*.EXMOD` to `_imc/<rank> <mod>/<mod>.EXMOD` — only shipped specs that carry
  real (non-`EndOfMod`) rows; no synthesized specs, no script/patch copies. A constituent that needs
  the laanp-script or CrystalFerrai-patch channel is ineligible: the pack aborts exit `3`, names the
  offenders and points at `--recoverable mixed`. A constituent without a shipped spec replays from
  the store only; a repack prefers the store and falls back per mod to the shipped rows with a
  warning, while `--recover-data-only` forces that rows-only replay (a payload-only constituent with
  no shipped spec aborts and names `--recoverable mixed`). The merged root `Rows` keep one delta row
  per constituent per table in rank order (not collapsed into one table delta) — they exist for the
  rows-only replay, never for this build.
- **`mixed`** writes one fully self-contained folder per constituent under
  `Icarus/Content/_imc/<rank> <mod>/`: the shipped spec as `<mod>.EXMOD` (real rows), every
  `*_Script.txt` at its relative path, `patch/*.patch`, and the required payload (delta-covered data
  dumps, archives, readmes and build metadata stay out; the copied files are listed under
  `artifacts.payload`). A script is listed in both `artifacts.scripts` and `artifacts.payload` because
  the folder has to be complete on its own. No synthesized EXMOD, no `mod.info`, no neutral sidecars —
  identity lives in the recipe. A repack re-merges those folders with **no** mod store and no original
  payload.
- **`patch`** (explicit only, never auto) keeps the working merged pak and adds a flat
  CrystalFerrai patch set at the content root: `patchFileNameFor()` per table/asset
  (`Character__D_CharacterGrowth.patch`, `BP__Player__BP_X.uasset.patch` - the same D8 naming
  `imc convert` uses), `mod.info`, and an info-only merged `<base>.EXMOD` (`Rows:
  [{"CurrentFile":"EndOfMod"}]`). No `_imc/`. Each table document is `diffTable` + `planTablePatch`
  against the game dump (the merge base, so removals are safe) and self-checked with
  `verifyTablePatch`; an asset document is `diffAssetJson` + `planActorPatch` against the captured
  pristine game pair (`cfGamePairs`) and self-checked with `integrateActorAsset` + `verifyActorJson`.
  An asset with no captured game pair ships baked (no `.patch`). CF reads `.patch` documents from a
  folder/zip input, never from a mounted pak, so the in-pak set is inert (no double-apply); a repack
  re-resolves like `minimal`. `--recover-data-only` contradicts the info-only spec and is refused
  (`--recoverable patch` + the flag is a usage error, exit `1`; a config-forced `patch` hits the
  pack-mode guard, exit `3`).
- Auto (`--recoverable` bare) picks `exmod` when every constituent is rows-only, else `mixed`; it
  never picks `patch`.
- `_imc/` is inert rebuild metadata, not a duplicate of the pak payload: the game/IMM ignore it and
  `copyModPayload` skips it, while the rank-prefixed payload files (including each mod's own readme)
  remain ordinary pak content. A `*.EXMOD` under `_imc/` with real rows is legal.

### The ledger (P3, 2026-12-06)

- **Nothing is silent**: every table/asset the pak ships is classified in the recipe's `tables`
  ledger. `exact` = rebuilt in-memory from a delta/script/CF channel; `baked` = a frozen payload
  copy or cooked asset with no channel; `new` = a table the game dump has no base for (patch mode:
  it ships as a full dump, not a loss). In patch mode an `exact` entry carries `artifact` (the
  emitted `.patch` file). A baked entry is warned at pack time, naming the table/mod
  and the `imc convert <mod>` command, and carried into the recipe. The warning is mode-aware: with
  `mixed` the payload copy also lives in `_imc/`, so an offline repack carries the same file as-is
  (not re-derived from the game dump); `exmod` stages no payload, so without the mod store that table
  genuinely cannot be rebuilt offline.
- **Offline repack** re-merges from `_imc/` (or the store) against the **current game dump** — the
  source pak's payload is not used. Baked entries warn again and survive into the new recipe (a
  repack cannot re-derive them without the original mods and never auto-converts).
- **Self-check**: the source recipe's `exact` tables are compared against the rebuilt ledger; a table
  that no longer reproduces as `exact` is warned and recorded `unrecoverable` instead of shipping a
  quietly different pak.
- **`--json` `modpack` block** (merged only): `{mode, constituents[], patches?[],
  degraded[], unrecoverable[]}`. `patches[]` (patch mode only) is `{file, kind: table|asset, target}`
  per emitted CF document. `degraded[]` lists every baked/unrecoverable entry (`{table, status,
  producedBy[], reason}`); a degraded build still exits `0` (JSON is the machine signal, warnings the
  human one).
- Repacking never auto-converts and never carries a stale manifest: `.modpack.json` and `_imc/` are
  excluded from payload and regenerated every build. The root merged spec is never replayed during a
  repack (only the per-mod `_imc/` entries), so rows never double-apply.
- **Manifest-less discovery**: a pak without a recipe expands a merged-shaped root spec (`Level2` +
  `Mods[]`) plus ranked `_imc/<n> <mod>/` folders in numeric order (same-depth hits sort by name);
  without ranked folders it falls back to `Mods[]` with a warning and points at `imc convert` when a
  table cannot be reconstructed.
- **Legacy `packMode:"recoverable"`** (≤ 0.1.158 flat `_imc/` staging) stays readable and is
  normalized to `mixed`.

### Duplicate inputs are a hard error (v1.0.0.42)

The input list is checked twice: raw normalized spellings before any resolution (identity = lowercase
+ space/underscore runs collapsed, so IMM and CLI spellings collide correctly), then resolved
identities (same directory, or same normalized resolved name). `Duplicate mod input: ...` + **exit 3**
— never a silent dedupe. `--force` does not bypass it (merge-safety bypass only, not input validation).

### `--modlist <file|->` (v0.1.79)

Repack inputs from a file or stdin, **combinable with positionals**. Three sources — positional
operands, `--modlist <file>` (repeatable), stdin (`--modlist -` or a bare `-`, usable once) — expand
in **command-line order**, because merge order = input order (F6). The user's argv is the authority,
not a source-class precedence.

List shapes: plain text (one mod per line, `trim`med, blank and `#`-comment lines skipped), a `.EXMOD`
file read as a merged spec (`Mods[]` sorted by numeric `Rank`), or stdin. All errors are
`ExpectedError` (message-only, exit 1). `--modlist` is repack-only and is rejected on every non-repack
surface instead of being silently ignored.

### `--merge-uassets` (0.1.106)

Repack/merge only. A later mod's differing cooked `.uasset`/`.uexp` pair no longer aborts the pack
when its delta is disjoint from the earlier asset's: the copy pass keeps the pair out of the build
tree (the earlier asset stays as the stack base) and queues a merge request keyed by the `.uasset`
path; the CrystalFerrai actor pass then applies it in mod order. Policy lives in
[merge rules](imc-merge-rules.md#f7-in-detail); the diff is the
[convert asset](imc-convert-assets.md) differ, cached under
`<app_temp_dir>\cf_uasset_merge_cache`.

- `--merge-uassets` + a same-property/component conflict ⇒ refusal + exit 3 after reporting.
- `--force-uassets` alongside it ⇒ the historical later-binary-wins fallback (warn + continue).
- No flag ⇒ the unchanged F7 abort; the conflict hint names `--merge-uassets` first.
- `.umap`/`.upk`/`.ubulk` are not merge inputs (still `--force-uassets` class).

## Naming (revised 2026-11-19)

| case | result |
| --- | --- |
| single mod | build folder `repack_build/<mod>`, pak `<mod>_P.pak` |
| merged (2+ mods) | base `IMC_Merged_Mod`: folder, `IMC_Merged_Mod_P.pak`, in-pak `IMC_Merged_Mod.EXMOD`, alongside `IMC_Merged_Mod.md` |
| `--out <file>.pak` (merged) | `.pak` and trailing `_P` stripped to derive the base; all artifacts reflect it (re-pack overwrites = update semantics) |
| `--out <dir>` (merged) | default base; pak written directly into the directory |
| single mod + `--out` | `<mod>_P.pak` in the target directory |
| extract targets | bare mod name via `extractDirNameFromArchive()` |

The legacy concatenated name for merged packs is retired — the 14-mod list was 300 chars, exceeding
the NTFS 255-char limit.

## `--out` and `--unpacker`

- `--out`/`-o <dir>` — no positionals, no legacy `--outdir` alias. Output target for pack (a directory
  or a `.pak` FILE used verbatim), unpack (directory only), `mods download` (download ROOT) and
  `mods extract` (extract ROOT override, keeping the per-mod subfolder). `mods update <name>` rejects
  it; several surfaces silently ignore it.
  **Caveat**: files in a custom download dir are NOT auto-discovered by name — reference them by
  archive path.
- `--unpacker repak|unrealpak` — forces the pak backend for `.pak` files in `imc unpack` and
  `imc mods extract` only. Parse-validated strictly; forced means ALONE (a missing backend is a hard
  error naming `run setup <name>`). Success prints `Forced unpacker used: <tool>`; auto-pick stays
  silent. `verifyArchiveFile` stays shared, so forcing can never be blocked by the other backend's
  rejection.

## Modbundles and embedded archives (v0.1.64)

A `.EXMODZ`/`.zip` may contain `.pak` and/or nested `.EXMODZ` entries. Those are MOD archives, not
payload. This is an **extraction-time** contract, so both `mods extract` and the pack flow's
autoExtract get it.

- **Detection**: only `.pak`/`.exmodz` extensions count (a loose `.zip` inside a mod is payload, by
  convention).
- **1 entry = double unpack**: unpack into a staging dir, `mergeTreeOverwrite` into the mod folder,
  delete the archive. A byte-different collision prints
  `Embedded pak content overwrites loose file: <rel>` and the pak wins.
- **2+ entries = MODBUNDLE**: each archive unpacks into a child folder named from its basename. A
  `.modbundle.json` marker (`{schemaVersion:1, archive, mods:[{folder, entry}]}`) is written atomically
  and its `mods[].folder` is the **single source of truth** for expansion order and the
  "do not pack into root" exclusion.
- **Pack expansion**: a root-level `*.EXMOD` or laanp script means the root is ALSO a mod — prepended
  as rank 1, then the marker's children in order. The root source carries `excludeDirs` (the child
  folder names only, never all subdirectories) and `rootOnly: true`, so spec/script discovery cannot
  wander into a child.
- **No archive may be packed**: extraction removes the original entries; `copyModPayload` skips
  `*.pak` and `.modbundle.json`; a final build-tree sweep deletes stray `.pak` files before packing.
- **Failure is fatal**: a corrupt embedded archive fails `extractModArchive`; it is never silently
  skipped as payload.
- **UE4SS components (0.2.206; canonical `ue4ss/Mods/<Name>` 0.2.233)**: every extraction path
  detects components before flattening and normalizes them to `ue4ss/Mods/<Name>/` at the extracted
  root (`ue4ss/` is reserved and never flattened/collapsed; old `ue4ss/<Name>/` and `UE4SS Mods/`
  buckets are accepted on read, bundle child `NN_` prefixes are stripped while `.modbundle.json`
  keeps the real folder; `_ue4ss_install` is skipped); buckets left empty are removed; identical
  folders dedupe, differing ones warn first-wins and are listed in `.imc-import.json`. Extraction
  is idempotent. Details: [UE4SS assets](imc-ue4ss-assets.md#extraction).

## Archive extraction backends (v1.0.0.44 — NO PowerShell)

`app/zip_tools.ts` owns the native ZIP/7z extraction ladder; `extractZip()` in
`app/platform/archives.ts` is the config-aware wrapper: since 0.2.233 it tries native 7-Zip first
for 7z-shaped archives (embedded 7z wasm fallback) or `Bun.Archive` first for ZIP-shaped archives
when `config.archive_backend="wasm"` and falls back to the ladder on failure/unsupported-codec
errors; terminal password/CRC/corrupt errors are returned as-is
([archive backend](imc-archive-backend.md)).

**Root cause (w258_B)**: when the CLI ran under pwsh 7, spawned Windows PowerShell 5.1 inherited
`PSModulePath` and resolved `Expand-Archive` to PS 7's module, whose overload does not exist on .NET
Framework. PS emitted one non-terminating error per entry and **still exited 0** — the old code
trusted the exit code, so extraction was "successful" with 0 files on disk. PS 5.1's module also
rejects `.EXMODZ` by extension, so that rung could never handle the format that triggered the bug.

- **Ladder**: `win32` = `tar` (bsdtar) → `7z`; everything else = `unzip` → `bsdtar` → `7z`. Bare `tar`
  is never a rung off Windows (GNU tar cannot read zip). An empty chain is a hard error naming
  `imc setup 7zip`.
- **Success contract (the actual fix)**: a backend counts only when its exit code is `<= 1` **AND**
  the destination file count GREW. An "exit 0, nothing extracted" run falls through to the next rung.
  Every attempt is kept in `ZipExtractReport.attempts` and included in the failure message.
- **Spawn uses arg arrays only**, never shell strings — now true for every child process in the CLI
  (`spawnTool()`, the `reg query` Steam-library probe).
- **Extraction never installs**: installs happen only in `imc setup 7zip` / `setup all`.
- **`setup 7zip`** resolves a usable binary, else downloads the pinned release (**26.06**) into
  `sevenzip_dir`, unpacks it, verifies with `7z i` and records it. Windows unpack route: native `tar`
  lacks the LZMA codec (measured), so the standalone `7zr.exe` asset is the reliable route. Both the
  archive and `7zr.exe` downloads show the shared live `Downloading 7-Zip <ver>` /
  `Downloading 7-Zip 7zr.exe` TTY stderr progress block (also used by `setup repak`,
  `setup unrealpak`, `setup opencode now`, `setup rclone now` (`Downloading rclone v1.76.1`) and
  `setup ue4ss` (0.2.233; no `now` there) as
  `Downloading UE4SS <ver>`; bar/bytes/speed/elapsed, erased before real output).
  `find7zBinaryIn` prefers `x64/7za.exe`, excludes `7zr.exe` (cannot read zip), breaks ties by
  wanted-name order.

## Automation surface

- **Exit code is the result**: `0` = pak written (and deployed when `--deploy`), `3` = pack/merge
  failure (never deployed), `1` = unresolved input, `2` = unused by this flow. See
  [testing](imc-testing.md#exit-codes).
- **The output path is deterministic**: `<pak_output_dir>\<buildName>_P.pak`, or the explicit
  `--out` path; a merged pack also writes `<base>.md` alongside.
- **`--json` emits ONE streamed document**: `mods` rows (input mod name strings in final merge
  order) inside `{"mods": [`, closing `ok`/`error` and a nested `summary`
  `{pak, deployed, week, engine, modpack?, warnings}`. `deployed` is the copied game path or
  `null` without `--deploy`; `warnings` carries stderr diagnostics; `modpack` is present for a
  merge (`{mode, constituents[], patches?[], degraded[], unrecoverable[]}`). A failure closes the
  open stream with `ok:false`, `error:["abort","PACK_FAILED","<msg>"]` and summary `{pak:null,
  deployed:null, week, engine:null, modpack:null, warnings}`, exit `3`, so a script reads the
  document instead of inferring paths. Human progress and tool output go to stderr under `--json`.
- `--deploy` target = `icarus_content_mod_path` (relative to `icarus_content_path`), plus
  `w<week>` for a bare or numbered `--week`.

## `--edit` pause

The pause is its own reusable module, `app\app\edit_session.ts`, shared by the pack flow and
`imc convert` (since 0.1.104) so the semantics cannot drift. **Timing differs per caller**: pack
pauses before its merge, while convert pauses **after** the output and `convert-report.md` are
written (post-output review; the prompt carries the output folder, report path and target table).
It writes `edits/prompt.<id>`, waits for
`edits/continue.<id>` or `edits/cancel.<id>` (plus a keypress in TTY mode). A sibling machine-readable
`edits/prompt_data.json.<id>` carries `editId`, `editIdEnforced`, `createdAt`, `week`, `weekBare`,
`promptFile`, `gameDataPath`, `exmodSpecsDoc`, `build`, `mods[]` and `controlFiles`. Like the prompt it
is a RECORD: not deleted on cancel, not consumed on continue.

- **Prompt templates live in `app\app\prompts.json`** (packaged, so a compiled binary carries them)
  under `pack.*` / `convert.*`, with `{{key}}` placeholders rendered by `renderTemplate()`. A user
  `prompts.json` in any [Config-Location](imc-terminology.md#config-locations) (next to where
  `config.json` may live) is deep-merged over the packaged copy, later files winning — different
  commands can therefore use different prompts without code changes.
- **Both prompts render the shared `depot.block`** (top-level in `prompts.json`) through
  `{{depotBlock}}`: the exact `steamcmd +download_depot <app> <depot> <manifest>` command, the
  landing path, `--depot`/`--manifest` usage, when `--week` is better, `imc data` /
  `imc week`, and the base-provenance/`--diff` rule. `depotPromptBlock()` fills the app/depot ids from the
  code constants (`STEAMCMD_APPID`, `CONVERT_DEPOT_ID`), so the text cannot drift from the
  commands the tool actually runs.
- **`--editid <setid>`** enforces the session id (12 hex, strictly) for external watcher tools.
  Companion-only: without `--edit`, or for two different ids, the run errors.
- Stale `continue.<id>`/`cancel.<id>` are NOT cleared — the caller owns them.
- The prompt is hidden by `show_edit_prompt: false`, but a DEBUG run overrules the hide; pressing `s`
  re-prints the styled block.
- **The prompt states the COMPUTED content update weeks** (live week is release-aware): the
  prepared-for week IS the value for a freshly fixed mod's `*.EXMOD` `"week"`. A caller-provided
  `--week <n>` is additional pack-level info only, never a replacement.
- **Bare `--week`** (no number) resolves to the computed live content week; `prompt_data.weekBare` is
  then `true`. A provided value must match `^\d+$`.
- Re-derive EXMOD path/payload root/spec from disk at pack time — during the pause any file can move.
  Missing EXMOD ⇒ payload-only pack.

### `--edit` → `e` AI launch

The harness list is config-driven (`config.harnesses`, entries `{name?, detect?, cmd}`). The seeded
defaults ARE the bundled `package.json` `config.harnesses` (copied at startup into
`HARNESS_DEFAULTS`, so there is no second hand-kept list); the runtime reads the config list only
and falls back to the single built-in `OpenCode` entry (`<fix:opencode> --prompt {prompt}`) when the
list is absent/unusable. `IMC_HARNESS_CMD` (one valid JSON object of the same entry shape) prepends
a harness for that run; invalid JSON or a non-object warns and is ignored. `cmd` is a command TEMPLATE
tokenized outside quotes (a multi-line prompt is ONE argv element, no shell); placeholders `{prompt}`
and `{prompt_file}` substitute per token; a template with no placeholder appends the prompt last.
Malformed entries warn once and drop; list order = launch priority. Each spawned command receives
`tokens[1..]` only - `tokens[0]` IS the resolved target and must never repeat as the child's first
argument (the PowerShell fallback branches on the first segment). `{prompt}` stays one argv element
in every segment.

**`detect` decides whether an agent counts as installed** (`findInstalledHarnessTools`, used by the
no-AI help flow and `setup opencode`): `true` = always passes (no check), `false` = ignored/never
detected, a command template string = run through the shell (exit `0` = installed), absent/`null` =
default `<first cmd token> -v`. Detect strings are tokenized like `cmd` and formatted into a shell
line (`formatAgentShellCommand`/`quoteAgentShellToken`: bare when shell-safe, else double-quoted
with `\"` and trailing-backslash doubling) so cmd/PowerShell/bash all run the same command; empty or
invalid `detect` warns and returns to the default. A token equal to `<fix:opencode>`
(case-insensitive) in `cmd` or `detect` makes the entry an OpenCode one: `applyOpencodeCli()`
replaces it with the resolved CLI path and forces `detect: true`, or with no resolved CLI forces
`detect: false`. Resolution lives in `app/core/opencode_cli.ts`: ⓪ internal instance from
`setup opencode now` in `config.opencode_dir` (`opencode.exe` on Windows, `opencode` elsewhere;
existence only, `source:'internal'`) ① Windows desktop bundle
`%LOCALAPPDATA%\Programs\ai.opencode.desktop\resources\opencode-cli.exe` (existence only, never
spawned) ② `opencode-cli` on PATH ③ desktop app folder present but CLI missing -> warn once,
unresolved (never probe the GUI `opencode` shim) ④ legacy `opencode` on PATH, then
`~/.bun/bin/opencode(.exe)`, verified by running `<path> -v` through the shell (exit `0` + semver).
Non-Windows platforms use the internal instance and the PATH candidates. Launching the internal
binary forces `--standalone` (unless the template already has `--standalone` or `--server`) and
injects `OPENCODE_CONFIG_DIR=<opencode_dir>/config` (the direct spawn and PowerShell fallback both),
so its preconfigured DeepSeek model and permission denials apply to a private server instead of
OpenCode's shared background service; a global OpenCode config is never required or modified
(OpenCode honors `OPENCODE_CONFIG_DIR` only for a standalone/private server).

**A `cmd` array is a LIST OF COMMAND TEMPLATES run in order with `&&` semantics**, not verbatim
tokens: each element is tokenized like the string form, the segments flatten into one token list
joined by a standalone `&&` token (`AGENT_CHAIN_SEP`), and the launch spawns the segments in order in
the same console, stopping at the first non-zero exit (spawn failure/signalled exit = non-zero). A
standalone `&&` inside a string template chains identically. The interactive rule still holds — that
is how a form that only exposes a headless prompt gets an interactive session: kimi is
`["kimi -p {prompt}", "kimi --continue"]` (headless seed, then the TUI attaches to that session).
⚠️ Breaking for old verbatim-token arrays: a token that must keep a space is quoted inside its
template (`["\"C:\\Tools\\my agent.exe\" -p {prompt}"]`), never one array element per token. A
template with no placeholder appends `{prompt}` to the **last** command only, and the installed-tool
probe uses only the **first** command's exe (`exeToken`, also the default `name`). The PowerShell
fallback runs per-segment (`& exe args` lines with an `$LASTEXITCODE` guard between them, same
stop-on-failure rule; an exact `{prompt}` token becomes a here-string at its position). Tokenizer,
substitution, chain split and normalization live in `app/core/harness_cmd.ts` (leaf, no imports).

Seeded harness names (bundled `package.json`, launch priority): `OpenCode` and `OpenCode mini`
(`<fix:opencode>` placeholders; `detect: false` until a CLI resolves), `Baio`, `Claude`, `Codex`,
`Agy`, `Aider` (`--message {prompt}`), `Goose` (`session --prompt {prompt}`), `Pi` (`-p {prompt}`),
`Freehand` (`{prompt}`, POSIX/WSL only upstream), `Gemini` (`-i {prompt}`), `Hermes`
(`chat -q {prompt}`), `OpenClaw` (`tui --message {prompt}`), `Mini SWE Agent` (`mini -y -t {prompt}`,
`detect: "mini --help"`), `Kimi` (2-command chain above). deepseek-harness is deliberately absent (no
TUI; `dsh --profile web` is a browser UI).

### AI help session (`imc help` / `imc ai`, 0.1.112)

The same pause engine drives the AI help session, but the prompt is about the tool itself rather
than one mod. Contract (flags, session files, docs resolution, no-AI flow), prompt data and the
engineering record live on [help session](imc-help-session.md) / [internals](imc-help-session-internals.md).

## Source

app-agents-md-2026-12-02 — sections `## Layout & main flows`,
`## Embedded mod archives`, `## Archive extraction backends`, `## Terminology`.
