---
type: entity
area: merge
updated: 2026-12-15
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.2.188
---

# Merge rules — safety rules and F1–F10

These govern **every** merge/repack decision, including future ones. F1–F10 are their concrete
consequences.

## The five safety rules (binding, 2026-11-25)

1. **A cross-mod overwrite of the same target aborts (exit 3)** — unless the writes are equivalent
   (rule 4) or `--force` / `--force-uassets` explicitly downgrades it. `--force` turns it into a
   stderr warning + "later mod wins"; `--force-uassets` is the scoped equivalent for cooked asset
   binaries. Since 0.1.106 a cooked-asset overlap can instead be *merged* under `--merge-uassets`
   (disjoint `Actor` deltas only; see F7). **The pack must never silently pick a winner.**
2. **Anything unknown/unsupported aborts.** If the merge cannot express a difference correctly, it
   stops. "Cannot merge" is a reportable outcome, never a reason to guess or fall back to last-wins.
3. **Nothing is silent.** Every skip, downgrade, dedupe, rebuild, stale base and soft failure prints
   a line (stdout informational, stderr conflict/degraded) plus a summary where counted.
   **Silence is a bug.**
4. **Deduplication is never a conflict.** When two mods produce the same result at a target —
   byte-identical payload files, the same value written to the same table field, equivalent
   templates — the merge keeps ONE copy and prints a note with a summary count. Anything resolvable
   without losing data is resolved, not aborted. Table field conflicts already skip identical values
   (`sameValue()`), so this matches existing behaviour.
5. **Exceptions exist but are decided per situation**, never by pattern-matching a nearby case.
   Current binding exceptions: script-owned table overlaps and payload tables the merge rebuilds
   from the game dump (rebuilt-table overlaps, 0.2.188); `--force-uassets` for cooked assets; CF
   per-file soft failures (counted, target-level); the CF actor pass's asset-version mismatch
   warning. A new exception needs an explicit recorded decision.

## F1–F10

| # | Rule |
| --- | --- |
| **F1** | **Deltas are authoritative — per file since v1.0.0.41; undeclared payload dumps are a merge source since 0.2.188.** A mod's payload `data/**.json` dumps are not copied for the tables its own EXMOD delta rows reference; those are rebuilt from the current game dump + all deltas in input order. A table the mod *declares* (delta row, laanp script section, CF patch target, CF payload override) stays that channel's business. Every other dump of a **2+ mod pack** is forward-diffed against the game dump and applied at its own rank like `Rows[]` — it inherits other mods' changes and later mods stack on top; a table the game has no base for chains onto the **first writer's** dump. A **single-mod** pack is untouched (the copy IS the mod). Deletions are not expressible through a bake (`imc convert`/`Rows[]` instead), and an undiffable dump keeps its byte copy + the file-level F7 verdict. Deep dive: `app/ref/MERGING_STRATEGY.md`. |
| **F2** | **Path strip**: strip a leading `Icarus/Content/` (case-insensitive, `/` or `\`) from payload entry paths (a doubled mount could otherwise be produced). |
| **F3** | **Extract strip**: same strip for `.pak` mod inputs, whose entries carry their own `Icarus/Content/` prefix. |
| **F4** | **UI always included**: `UI\*` payload files are never filtered (single or merged). IMM parity is deliberately dropped here; collided UI files are ordinary file conflicts under F7. |
| **F5** | **Compact JSON**: merged tables are written `JSON.stringify(data)` without indentation. Content equality is the contract; smaller paks. |
| **F6** | **Direct sequential patching**: each EXMOD applies in input order onto the running build tables (later mods base on earlier output; last input wins per field). A single-mod pack keeps its own `.EXMOD` at the pak root. A merged pack ships ONE merged `<base>.EXMOD` at the root (F10); per-mod rebuild inputs ride only under `_imc/` — `exmod` stages each shipped `*.EXMOD` as `_imc/<rank> <mod>/<mod>.EXMOD` (real rows only), `mixed` stages a full `_imc/<rank> <mod>/` folder (spec, `*_Script.txt` at its relative path, `patch/*.patch`, required payload). A `*.EXMOD` under `_imc/` with real rows is legal (0.1.159). Root-level payload files of a merged pack are grouped under the rank prefix (`1 Readme.txt`, `2 Readme.txt`, …), **mod 1 included**; nested paths stay unprefixed. |
| **F7** | **Conflict detection** — see below. |
| **F8** | **IMM scripts** are never translated into EXMOD Rows; their changes ride only via the merge-time in-memory patcher. See [scripts and CF](imc-scripts-and-cf.md). |
| **F9** | **Metadata EXMOD synthesis**: extraction always yields an `*.EXMOD`. A synthesized spec has `Rows: []` ALWAYS, `Level2: "True"`, and `author` taken ONLY from the mod's own `modinfo.json` sidecar (never synthesized, never stamped; no sidecar → `''`). |
| **F10** | **Merged build EXMOD**: packs of 2+ mods write `<base>.EXMOD` at the content root - author `icarus-mod-cli`, `version "1.0"`, `week ""`, `Level2: "True"`, `Mods` = `{ModName, Rank}` for all sources. `Rows: []` in `none`/`minimal`/`mixed` (the rebuilt tables are the output and the `.modpack.json` recipe is the rebuild source); `exmod` writes the merged deltas into the root spec. The root merged spec is never replayed during a repack (only the per-mod `_imc/` entries), so rows never double-apply. A stale merged spec staged by an input is superseded. |

## EXMOD dependency ordering (D1-D3, 0.1.111)

An EXMOD may list the mods it builds on with `dependencies` (any case; the typo `dependecies` is
tolerated; a single string works as well as an array). Each entry is a mod **ID** or **name** with
the same grammar as a `<mod>` positional (`owner/repo/Name`, `Name`, `Name.EXMODZ`; case, spaces,
`_`, `-` and archive suffixes are ignored).

| # | Rule |
| --- | --- |
| **D1** | Every dependency must be present in the input set. A missing dependency, or a dependency cycle (including self-dependency), aborts the pack with exit 3 and `Dependency error (need reorder)`. Reordering can never fix these; only `--force` builds anyway. |
| **D2** | A dependency must be merged BEFORE the mod that requires it (merge order = input order, F6). A dependency listed later aborts with exit 3 and the same `need reorder` error. |
| **D3** | `--force-reorder` (or config `auto_reorder_dependencies=true`) applies a stable topological reorder: dependencies first, otherwise the given order is kept. The check runs after the specs are read and before any payload copy, so the reorder updates every parallel array built up to that point: `sources`, `specs`, `cfMods` **and** `synthesizedSpecPaths` (the native/synthesized flag that decides `_imc/` staging and the recipe's `nativeSpec`/`payloadOnly`; synced in 0.2.186 - before that a flipped pair took the other mod's flag). `--force` keeps the given order and continues; it never reorders. |

## F7 in detail

All conflict output goes to **stderr**, keeping it separate from status output.

**Field level**: `Table conflict: data/<table> [Row].<field>: mod N (<value>) overridden by mod M
(<value>) - mod M wins` + `Table field conflicts: N (later mod wins per field)`; identical values
dedupe silently (rule 4). A field conflict never aborts - the later mod wins, exit 0. Every
cell-based channel is tracked (EXMOD `Rows[]`, payload dumps, CF `DataTable` ops), so a payload dump
and a CF patch on one table compare cell-to-cell. Structural precedence is order, not a conflict.

**File level (v1.0.57 payload overlap safety)**: a later mod overwriting an earlier mod's same-path
payload file with **different bytes** is a merge-order bug, not a log line. The copy pass records
`payloadOrigin` (lowercase content-relative path → 1-based rank, only for files actually copied, so
the F1 delta-skip can never fabricate a conflict); after the plan, overlaps are reported and the pack
**aborts with exit 3** (bounded diff: JSON tables count added/removed/changed `Rows[].Name` entries,
other files show `(size: <old> -> <new> bytes)` or `(same size, different bytes)`):

```
Payload conflict: mod 2 overwrites data file <path> already added by mod 1 (rows: +1 -1 ~1)
- put mod 2 before mod 1, or use --force
```

**Byte-identical overlaps are NOT conflicts** — the first copy stands and
`Payload duplicate (identical, no conflict)` goes to stdout. Without that exemption, two mods
shipping the same untouched asset would abort every merge.

**Override ladder**:

| flag | effect |
| --- | --- |
| `--merge-uassets` | merges a cooked `.uasset`/`.uexp` overlap as an `Actor` delta when the two mods touch disjoint properties/components; the same property/component still aborts (exit 3). Config `merge_uassets=true` makes this the default (`--merge-uassets` still forces it per run) |
| `--force` | downgrades ANY overlap to `Payload conflict (forced): ...` and continues |
| `--force-uassets` | downgrades ONLY cooked asset binaries (`.uasset/.uexp/.ubulk/.umap/.upk`); JSON table overlaps still abort; also the fallback when `--merge-uassets` refuses |
| *(none)* | abort with exit 3; a pending cooked overlap names `--merge-uassets` in the hint |

**Cooked-asset merging (`--merge-uassets`, 0.1.106)**: a later mod's differing `.uasset`/`.uexp`
pair is not copied over the earlier one. Instead the pair is diffed against the game base with the
`imc convert` differ (`diffAssetJson`) and reduced to a CDO/SCS `Actor` delta; the earlier asset in
the build tree is diffed the same way, and the deltas must be disjoint. The merge is
**complete-or-refuse per asset** (CDO scalars + SCS component injection only), `--force` never
bypasses the check, and the stacked result must verify
(`integrate(earlier, later) == integrate(game, earlier+later)`) before anything is written. Refusal
exits 3 with the property/component named; `--force-uassets` is the only fallback (later binary
wins, warned). Silent-free: the queue, the stack and the refusal all print.
The mod-vs-game delta is cached by content hash, so a repeat pack reuses it while the source is
unchanged. See [convert assets](imc-convert-assets.md) for the diff contract. The config key
`merge_uassets` (default `false`) makes the flag the default for every pack/merge; the abort summary
names `--merge-uassets` whenever a pending overlap is a cooked asset, so the escape hatch is visible
without reading the docs.

**Rebuilt-table exemption (script-owned since 1.0.57, payload-derived since 0.2.188)**: the verdict
runs AFTER the contributor plan and the payload diff exist. Two cases are not file-level conflicts,
because neither baked copy is the final table:

- **script-owned**: BOTH the earlier and later writer are script mods whose script covers that table
  — the patcher rebuilds it from the current game dump. Requiring BOTH sides is deliberate: a
  payload mod's baked table at the same path would be DESTROYED by that rebuild.
- **derived**: the later mod's dump was turned into a merge contributor (its own rank, ops onto the
  game dump / first writer's dump), so the contributor write supersedes both copies.

Both are summarized as `Payload overlaps on rebuilt tables: N file(s) - the merge derives the final
table (script section or payload dump), so no copy conflict`. `--auto-arrange` is deliberately NOT
implemented — the report tells the user which mod to move.

**Tier 2 accounting (v1.0.0.41)**: the previously uncounted silent-skip class joins the
counted-continue tier — per-occurrence stderr lines stay, each increments a counter, and two
end-of-merge summaries print next to the F7 ones; the build continues, exit code unchanged:
`Missing table bases: N ...` and `Game dump fallbacks: N ...`.

## IMM parity findings

Verified by comparing `IMM_Merged_Mod_P.pak` against a CLI merged pack:

- **Merge order = CLI input order**; IMM writes `IMM_Merged_Mod.txt` alongside (first = applied
  first) and packs the same list as `readme.txt` (BOM prefix) inside the pak. We write both forms.
- **101/119 shared cooked assets were byte-identical.** Every differing file was a JSON table caused
  by **stale full-table payload dumps being used as merge base** — exactly the class F1 fixes.
- IMM's merged pak carries **no** `UI\*` overlays and **no** per-mod EXMODs; it writes its own merged
  EXMOD + readme. Our pack intentionally keeps per-mod EXMODs and UI files (F4/F6).
- IMM table JSON is 4-space CRLF; the CLI writes compact (F5). Content-equal is the contract.

## Source

app-agents-md-2026-12-02 — sections
`## Agreed merge rules (F1–F10)` and `## IMM parity findings`.
