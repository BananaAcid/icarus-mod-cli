---
type: synthesis
area: pack
updated: 2026-12-15
sources: [2026-12-06-todos-repackability, app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.2.188
---

# Repackability — rebuilding a merged pack from its own files

Condensed record of the retired `TODOS_repackability.md` (verbatim:
2026-12-06-todos-repackability). Binding behaviour
lives in [pack flow](imc-pack-flow.md#repack-inputs-2026-12-06) and the
[contracts](imc-contracts.md#merge-and-pack); this page keeps the verified evidence, the decisions
and the implementation record greppable.

## The question

A merged modpack "should be able to be built again from the files within". `imc` 0.1.155 could not:
it picked the first `*.EXMOD` as the merged spec, treated a merged-pak input as one payload mod,
applied only one laanp script, dropped merged rows, and never recorded what the pack was made of.

## Answer

- **`minimal`** (default) is a recipe: the pak records its constituents, and a rebuild re-resolves
  them from the mod store. A now-unavailable mod is a hard error (exit 1), exactly like `--modlist`.
- **Offline rebuild** ships the rebuildable artifacts in the pak. 0.1.156 called this `recoverable`
  (lean); 0.1.159 replaced it with the explicit `exmod` and `mixed` modes (see
  [output modes](imc-pack-flow.md#merged-output-modes-01159)).
- **`patch`** (0.2.168, explicit only) keeps the working merged pak and adds a flat CrystalFerrai
  `.patch` set at the content root plus `mod.info` and an info-only merged spec. The documents are
  diffed against the game base, self-checked, and inert in-game (CF reads them from a folder); a
  repack re-resolves like `minimal`.
- Nothing degrades silently: unresolved inputs fail, baked content is warned and recorded.

## IMM ground truth (verified, not inferred)

Read from the `w255`/`w258` IMM 2.5.2.0 snapshots:

- A merged pak contains only `Icarus/Content/<base>.EXMOD`, `readme.txt` and the merged payload - no
  per-mod specs, no scripts, no `mod.info`. The mod list (`<base>.txt`) sits **next to** the pak.
- The merged EXMOD has exactly eight keys (`name`, `author`, `fileName`, `version`, `week`,
  `Level2`, `Mods`, `Rows`); `Mods[]` is `{ModName: <extracted folder name>, Rank: 1..n}`, folder
  names with warts included. `readme.txt` uses display names where IMM knows them.
- IMM's richer identity (`displayname`, `author`, `version`, …) lives in its own install store, not
  in the pak. So an IMM pak alone cannot be rebuilt - which is exactly the `minimal` contract.

Consequence: keep `Mods[]` byte-shape IMM-compatible; put stable identity in a sidecar
(`.modpack.json`), never in `Mods[]`; recoverable artifacts must not be named `*.EXMOD` (the main-spec
glob would pick them).

## Audit of 0.1.155 (root causes)

| # | cause |
| --- | --- |
| R1 | main spec = first `*.EXMOD` glob hit, never the merged spec |
| R2 | merged semantics gated on `sources.length >= 2`, so one merged-pak input was "one mod" |
| R3 | only the chosen spec was staged; per-mod specs of a merged input were not |
| R4 | only one laanp script was found/applied (`shallowest, first`) |
| R5 | merged `Rows` were attributed to mod 1 and dropped in `script` mode |
| R6 | payload root `Icarus` for an external `Icarus/Content` extraction produced `Content/Content` |
| R7 | extraction merged into the target, leaving stale payload from an older build |
| R8 | a folder of `.pak`s (game `Paks/mods`) was treated as one payload mod and got a synthetic spec |
| R9 | the merged spec went stale after a rebuild |
| R10 | no stable identity/recipe - only folder names + ranks |

Probes (`test_runs/20261206_repack_probe/`) confirmed each: stale 197-file payload, only 1 of 2
scripts applied, per-mod specs dropped and the stale merged spec shipped byte-identical, a
`mods_P.pak` synthesized into the game folder, and doubled `Icarus/Content/Content` mounts.

## Decisions (2026-12-06, all closed)

| # | decision |
| --- | --- |
| D1 | `minimal` is the default merged output; it depends on external mods. |
| D2 | Offline mode **never converts**; a constituent with no reconstructible channel is `baked` + warned, pointing at `imc convert`. |
| D3 | IMM `Mods[]` compatibility is required - keep what IMM puts there. |
| D4 | A fixed-name `.modpack.json` carries the extra info; `Mods[]` is not overloaded. |
| D5 | Repack preserves the recipe (ranks/identity); nested packs are not collapsed. |
| D6 | No silent degradation; unresolved/unrecoverable content is reported. |
| D7 | Offline mode is lean: per-mod specs/scripts/CF patches only; assets stay merged and are not replayable. |
| D8 | `Rank` 1..n is authoritative in both modes; `_imc/<rank>/` mirrors it. |
| D9 | Mods or modpacks merged produce exactly one `.modpack.json` inside the new pak. |
| D10 | A single-mod pak has no `.modpack.json`; a repack of one must not carry one. |
| D11 | No recipe → rebuild from `Mods[]` (+ `Rank`), with a warning. |
| D12 | The recipe lives only inside the pak - never beside it, never deployed. |
| D13 | Each entry records `modid` (CF `mod.info` id) and `patched`; `modid: null` is honest for plain EXMOD mods. |
| D14 | `readme.txt` display-name behaviour stays as-is (folder names). |
| D15 | The recipe is always recreated from the build's actual constituents; never carried, merged or repacked. |
| D16 | A nested legacy merged pack is flattened by its `Mods[]` in `Rank` order with a warning; unresolved entries fail. |
| D17 | A nested pack's recorded merge mode is adopted per constituent; a mismatch with the outer mode warns. |
| D18 | No `--pin-recipe`: a repack always follows the newest constituent. |
| D19 | Pin state is copied into the recipe; a pinned constituent must resolve `pinnedVersion` (else exit 1); `--force` builds newest, records `forcedPin: true`, and leaves the store untouched. |
| D20 | No `--strict`: degraded results are warnings + a JSON `degraded[]`, exit 0; `exit 3` stays "pack aborted". |
| D21 | No auto-convert, at pack or repack time; `imc convert` stays explicit. |

## What shipped

- **P0** (safety, 2026-12-06): clean staging extraction, mount-safe payload root, folder-of-paks
  refusal, merged-shaped main-spec selection, and recipe-first expansion (legacy `Mods[]` by `Rank`
  with a warning; recursive flatten; cycle/missing = exit 1).
- **P1**: recipe writer (`app/app/modpack.ts`), identity resolution `modid` → `fileName` → `modName`,
  pinned-version enforcement, `Rows: []` for minimal merged output, single-mod keeps its own spec and
  script, nested modes adopted.
- **P2/P3**: recoverable staging and the table/asset ledger, the `--json` `modpack` block, the
  post-merge self-check, and the legacy fallback. Docs and the four READMEs synced.
- Later: 0.1.157 renamed `channels[]` to readable tags and added `merge_uassets`; 0.1.158 records the
  engine/pak stamp from the game exe (`{generation, version, source}` / `{generation, version,
  iostore}`); 0.1.159 replaced the lean staging with the four explicit output modes; 0.2.168 added the
  explicit-only `patch` mode (working pak + a flat CF `.patch` set at the content root).

> [!warning] Superseded
> §5.4 of the source (neutral `_imc/<rank> <mod>/{spec.json, script.txt, patch/, mod.info.json}`,
> "never a `*.EXMOD`", no payload copy) was replaced by the 0.1.159 modes: `exmod` ships shipped
> specs as `<mod>.EXMOD` under `_imc/`, `mixed` ships complete per-mod folders including payload.
> A legacy `packMode:"recoverable"` recipe still reads and normalizes to `mixed`. What did **not**
> change: recipe output-only/regenerated, single-mod omits it, ledger warnings, pinned-version gate,
> and no auto-convert.

## Still binding edges

- A pinned version that no longer exists says "pinned version not available", not "mod missing";
  `--force` must never edit `.imc-pins.json` (point at `imc mods unpin`).
- A `patched: true` constituent may not exist in any repo - report it instead of substituting the
  published build.
- `ModName` is a folder name, not a stable identity; collisions resolve by `modid`/`fileName`/sha.
- Lean/offline rebuilds cannot reproduce asset order and the exact bytes of a table the merge never
  re-derives - warn, never claim a complete rebuild. Since 0.2.188 a payload table that the merge
  derives from the game dump is ledgered `exact` (its dump is staged under `_imc/` in the
  recoverable modes), so it no longer counts as an unreproducible baked table; the baked-copy
  warning stays for tables the plan could not derive. `pack_modmeta=false` never suppresses the
  recipe.

## Source

`TODOS_repackability.md` (retired 2026-12-06) →
2026-12-06-todos-repackability. Rules:
[pack flow](imc-pack-flow.md#merged-recipe-modpackjson-p1-2026-12-06),
[ledger](imc-pack-flow.md#the-ledger-p3-2026-12-06), [merge rules](imc-merge-rules.md),
[mod pins](imc-mod-pins.md).
