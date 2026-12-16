---
type: entity
area: convert
updated: 2026-12-11
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.2.166
---

# `imc convert` — table targets (`DataTable` patches)

Slice 1 of [`imc convert`](imc-convert.md) turns a mod's whole `data/**.json` dumps into
CrystalFerrai `DataTable` patches (or EXMOD `Rows`). The diff is against the resolved game-data
base from the [base ladder](imc-convert.md#base-ladder), and the write-time self-check makes the
result complete-or-refuse. Asset targets have their own page: [convert assets](imc-convert-assets.md).

## Units and identity

| thing | identity |
| --- | --- |
| table | content-relative path `data/<rel>.json` (lowercased key, like the merge) |
| row | `Rows[].Name` (string) |
| field | the row object's keys, `Name` excluded |

Comparison is structural JSON equality: numbers compare by value and key order is irrelevant, so
formatting/whitespace differences are never deltas.

## Expressible table deltas

- **Row added** (in the mod, absent in the base) ⇒ `{op: "add", row: <Name>, value: <row without Name>}`.
- **Changed value** in a row present in both: `--diff 2way` emits one `alter` carrying the mod's whole
  row object (upstream `DataTable` semantics: an `alter` replaces/merges the mapped row); `--diff
  forward` emits nested leaf ops (`/Stats/0/Value`, `/Base/(Value="...")`) so untouched siblings are
  not overwritten.
- **Row identical** ⇒ nothing emitted; counted as *no semantic change*, not silence.
- **Whole table with no delta** ⇒ no `.patch` for that target plus one stdout note. In `2way` that is
  `no semantic difference (mod copy is byte-different: <reason>)`; in `forward` it is "no author
  delta" when the only differences are base-only rows/fields.

## Removals and missing fields

A row or field present in the base but absent from the mod dump is ambiguous: the mod may delete it,
or the dump may predate the game adding it. The [diff policy](imc-convert.md#base-trust-and-the-diff-policy---diff)
decides, so the two policies diverge here:

- **`forward` (default for an unproven base)** - the dump is a snapshot, not a deletion:
  - a base-only row is KEPT and named (`row-removal '<row>'` in the report);
  - a base-only field/key is KEPT recursively and named (`field-removal '<row>'.<path>`);
  - nothing is removed, and there is no field-removal refusal.
- **`2way` (default for a proven base, or forced)** - every difference is an edit:
  - **Row-level removal** ⇒ `{op: "remove", row: <Name>}` (row-level only; `DataTable` has no
    field-removal op);
  - **Field-level missing** (row kept, a field gone): not expressible at all ⇒ refuse that table,
    naming the row + field. `--force` skips the table with a warning.
- There is no "unmatched base" bucket any more: the old
  `N base row(s)/field(s) absent from the mod copy - not emitted (unmatched base)` note and the
  `incomplete` target it produced have no producer left. `incomplete` stays in the report enum only so
  older reports still parse.

## Refusals

- Non-JSON payloads (assets are a separate target kind).
- A dump whose top-level shape is not a table (`Rows` missing/not an array) is reported as
  *not a table*, not as a failed diff.
- Any difference the emitter cannot express ⇒ refused, target named, exit 2/3.

## `--format exmod`

EXMOD `Rows` are whole records (`CurrentFile` + `File_Items`), not field ops:

- Emitted for changed/added rows only; identical rows are dropped. In `forward`, an altered row
  carries the recursively merged row (base values plus the mod's), not only the leaf paths.
- EXMOD has **no removal verb**. A table whose `2way` diff needs a removal is refused for `--format
  exmod` with one mode-level line pointing at `--format patch`; with `--force` it is skipped instead
  and the rest of the `.EXMOD` is written. It is never silently "keep the row". A `forward` diff
  produces no removal, so only `2way` hits this path.
- A shipped `<mod>.EXMOD` is the author's declared delta in `forward`: rows it does not name are
  kept at the base value (`stale-row '<row>'`), named rows that need no change are noted.
- `--format exmod` therefore has a smaller expressible set than `--format patch`; the report says
  which format ran and what was skipped.

## `--format auto`

**Default.** `auto` resolves ONE shape for the whole mod's **tables** before anything is written:

- **Pure EXMOD** when every table's EXMOD conversion is `converted`/`unchanged`: one `<mod>.EXMOD`
  per expanded source (`Rows` + `EndOfMod`), no `.patch`, no `mod.info`. An all-unchanged or
  payload-only mod still gets a valid identity stub, so the folder is a loadable mod that carries no
  table delta.
- **CrystalFerrai fallback** otherwise: one inexpressible table (a `2way` removal or field removal,
  an unprovable base table, a self-check failure) switches EVERY table to the `patch` folder
  (`*.patch` + info-only EXMOD + `mod.info`). The two shapes never mix in one folder.

Assets are **not** part of this decision (0.2.166): an EXMOD mod is a folder too, so cooked assets
and every other non-table file ride along as payload in either channel. A `forward` table is
expressible even when the base has extra rows/fields, so it stays pure EXMOD. stderr tags each
target `[exmod]`/`[patch]` with the resolved decision and prints one summary line:
`convert: auto: EXMOD-compatible - N table(s), no .patch and no mod.info` or
`convert: auto: CrystalFerrai patch folder (<reason>) - .patch + info-only EXMOD + mod.info`, each
with `+ N payload file(s)` when files were carried. `--json`/report keep `format: "auto"` and add
`channel` per table target.

## `--format patch` layout (0.2.163)

`patch` (explicit, or the `auto` fallback) is the same flat D8 folder: `mod.info` + one `*.patch`
per converted target + an info-only `<mod>.EXMOD` (`Rows: [{"CurrentFile":"EndOfMod"}]`). The
patches carry the delta, so replaying the folder never applies a table twice; a payload-only source
contributes no EXMOD (its identity is the `mod.info`), while a pure EXMOD output always writes one.
Patch file names drop the table extension
(`AI__D_AIGrowth.patch` for target `AI/D_AIGrowth.json`) - CF reads the document's `target`, not the
name.

## Source

Design: the retired convert design notes (§5, §7, §9). Tests: `app/tests/README.md`
(`test_convert_core` 74, `probe_convert_e2e` 202, `probe_convert_pak_exmod` 26).
