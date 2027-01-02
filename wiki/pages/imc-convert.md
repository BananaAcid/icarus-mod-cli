---
type: entity
area: convert
updated: 2026-12-15
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-10-todo-convert-hardening]
as-of: 0.2.189
---

# `imc convert` — derive `.patch` / `.EXMOD` from a whole-file mod

`imc convert <mod>` writes the smallest faithful mod for the [CrystalFerrai `.patch`
channel](imc-scripts-and-cf.md#crystalferrai-patch-channel-cfp) or for EXMOD: it reads a mod that
ships **whole table dumps** and derives the delta against a game-data base.

Slices: **1 (v0.1.102)** converts table dumps to `DataTable` patches / EXMOD rows — see
[table targets](imc-convert-tables.md). **2 (v0.1.103)**
adds cooked assets: a `.uasset` pair becomes an `Actor` patch (CDO scalar edits + SCS component
injection) when a faithful delta is provable, otherwise it is carried verbatim as payload — see
[asset targets](imc-convert-assets.md).
**3 (v0.1.104)** adds the second-use modes: `--verify <dir>` re-checks an existing output folder
without writing, and `--edit` pauses using the [shared edit
session](imc-pack-flow.md#--edit-pause) - since the post-output move (unreleased) **after** the
converted files and `convert-report.md` exist, so the pause reviews the real output. **4 (v0.1.105)** moves the command's
help block below `imc unpack` and adds Steam-depot guidance to both `--edit` prompts (see below);
runnable end-to-end examples live in `app/EXAMPLES.README.md`. **Hardening (0.2.161)** makes the
installed build the default base, removes `--base`, turns `--depot` into a `num|dir` selector over a
persistent depot store, and makes every resolved base trusted (no `incomplete`). **0.2.162** makes
`mod.info` automatic: a CF folder (`patch`, and the `auto` fallback since 0.2.165) always carries
one, while `exmod`/a pure `auto` never does.
**0.2.163** completes the D8 flat folder: `patch` also writes an info-only `<mod>.EXMOD` (header +
`EndOfMod`, no rows), patch file names drop the table `.json` (`AI__D_AIGrowth.patch`), and a
shipped EXMOD that disagrees with the table diff produces a warning (never a refusal).
**0.2.164** adds `--diff auto|forward|2way`: converting an old whole-table dump against a newer
game week is now author intent (`forward`) unless the base is proven to be the mod's build — see
[base trust and the diff policy](#base-trust-and-the-diff-policy---diff). **0.2.165** makes
`--format auto` the default and makes its **table half all-or-nothing**: a mod whose tables are all
EXMOD-expressible becomes a real EXMOD mod (no `.patch`, no `mod.info`); one table that needs a
patch switches the table half to the CrystalFerrai folder — see
[the format decision](#the-format-decision---format). **0.2.166** makes the output a complete mod:
every source file the delta does not replace (`UI/`, cooked assets, config JSON, readmes, …) is
carried verbatim as payload in BOTH channels; assets never force the patch channel and an asset
without a faithful `Actor` delta is carried instead of refused. The source identity (`.EXMOD`
spec → `mod.info` with its `id` → `.modinfo.json` sidecar → name) is carried into the spec header
and synthesized `mod.info`. Since 0.2.170 the carried id is **owner-qualified** (`<owner>/<name>`)
and `--id` overrides it; convert never writes the spec `type` field. Since 0.2.172 a source that
produced a `converted` target also gets its spec `version` `+<n>` build counter bumped and a
version-keyed `changed` entry (payload-only/`unchanged` sources keep the author's version). See
[generated mod identity](imc-mod-identity.md#version-build-counter-and-changed-02172).

## Command shape

```text
imc convert <mod> [--format patch|exmod|auto] [--diff auto|forward|2way]
                  [--week <n> | --depot <num|dir>]
                  [--manifest <id> [--steam-user <name>]] [--out <dir>] [--id <id>]
                  [--verify <dir>] [--edit [<id>] [--editid <setid>]]
                  [--fresh] [--force] [--json]
```

| flag | meaning |
| --- | --- |
| `<mod>` | resolved exactly like the pack flow (path, extracted dir, downloaded archive); a **modbundle expands to its children**, each scanned and converted separately |
| `--format auto` | **default.** All-or-nothing for the **table half**: when every table is EXMOD-expressible, writes one `<mod>.EXMOD` per source and **no** `.patch`/`mod.info`; otherwise the table half is the `patch` folder below. Never a per-table mix. Assets and other files are payload in either case |
| `--format patch` | One CrystalFerrai `.patch` per table and, when faithful, per asset target (`Actor`); always writes `mod.info` and an info-only `<mod>.EXMOD`; an asset it cannot diff is carried verbatim as payload |
| `--format exmod` | One `<mod>.EXMOD` (`Rows` + `File_Items`, tables only) per source, plus all assets/other files as payload; never a `mod.info`; only an inexpressible table is refused |
| `--diff auto` | **default.** `2way` only for a **proven** base (explicit `--depot`/`--manifest`, or a base week matching the mod's declared week); `forward` for everything else |
| `--diff forward` | Author intent: base-only rows/fields kept and named, nested leaf ops, a shipped EXMOD filters the delta to the rows it names |
| `--diff 2way` | The historical diff: whole-field ops, row removals, field-removal refusals |
| `--week <n>` | Cached week `n`: a `depot_w<n>[-k]` table cache first (highest suffix wins, every match is listed), then a `<buildid>` cache whose build maps to that week. A miss warns loudly and falls back to the installed build. Mutually exclusive with `--depot` |
| `--depot <num\|dir>` | A **1-based number** from the printed depot listing, or a folder (`data.pak`, a depot root, a game install, a `dedicated_server/` folder, a table tree, or a folder containing `data\`). Wins over every cache; never downloaded; used as given |
| `--manifest <id>` | The ONE sanctioned download (`steamcmd +download_depot … +quit`), needs a TTY; the result is moved into `depots_dir` and **kept**, and the run prints the OS-specific delete command + the SteamDB manifest hint |
| `--out <dir>` | Output root; default `<converted_dir>\<modname>\` (`converted_dir` = config key, default `<app_temp_dir>\converted`); refused inside the source mod |
| `--id <id>` | Owner-qualified `<owner>/<name>` id for the spec header and `mod.info` (`owner/name`, `owner/`, bare `name`); owner ladder `--id` > `IMC_MOD_ID_OWNER` > `mod_id_owner` > OS user. Convert never writes `type` |
| `--verify <dir>` | Re-run the write-time self-check on an existing `patch`, `exmod` or `auto` folder; **writes nothing** (below) |
| `--edit [<id>]` | Pause **after** the output + `convert-report.md` are written (review the result); the prompt carries the output folder, report path and target table. `--editid <setid>` enforces a 12-hex session id for external watchers |
| `--fresh` | Run the installed-cache preparation first (direct mode: marker + on-demand tables, not a full dump; an explicit `imc setup data` is what dumps); a current cache is reused (never a force re-extract); ignored when `--depot` supplies the base |
| `--force` | Continue, never guess: a clashing/inexpressible target is `skipped` with a warning; it never selects a base and never marks anything `incomplete` |
| `--json` | Machine-readable report; stdout carries no human lines (`--verify --json` emits `{mod, base, outDir, verified, failed, targets}`) |

`--verify` refuses the flags that contradict "re-check only": `--out` and `--edit`;
`--format` is accepted and selects the replay channel.

`imc --config <file> convert` is a documented limitation: `parseArgs` only recognizes `convert`
as `argv[2]`.

## The format decision (`--format`)

`auto` (the default) classifies the whole mod's **tables** before writing anything:

1. Every table's EXMOD conversion is `converted` or `unchanged` (not `skipped`/`refused`/`incomplete`).

Assets are not part of the decision: an EXMOD mod is still a folder, so cooked assets and every
other non-table file ride along as payload.

If the table test holds, the run takes the pure EXMOD path (`channel: exmod`): one `<mod>.EXMOD`
per expanded source, no `.patch`, no `mod.info`; an all-unchanged or payload-only mod still gets a
valid EXMOD identity stub so the folder is loadable. If it fails, the run takes the CrystalFerrai
fallback (`channel: patch`): every table becomes a `*.patch` plus the info-only `<mod>.EXMOD` and
`mod.info`. The delta decision is all-or-nothing so one folder never mixes `*.patch` rows with EXMOD
delta rows; the classification result is cached and reused by the write pass, so a table is never
converted twice.

`--format exmod` skips the decision and keeps its per-table refusal semantics (an inexpressible
table is refused, or skipped with `--force`); assets are always payload. `--format patch` always
writes the CF folder and carries an asset whose `Actor` delta cannot be proven. `--verify` defaults
to the same `auto` replay and honors an explicit `--format`.

## Base ladder

Highest priority first; `--fresh` runs the installed-cache preparation before the ladder.

1. `--depot <num|dir>` — trusted as given, wins over every cache (`--week` and `--depot` are
   mutually exclusive).
2. `--week <n>` — the cached week: `depot_w<n>[-k]` table cache, then a `<buildid>` cache of that
   week. A miss prints a loud warning and falls through to the installed build (it does not refuse).
3. The mod's own declared week (`.EXMOD` `week` field or a laanp `_w<n>` header — a readme or
   file name is NOT evidence) when cached. `week: ""` / `"all"` is not a week: warn, then treat the
   mod week as unknown.
4. `--manifest <id>` — the sanctioned steamcmd download, stored in `depots_dir` and then handled
   exactly like rung 1. A manifest id is NEVER converted into "take the newest cache".
5. **The installed build** (no flag at all, or after a declared/`--week` miss): auto-prepared with the
   direct-mode preparation and trusted. There is no `--force` rung and no "newest cache" guessing.

Base identity is printed once, on stderr; for an asset run the same line names both halves:

```text
[Convert] [ERROR] base: <dir> (buildid <n>, <week label>) [matched to mod week <w> | MOD WEEK UNKNOWN | MISMATCH: mod w<w>, base w<b>] + assets from <source>
```

Human mode marks the stderr note as `[Convert] [ERROR] base: ...` (or `[Convert] [Verify] [ERROR]
base: ...` with `--verify`); `--json` stderr keeps the raw `convert base: ...` prefix.

## Base preparation, depot store and `setup data`

- `--fresh` runs the installed-cache preparation before the ladder; it is ignored (with a note) when
  `--depot` supplies the base. In [direct mode](imc-data-cache.md) it writes/refreshes the versioned
  `.cache.json` marker and the referenced tables are extracted from `data.pak` on demand; full mode
  unpacks the whole dump. A failed preparation is a warning, never an abort — the cache is used as is.
- **Depot store**: `depots_dir` (config, default `.\depots` under `app_temp_dir`) holds raw depot
  downloads as `depot_w<week>[-k]` plus `.depotinfo.json`. steamcmd runs in
  `<depots_dir>\steamcmd_temp`, so the move into the store is a rename on one volume; the info file is
  written **last**, so a folder without it is a half-move. `uploadedAt` stays null (that date exists
  on SteamDB only).
- `--depot` never downloads and never becomes an `imc data` build row. A depot with `data.pak` has
  only the requested tables extracted (repak, cached under the run's temp folder); an unpacked table
  tree is used as is.
- `imc setup data --week <n>` / `--depot <num|dir>` caches a stored depot's **tables only** into
  `<game_data_dir>/depot_w<n>[-k]` (full `data.pak` unpack, `.cache.json` with `source:"depot"` and
  the manifest id; the raw depot is not copied). An existing same-week cache is reused unless
  `--force` replaces it. `imc data` lists those caches in its `Depots` section; they never enter the
  steamcmd update comparison. Assets from a depot need `convert --depot <dir>` (the table cache is
  tables only).

## Base trust and the diff policy (`--diff`)

Diffing against the wrong base invents deltas (every game row added since the mod's week becomes an
`add`; every field change is "reverted" by an `alter` carrying the mod's old value). The tool makes
the base **explicit and visible**, and separates two questions:

- **Is the base proven?** Only an explicit `--depot`/`--manifest`, or a base whose week equals the
  mod's declared week, proves the base is the build the mod was made against. Everything else - the
  installed build, an unmatched `--week`, a declared-but-uncached week, an unknown mod week - is
  unproven.
- **What is a delta?** `forward` treats the mod dump as the author's values and keeps the rest of the
  base; `2way` treats every difference as an edit, including removals.

`--diff auto` (**default**) picks `2way` for a proven base and `forward` otherwise. `--diff forward`
and `--diff 2way` force the policy regardless of the base. The resolved policy is printed once on
stderr and recorded as `diff: forward` / `diff: 2way` in `convert-report.md` and `--json`; `--verify`
recomputes the same expected table.

`forward` (author intent):

- A **base-only row** is KEPT and named (`row-removal '<row>'` in the report) - the old dump simply
  predates it, so it is not a removal.
- A **base-only field or nested key** is KEPT recursively and named (`field-removal '<row>'.<path>`);
  no field-removal refusal exists in this mode.
- A **changed value** is emitted as nested leaf ops (e.g. `/Stats/0/Value`), not a whole-field
  assignment, so untouched siblings survive the merge.
- A shipped `<mod>.EXMOD` is **binding**: its `File_Items` row names are the declared delta. A
  differing row it does not name is dropped and kept at the base value (`stale-row '<row>'`); a row
  it names that needs no change is noted. A spec with no table entries stays quiet.
- Top-level `otherKeys` differences (which a `DataTable` patch cannot express) are ignored - kept at
  the base - rather than refused.
- `identical` therefore means "**no author delta to emit**", not byte equality: a table whose only
  difference is base-only rows/fields is `unchanged`, with the kept parts named in the report.

`2way` (historical):

- **Every difference is an edit**: a row present in the base but absent from the dump is a `remove`,
  a missing field is a field removal, and a changed field is one whole-field assignment.
- A field-level removal cannot be expressed in `DataTable` at all ⇒ refuse the table, naming the row
  + field (`--force` skips it).

Both policies: a week mismatch is one loud warning naming both weeks and nothing is ever
`incomplete`; `--week`/`--depot` is used as given, and a miss falls through to the installed build
with a warning that says how to cache that exact week. EXMOD has **no removal verb**: `--format
exmod` refuses any target a `2way` diff turns into a removal and names `--format patch` (`--force`
skips it and still writes the table half). A `forward` diff never produces one.

## Buckets and exit codes

Every target lands in exactly one bucket; silence is a bug:

| bucket | meaning |
| --- | --- |
| `converted` | a faithful patch was written |
| `unchanged` | no delta to emit (in `forward`: base-only rows/fields are kept, not a change); no file written |
| `incomplete` | **retired**: a patch written with suppressed removals. The field stays in the report enum/summary for older readers, but no code path produces it any more |
| `skipped` | `--force` only; nothing written for that target (reason named) |
| `refused` | nothing written for that target |

```text
[Convert] N target(s) - X converted, Y unchanged, Z incomplete (--force), W skipped (--force), R refused
[Convert] output: <out dir>
```

| code | meaning |
| --- | --- |
| 0 | every target converted or unchanged |
| 1 | usage / mod not resolvable / base not resolvable (nothing attempted) |
| 2 | partial — something was produced while at least one target was skipped or refused |
| 3 | nothing produced: every target skipped or refused (nothing written) |

`--force` never reclassifies: a forced run that skipped targets exits 2, not 0.

## Output layout

```text
<out>\
  convert-report.md            # always (targets, base, diff policy, ops, refusals, per-target channel)
  convert-report.json          # with --json (same data)
  Items__D_Items.patch         # patch/fallback only; `data/` and the .json ext dropped, '/' -> '__'
  <mod>.EXMOD                  # pure auto/exmod: the delta rows; patch/fallback: header + EndOfMod only
  mod.info                     # patch and the auto fallback only (never a pure EXMOD)
  UI/... Assets/... data/...   # every other source file, copied verbatim (payload)
```

- **Payload**: the converted folder is a working mod, not only a delta. Every scanned file that is
  not a table dump and not an asset pair an `Actor` patch replaces is copied verbatim at its
  content-relative path (`UI/`, cooked assets, config JSON, readmes, images, …). A table dump is
  never carried (its delta replaces it; a stale dump would apply twice), the source's identity
  files (`*.EXMOD`, `mod.info`, `*.modinfo.json`/`*.modbundle.json`/`*.modpack.json`) are
  re-emitted instead, and writer-owned names always win. Identical bytes from two sources are
  deduped; different bytes at the same payload path refuse the run (exit 1, nothing written).
  Carried targets are reported `unchanged` with `copied: true`.
- Patch names are cosmetic: CrystalFerrai scans `*.patch` recursively and the document's `target` is
  authoritative, so `AI__D_AIGrowth.patch` carries `"target": "AI/D_AIGrowth.json"`. Only the final
  `.json` is stripped; asset patches keep `.uasset.patch`.
- A `patch` folder is the full CrystalFerrai shape: `mod.info` + `*.patch` + an info-only
  `<mod>.EXMOD` (`Rows: [{"CurrentFile": "EndOfMod"}]`). The EXMOD is identity only - the patches
  carry the delta - so replaying the folder never applies a table twice. A source with no table
  (pure payload) gets no info-only EXMOD in this channel.
- `--format auto` (the default) decides the **table** channel once. When every table is
  EXMOD-expressible, it writes exactly the `exmod` document set - one `<mod>.EXMOD` per expanded
  source - plus the payload. One `2way` removal, one `Defaults` change or one unprovable table
  switches the table half to the `patch` folder; `*.patch` and delta EXMOD rows never mix in one
  folder. stderr tags each target line `[exmod]`/`[patch]` with the resolved decision and prints
  one summary line: `[Convert] auto: EXMOD-compatible - N table(s), no .patch and no mod.info` or
  `[Convert] auto: CrystalFerrai patch folder (<reason>) - .patch + info-only EXMOD + mod.info`,
  each with `+ N payload file(s)` when files were carried. The report/JSON keeps `format: "auto"`
  and carries the same resolution as `channel` on every table target.
- `mod.info` is written for `patch` (explicit or the `auto` fallback), never for `exmod` or a pure
  `auto` - a folder of `*.patch` files plus a `mod.info` is a CrystalFerrai mod, while an EXMOD is
  table rows only. It is built from the resolved identity (`schema_version: 1`, including `id`);
  an existing `mod.info` in a reused output folder is left byte-identical and noted on stderr.
  Bundle children get `<child>__<mod>.EXMOD` and a child-prefixed patch name so tables never
  collide.
- Reports are written atomically after the self-check; a refused run still writes the report and
  never creates the out dir before the containment check passes.
- **Notes go to stderr** (base identity, `--fresh` preparation, mismatch; `[Convert] [ERROR] ...`
  in human mode) while stdout carries only target lines + summary + `[Convert] output:`; `--json`
  makes stdout one document and keeps the raw stderr prefixes.

## Verify and modinfo (slice 3)

`imc convert <mod> --verify <dir>` resolves the base exactly like a normal run (including `--diff`,
which must name the policy the folder was produced with), replays the folder's chosen channel
(`--format patch|exmod|auto`): every `*.patch` and/or `<mod>.EXMOD`, and compares the result
semantically with the expected table the same policy produces - the same
`verifyTablePatch` / `integrateActorAsset` → `assetJson` → `verifyActorJson` path the write-time
self-check uses. It also rebuilds the payload plan from the source and requires every expected
payload file to be present and byte-identical (an asset pair whose `Actor` patch is in the output is
skipped). EXMOD rows are **partial**, so its applier is diff-aware (per-row `Object.assign`, new
rows appended); a hand-edit that changes a carried value is a mismatch. It **writes nothing**. A
`convert-report.json` in the folder still supplies any declared `row-removal '<row>'` suppressions,
so an older folder is compared exactly like the run that produced it. Exit codes: 0 all verified, 1
usage/base unresolved, 2 any mismatch (the first mismatch names table, row and field, or the payload
file), 3 nothing to verify (no `*.patch`/`*.EXMOD` and no expected payload).

`mod.info` synthesis (0.2.162, formerly `--modinfo`) writes
`{schema_version: 1, id, name, author, version, description}` from the resolved identity after the
patches are written, for `patch` and `auto` output only. Identity ladder, best tier first: the
source's own `.EXMOD` header → its CrystalFerrai `mod.info` (including `id`) → a `.modinfo.json`
sidecar → the resolved mod name. The `.EXMOD` header uses the same ladder and also carries `id`;
non-empty source `imageURL`/`readmeURL` strings are copied into the header right after `description`
(before `Level2`) and omitted when absent; its `fileName` (payload-root key) is an explicit source
`fileName` or the source's own name, never a spaced display name. When no tier supplies an author, `author` falls back to
`unknown (synthesized by imc convert)` - which is why a re-edited `mod.info` is the way to replace
the invented authorship. An existing `mod.info` is left byte-identical; the synthesis note goes to
stderr.

`--edit` pauses **after** the conversion: the output files and `convert-report.md`/`.json` already
exist, and the prompt carries the source folder, the output folder, the report path and the
per-target status table (`prompt_data` adds `output {dir, report, reportJson}`, `targets[]` and
`summary`). The source mod was never modified, so editing it during the pause does NOT re-convert;
fix the output and prove it with `--verify <outDir>`, or fix the source and run again. `continue`
prints the review summary; `cancel` keeps the output and exits with the conversion's own code (`0`
for a clean run). The pause protocol and prompt templates are shared with the pack flow (which still
pauses before its merge) — see [edit pause](imc-pack-flow.md#--edit-pause). Both prompts render the shared
`depot.block`: the exact `steamcmd +download_depot <app> <depot> <manifest>` command, where the
depot lands, how to pass it with `--depot <num|dir>`, when `--week <n>` is better, `imc data` /
`imc week`, and the base-provenance/`--diff` rule. The app/depot ids come from the code constants,
not the template.

## Safety rules (binding)

- **Complete-or-refuse.** The patch is built in memory, re-applied with the real pipeline
  (`cfp` tables / `integrateActorAsset` assets), and compared semantically with the expected table
  for the selected policy: the mod's own file in `2way`, the base plus only the mod's declared
  values in `forward`. A mismatch writes nothing for that target — `--force` never bypasses the
  self-check.
- **Never guess.** Base mismatches, inexpressible diffs and unresolved asset pairs end in a named
  refusal/skip, never in a lossy patch. `--force` means "finish and report", not "pretend".
- **A base is named, and its proof decides removals.** The identity line states the base's
  build/week and any mismatch; `auto` only emits removals against a proven base and otherwise runs
  author-intent `forward`. `incomplete` has no producer left.
- **No mutation.** The source mod is never written; no packing, no deploy. The command itself does
  not merge anything, but the pack flow's `--merge-uassets` calls the same asset differ
  ([convert assets](imc-convert-assets.md#second-caller---merge-uassets-01106)).

## Scope (slices 1–6)

Tables: whole `data/**.json` dumps become `DataTable` patches or EXMOD rows; the default `--diff
auto` emits removals only against a proven base and keeps base-only rows/fields otherwise, while
`--diff 2way` emits removals and refuses a field removal. Assets: `.uasset`/`.umap`/`.upk` pairs
become `Actor` patches (CDO scalars + SCS component injection) when a faithful delta can be proven;
otherwise the pair is carried verbatim as payload (never refused). `.uexp`/`.ubulk` ride with their
`.uasset`, and EXMOD carries every asset as payload because its documents describe tables only.
Bundles follow the pack flow's `.modbundle.json` rule (root excluded). Slice 3 adds `--verify` and
`--edit`; it also warns (stderr) when an injected `/Game/...` component class is not shipped by the
mod. Slice 4 adds the depot block to the `--edit` prompt and the examples file. Slice 5 makes the
asset differ a pack-time caller through `--merge-uassets` (see [merge
rules](imc-merge-rules.md#f7-in-detail)). The hardening slice adds the installed-build default, the
`num|dir` depot store, `setup data --week/--depot` table caches, the `imc data` depot section and
the base-provenance rule. `--format auto` is the default and resolves all-or-nothing for the table
half (pure EXMOD, else the whole CF folder; never a per-table mix), and the diff-aware `--verify`
replays all three formats plus the payload bytes; the output folder is the flat D8 CF layout (no
`data/` prefix in patch names). `--diff` adds the author-intent policy (`forward`), its resolved
`diff:` report field, nested leaf ops and the binding-EXMOD spec filter; `--verify` recomputes the
expected table for the selected policy. 0.2.166 adds the payload carry pass and the identity
ladder. Test inventory and counts: `app/tests/README.md` (`test_convert_core` 94,
`test_convert_asset_core` 42, `test_convert_depot_core` 36, `test_convert_mutation_oracle` 74,
`test_convert_cf_roundtrip` 37, `probe_convert_e2e` 215, `probe_convert_author_oracle` 34,
`probe_convert_depot_e2e` 35, `probe_asset_json` 18, `probe_convert_pak_exmod` 24,
`probe_merge_uassets` 34).

Two oracles pin the emitters against author-written output rather than against themselves. The
mutation oracle (`test_convert_mutation_oracle`, T19) freezes one base dump, mutates it six ways and
pins the exact patch ops / EXMOD rows per mutation, re-applying every plan with `verifyTablePatch`.
The author oracle (`probe_convert_author_oracle`, T21) converts four IMM-extracted mods that ship
**both** a whole-file dump and the author's own `.EXMOD`, and requires the shipped `.EXMOD` to be
reproduced per-`CurrentFile` row set. Its base is pinned to cache build **26134651** (w255): a sweep
of every cached build (`25956278 … 26861028`) showed only that build reproduces all four fixtures
(`26613838` matches TrueProgression only). It compares row sets, not byte order — the author's IMM
scan order is not a contract. `probe_convert_depot_e2e` (T22) drives the real CLI over a sandbox
config: the fabricated depot store cache, `imc data` depot rows, `--depot <num>` on-demand
extraction, `--week` table-cache reuse, the D6 warning, and the real `depot_w242/depot_1149461`
(tables + assets from one folder, skip-gated).

The former open test gaps are closed: the flat `patch` and `auto` fallback folders **and the default
pure-EXMOD folder** round-trip through `imc pack` (`probe_convert_e2e` S7-T14), `--verify` replays an
Actor folder (clean exit 0, a hand-added CDO property exits 2 and is named, nothing written; T20g-j),
and a bundle `--edit` prompt lists the written children while later source edits do not re-convert
(T23p-x). The post-output `--edit` move is pinned by T23a-x: the prompt appears only after the files
and report exist, carries the out dir/report/targets, continue exits 0, and cancel keeps the output
and exits 0.

## Non-goals

- No blueprint editing, graph editing, or material/texture/mesh/level patching.
- No `Json` (RFC 6902) output — deprecated upstream, and a whole-table op-list is what convert is
  meant to replace.
- No `AssetCopy` derivation: a copy is an authoring intent, not a property delta, and cannot be
  inferred from two cooked binaries.
- No engine-version conversion or re-cooking.
- No mutation of the source mod, no packing, no deployment.
- No implicit merge integration: the `.patch` output is a mod, consumed later by a normal pack.

## History

`imc reverse` (the earlier draft in `USER TODOS.md`) is **retired**: its table/EXMOD half became
`--format exmod`, its `--fresh` became the flag, and its week rules became the base ladder. There
is no `runReverse`, no `reverse` command and no alias; a future `reverse` spelling may only be a
deprecated alias that prints one line pointing at `convert --format exmod`.

## Source

Design history: the retired convert design notes (sections 1–15, folded into this page,
[table targets](imc-convert-tables.md) and [asset targets](imc-convert-assets.md)); the 0.2.161-0.2.163
hardening decisions, depot store and test IDs are in
[convert hardening](imc-convert-hardening.md). Runnable examples: `app/EXAMPLES.README.md`.
