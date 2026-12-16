---
type: entity
area: convert
updated: 2026-12-11
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.2.166
---

# `imc convert` — asset targets (`Actor` patches)

Slice 2 of [`imc convert`](imc-convert.md) converts cooked asset pairs into CrystalFerrai `Actor`
patch documents. The differ is **complete-or-refuse**: an asset is either reproduced exactly by the
`Actor` integrator or the pair is carried verbatim as payload (never a lossy asset patch, never a
refused mod). Only `--format patch` writes an `Actor` patch for a faithful delta; the EXMOD channel
documents tables only and always carries the pair. The upstream author cook flow
and the UAssetAPI four-step mechanics are on
[uasset authoring](uasset-authoring-and-patching.md).

## Pipeline

1. **Scan.** `.uasset`, `.umap` and `.upk` are asset targets. `.uexp` and `.ubulk` are sibling
   payloads: they are accounted for but converted with their `.uasset`, never as a second target.
2. **Game pair.** Ordered precedence: the **base's own `Paks`** (`<contentRoot>\Paks`, i.e. a
   `--depot` root with `data.pak` = the SAME build as the tables), then `game_assets_dir` (an unpacked
   game asset tree, relative values under `app_temp_dir`), then selective `repak list`/`repak unpack`
   of the installed `Icarus/Content/<rel>` into `<app_temp_dir>/convert_asset_extract` (removed in
   `finally`). A missing pair (a brand-new asset) carries the pair verbatim as payload with the
   `game_assets_dir` / repak / game-paks reason.
   A table-only base (`--week`, the installed build, a table tree) warns **once** that the assets do
   not come from the same build (D6), and the identity line appends ` + assets from <source>`.
3. **Dump.** Rust `uw_asset_json` is a mechanical serializer: FNames by content, package indices as
   `{kind: null|import|export, ...}` references, a canonical `Debug` signature per property/export
   (a clone whose FNames are replaced with `FName::new_dummy(content, number)`, so equality is
   index-independent). `value` renders only the expressible scalar subset; everything else stays
   `null` and is proven by its signature. The TypeScript side strips binary-layout fields and
   resolves raw `PackageIndex` numbers to content tokens before comparing.
4. **Diff.** `diffAssetJson` in `commands/convert__core.ts` owns the policy and emits the `Actor` delta.
5. **Self-check.** Apply the plan with the real `integrateActorAsset`, re-dump with `assetJson`,
   compare with `verifyActorJson`. Only then is the `.patch` queued.

## Expressible deltas

- **CDO scalar override** — a property present in both copies whose type is Bool, Float, Double,
  the integer kinds, Name, Str, Object or Interface.
- **CDO scalar creation** — a mod-only property of one of those types; the integrator creates it
  on the CDO.
- **SCS component injection** — a mod-only `SCS_Node`; its `ComponentClass` must resolve to a
  `/Game/...` package. The integrator synthesizes the node, the `_GEN_VARIABLE` template and the
  three imports. Native `/Script` classes and same-package exports are refused because
  `add_asset_imports` always appends `_C` to a blueprint asset.

The CDO export signature embeds its properties and component list, so it legitimately differs for
both kinds of delta; the differ therefore validates the property map and component set separately.

The diff policy deliberately lives in TypeScript (`diffAssetJson`), not Rust: it shares the report,
buckets and `incomplete` logic with the table diff and must stay testable without wasm. Raw Rust
equality between two assets would also be unsound — `Property`/`FName` derive index-based equality
and print name-map internals in `Debug`, and a shared index is not a shared name.

## Carried as payload (never a refused mod)

A target the `Actor` differ cannot express is **not** a refused mod (0.2.166). The pair is copied
verbatim at its content-relative path and reported `unchanged` with `carried as payload` and
`copied: true`; the rest of the mod still converts. The named reasons:

- Property removed by the mod (no delete verb), or a changed property type.
- A type outside the scalar subset (`Array`, `Set`, `Map`, `Struct`, `Text`, `Enum`, `Delegate`).
- An existing component changed or removed (inject only, never edit).
- Any other changed/added/removed export, including a changed component template.
- Engine/version stamp mismatch, class identity mismatch, or a missing CDO / generated class /
  `SimpleConstructionScript`.
- **A UE5 cooked pair** (0.1.136): the shipped `uasset-wasm` backend is pinned to UE4.27 and cannot
  model UE5, so the pair is carried instead of parsed by the wasm. This is the convert side of the
  engine gate in [pack flow](imc-pack-flow.md); see [engine compatibility
  research](imc-engine-compat-research.md) for the UE5 backend plan. The pack merge still refuses or
  warns rather than writing a pak the game would reject.
- A pair with no game base (a brand-new asset): carried verbatim.

The table [diff policy](imc-convert.md#base-trust-and-the-diff-policy---diff) does not change asset
targets: the asset differ is property/copy based, never removal based. An unproven base only warns.

Channel consequences:

- `--format patch` (and the `auto` fallback) diffs the pair into an `Actor` patch when the delta is
  faithful; only then is a `.patch` written. Otherwise the pair is payload.
- `--format exmod` and a pure EXMOD `auto` document tables only, so **every** asset pair is payload
  there. See [the format decision](imc-convert.md#the-format-decision---format).
- The `--merge-uassets` caller keeps the strict policy: a shared property/component aborts the merge
  (`--force-uassets` is the explicit later-binary fallback). See [merge rules](imc-merge-rules.md#f7-in-detail).

## Output and report

- File: `<rel with / -> __>.patch` (e.g. `BP__Systems__BP_IcarusGameMode.uasset.patch`).
- Document: `{schema_version: 1, type: "Actor", target: "Icarus/Content/<rel>", data: {properties?, components?}}`,
  validated with the real `parseCfPatchDoc`.
- Report ops count assets as `~N property(ies), +N property(ies), +N component(s)`; tables keep
  their row/field wording unchanged.

## Second caller: `--merge-uassets` (0.1.106)

`imc convert` is the user-facing surface of this differ; repack's `--merge-uassets` is an
**internal caller**, not a second asset implementation. `app\app\uasset_merge.ts` →
`planMergedActorSpec()` uses `diffAssetJson` for the later mod pair vs. the game base, verifies it
with `verifyActorJson`, diffs the earlier build asset the same way, refuses a shared
property/component, and proves the stacked integration before the CrystalFerrai actor pass writes
the pair. The mod-vs-game delta is cached by content hash (`UASSET_MERGE_SCHEMA = 'cf-actor-merge-1'`
+ rel + mod pair + game pair) under `<app_temp_dir>\cf_uasset_merge_cache`; a cache hit skips the
diff/self-check but the disjointness check against the current earlier asset still runs.
Policy consequences: the same refusal list applies at pack time, `--force` never bypasses it, and
`--force-uassets` is the explicit later-binary fallback. See
[merge rules](imc-merge-rules.md#f7-in-detail) for the F7 interaction.

## Test coverage

- `test_convert_asset_core.mjs` (42) — synthetic JSON fixtures, no wasm.
- `probe_asset_json.mjs` (18) — real `BP_IcarusGameMode` pair: dump, diff, plan, integrate,
  self-check, every normalized export signature, byte-identical roundtrip; skips without samples.
- `probe_convert_e2e.mjs` T17 — the D6 table-only-base warning + `+ assets from` identity line
  (synthetic); T20 — real pair through the CLI via `game_assets_dir`; T20 skips without samples or the
  wasm payload.
- `probe_merge_uassets.mjs` (34) — the `--merge-uassets` caller: disjoint stack, three-mod stack,
  conflict refusal, forced fallback, default abort, foreign-class refusal, cache reuse,
  component+property stack, JSON overlap still aborts.
