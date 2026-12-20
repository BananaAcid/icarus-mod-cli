---
type: synthesis
area: convert
updated: 2026-12-11
sources: [2026-12-10-todo-convert-hardening, app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.2.166
---

# `imc convert` hardening (0.2.161-0.2.166) — design record

Condensed record of the retired `TODO_conver_hardening.md` (verbatim:
2026-12-10-todo-convert-hardening). The binding
behaviour is on [convert](imc-convert.md), [table targets](imc-convert-tables.md),
[asset targets](imc-convert-assets.md), [data cache](imc-data-cache.md) and
[week/steamcmd](imc-week-and-steamcmd.md); this page keeps the decisions, the depot-store shape and
the test/slice record greppable.

The pass removed the `--base` flag, made the installed build the default trusted base, turned
`--depot` into a selector over a persistent depot store, added `--format auto` and the diff-aware
`--verify`, and completed the flat D8 output folder. It shipped as one version, `0.2.161`;
`0.2.162` made `mod.info` automatic and `0.2.163` added the info-only `patch` EXMOD + drift warning;
`0.2.164` added `--diff` (D24), which supersedes the blanket "every base is trusted" rule (D22).
`0.2.165` makes `--format auto` the default and all-or-nothing for the table half (D25), superseding
the per-table mix (D9) and the "auto shares the flat folder" half of D8. `0.2.166` adds the payload
carry pass and the identity ladder (D26), so assets no longer force the patch channel.

## Decisions (binding at the time, still the rationale)

| # | decision |
| --- | --- |
| D1 | `+quit` is appended to the steamcmd argv **and** the printed command (they must match). |
| D2 | Only the depot store makes a depot reusable; `convert` never writes metadata into Steam's folder and never unpacks a depot as a side effect. The installed build's implicit preparation stays allowed. |
| D3 | `setup data [--week] [--depot]` unpacks a depot's **tables only** into the data cache as `depot_w<week>[-k]`. |
| D4 | Take whatever the depot offers (week/build time); never invent a buildid or an upload date. |
| D5 | With `--depot`, tables and assets resolve to the same target. |
| D6 | A table-only base (cache/week/installed) warns once that assets come from elsewhere. |
| D7 | EXMOD incapability is never silent: no `--force` → `refused` + a mode line naming `--format patch`/`auto`; with `--force` → `skipped` + the same line as a warning, partial EXMOD written. |
| D8 | "Mixed output" = flat CF mod folder (`mod.info` + `*.patch`) plus an info-only `<mod>.EXMOD` (`EndOfMod` only); `patch`, `auto` and `exmod` share the flat shape. |
| D9 | `--format auto` = per table EXMOD else `.patch`, never both; report the choice; all-fallback still writes the empty EXMOD. |
| D10 | Dash-form `CurrentFile` stays exactly as today; only a literal dash inside a path segment is refused (patch hint). |
| D11 | An explicit `--depot` wins over any cache/week lookup - a declaration, never a fallback. |
| D12 | steamcmd runs in `<depots_dir>/steamcmd_temp`, so the store move is a rename; `.depotinfo.json` is written last, into the imc store entry only. |
| D13 | `--force` is a downgrade switch, never a base selector. |
| D14 | `--verify` supports `patch`, `exmod` and `auto`, and writes nothing. |
| D15 | `--base` is **removed** (breaking); `--depot` accepts every shape it did. |
| D16 | No `--current`: with no selector the base is the installed game/server build. |
| D17 | A user-supplied `--depot <dir>` is trusted, week-agnostic; a week mismatch prints one informational line, no degradation. |
| D18 | `setup data --depot` caches tables only; depot assets need `convert --depot <dir>` on the depot root. |
| D19 | New config key `depots_dir` (default `.\depots` under app-temp), resolved like `game_data_dir`/`downloads_dir`; user-owned, never rewritten. |
| D20 | Several manifests of one week get `depot_w242`, `depot_w242-2`, …; week selection takes the highest suffix, lists all matches and names the winner. |
| D21 | `--manifest` keeps the download in the store and prints an OS-specific delete command afterwards. |
| D22 | The installed/default base is trusted: removals are emitted, nothing is `incomplete`; a mismatched mod week only warns. |
| D23 | `--week` and `--depot` are mutually exclusive in both commands. |
| D24 | `--diff auto` separates trust from the diff: only a **proven** base (explicit `--depot`/`--manifest`, or a week-matching base) gets the historical `2way` diff; every other base runs `forward` (base-only rows/fields kept, nested leaf ops, a shipped EXMOD is a binding row filter). `--diff forward`/`2way` force the policy; the report records it as `diff`. |
| D25 | `--format auto` is the **default** and all-or-nothing for the **table half** (0.2.165): pure EXMOD (one `<mod>.EXMOD` per source, no `.patch`, no `mod.info`) only when every table is `converted`/`unchanged`; otherwise the whole table half is the D8 CF fallback (`*.patch` + info-only EXMOD + `mod.info`). `--format exmod` keeps per-table refusals; `--format patch` always writes the folder. |
| D26 | The output is a working **mod**, not only a delta (0.2.166): every scanned source file the delta does not replace (`UI/`, cooked assets, config JSON, readmes, …) is copied verbatim at its content-relative path in BOTH channels. A table dump is never copied (its delta replaces it), source identity files are re-emitted instead, and writer-owned names win. An asset pair the `Actor` differ cannot prove is carried verbatim and reported `copied: true` instead of refused; assets never force the patch channel. Identity is carried (`.EXMOD` spec → `mod.info` incl. `id` → `.modinfo.json` sidecar → name) into the spec header and synthesized `mod.info`; a payload-only source still gets an identity stub. |

> [!warning] Superseded — the asset clause of D25 by D26 (0.2.166)
> "No asset target" is no longer part of the `auto` decision: an EXMOD mod is a folder too, so assets
> and other non-table files ride along as payload. Only a table that needs a `.patch` switches the
> table half to the D8 folder. A raw asset pair is never refused by `imc convert`; it is carried
> verbatim when the `Actor` delta cannot be proven.

> [!warning] Superseded — D9 by D25 (0.2.165)
> The per-table mix is gone. `auto` decides once for the whole mod; a single inexpressible table or
> asset switches the entire output to the D8 patch folder. The all-fallback `Rows: []` EXMOD now
> exists only in that fallback, never in a pure EXMOD mod.
>
> D8's "`patch`, `auto` and `exmod` share the flat shape" no longer holds for `auto`: an
> EXMOD-compatible `auto` writes no `mod.info` and no `*.patch`. The flat CF shape is `patch` and the
> `auto` fallback. See [the format decision](imc-convert.md#the-format-decision---format).

> [!warning] Superseded — D22 by D24 (0.2.164)
> "Every base is trusted" was the 0.2.161 rule and is no longer the default. `--diff auto` emits
> removals and whole-field edits only for a **proven** base; an unproven base (installed build,
> unmatched `--week`, unknown mod week) runs author-intent `forward`, so base-only rows/fields are
> kept. The part that still holds: `incomplete` has no producer and a week mismatch only warns.
> See [base trust and the diff policy](imc-convert.md#base-trust-and-the-diff-policy---diff).

## Depot store and info file

```text
<depots_dir>/                     # raw depots, config key; default <app_temp_dir>/depots
  steamcmd_temp/                  # steamcmd CWD; steamapps/ is created here
  depot_w242/                     # first manifest of that week
  depot_w242-2/                   # second manifest (count-up suffix)
    .depotinfo.json               # written LAST -> a folder without it is a half-move
    Icarus/Content/{Data/data.pak, Paks/*.pak}
<game_data_dir>/
  26613838/                       # installed-build dumps (as before)
  depot_w242/                     # setup data --depot: extracted tables, .cache.json source:"depot"
```

`.depotinfo.json` records `schema_version`, `steamAppId`, `depotId`, `manifestId`, `week`,
`weekDerivedFrom`, `buildAt`, `buildAtSource`, `uploadedAt` (always null), `downloadedAt`, `depotDir`,
`dataPak` (`{size, mtimeMs, sha256}`), `contentPaks` (`{count, bytes}`) and `steamcmdUser`. A missing
file is never fatal (re-derive the week from `Manifest_*` timestamps); the sha256 lets reuse detect a
swapped depot. A depot has **no buildid** - no `Build.version`, an empty exe version, file mtimes are
download time.

`game_data_dir` holds `depot_w*` entries beside `<buildid>` entries, so `listConvertCacheBuilds`,
`cacheBuildIds` and appmanifest comparisons must skip `source:"depot"`, while `--week` and `imc data`
must include them (one listing function, two consumers).

## Base-selection outcomes

| situation | tables | assets | network | removals |
| --- | --- | --- | --- | --- |
| no selector, mod week cached | that cache | installed + D6 warning | no | yes |
| no selector, no/unknown week | installed, auto-prepared | installed | no | yes |
| `--depot <pak shape>` | `data.pak` → scratch | same depot's `Paks` | no | yes |
| `--depot <table tree>` or `<dir with data/>` | that tree | installed + warning | no | yes |
| `--week n` → `depot_w<n>[-k]` / `<buildid>` | that cache | installed + warning | no | yes |
| `--week n` miss + `--manifest` | downloaded depot | same depot | **yes** | yes |
| `--week n` miss, no manifest | installed, loud warning | installed | no | yes |
| no install and empty cache | - | - | no | exit 1 |

> [!warning] Superseded — the removals column (0.2.164)
> A "yes" now needs `--diff 2way`, or a **proven** base under `auto`; an unproven base keeps
> base-only rows (D24). The table/asset/network columns are unchanged.

## Test plan (all offline; no steamcmd, no network)

| ID | pins | file |
| --- | --- | --- |
| T1-T4 | base selection, `--diff auto` resolution, `--depot` shapes, week suffix | `test_convert_core` |
| T6-T8 | `forward` diff (kept rows/fields, leaf ops, spec filter) and mode resolution | `test_convert_core` |
| T5-T8, T10 | store naming, argv/`+quit`/cwd, move + marker order, week derivation, delete hint | `test_convert_depot_core` |
| T9 | `imc data` depot rows; buildid consumers skip them | `probe_convert_depot_e2e` |
| T11-T18, T23, T24 | EXMOD severity (payload-carried assets), auto, flat folder, dash, payload roots, verify, two channels, flags/docs, drift warning, forward kept-row/kept-field/spec-filter vectors (T3, T4e-g, T24f-j) | `ue4/probe_convert_e2e` (+ core) |
| T19 | exact mutation → ops/rows oracle | `test_convert_mutation_oracle` |
| T20 | CF `.patch` inverse, op-for-op | `test_convert_cf_roundtrip` |
| T21 | four IMM dump/EXMOD pairs reproduce row sets, base pinned to cache **26134651** (w255) | `probe_convert_author_oracle` |
| T22 | real depot: tables + assets from one folder, `setup data --depot` | `probe_convert_depot_e2e` |

Offline seams: `runSteamcmd(args)` is injected (`BaseEnv`), spawn options are factored into
`steamcmdSpawnOptions()` (asserted cwd without spawning), `moveDepotToStore` runs on a `temp/`
sandbox, and the fabricated `temp/conv_depot/depot_w242` fixture needs no game install. T21's pin was
corrected from the plan's 26613838: a full cached-build sweep showed only 26134651 reproduces all
four fixtures. `--manifest` end-to-end stays a manual smoke (needs a Steam login).

## Slices and gates

| slice | content |
| --- | --- |
| S1 | no silent no-ops: `Content/` strip, zero-target refusal, dash guard, EXMOD severity lines |
| S2 | test batteries T19-T22 |
| S3 | flags: remove `--base`, `--depot num|dir`, installed default, `--week`, exclusivity |
| S4 | depot store: `depots_dir`, `steamcmd_temp`, `+quit`, move + `.depotinfo.json`, suffix, `setup data`, `imc data`, delete hint |
| S5 | assets: `contentRoot` precedence, D6 warning, identity line, `--verify` inherits |
| S6 | `--format auto` + diff-aware `--verify` for all three formats |
| S7 | flat D8 layout |
| S8 | `--diff auto|forward|2way`: resolve from base provenance, forward kept rows/fields + leaf ops + binding EXMOD filter, report `diff:`, `--verify` expected table |

Every slice also re-pins `bun imc.ts -h`, `bunx tsc --noEmit`, the command golden, `test_mcp_server`,
the four READMEs and `APIENDPOINTS`. T14i-k covers the `patch` flavor round-trip through `imc pack`.

## Migration notes

- `--base` → `--depot` (the flag accepts the same shapes plus a `data.pak`, an install, a server and a
  plain table tree). MCP `imc_convert` lost the `base` property and gained `--format auto`.
- `incomplete` stays in the report enum/summary for older readers but has **no producer**: the
  `N base row(s) absent … (unmatched base)` note and the `--force` add/alter-only path are gone.
- ⚠️ **0.2.164 behaviour change**: with the new default `--diff auto`, a run against an unproven base
  no longer emits row removals or field removals - it keeps the base-only rows/fields. Scripts that
  relied on the 0.2.161-0.2.163 "installed build is trusted" default must pass `--diff 2way`.
  Against a proven base (explicit `--depot`/`--manifest`, or a week-matching cache) `auto` is
  unchanged.
- Test gaps closed (2026-12-11): the converted `patch`, `auto` fallback and default pure-EXMOD
  folders are packed by `imc pack`, an Actor folder survives `--verify` and fails on a hand-edit, and
  a bundle `--edit` prompt lists the written children while later source edits do not re-convert.
  See [convert scope](imc-convert.md#scope-slices-16).
- ⚠️ **Post-output `--edit` (unreleased, breaking)**: `convert --edit` no longer pauses before the
  scan. The conversion runs first; the pause then reviews the written output with the out dir, report
  path and target table in the prompt. Edits made during the pause do not re-convert, and `cancel`
  keeps the output and exits with the conversion's code. T23a-x in `probe_convert_e2e` pins it.

## Source

`TODO_conver_hardening.md` (retired 2026-12-10) →
2026-12-10-todo-convert-hardening. Tests:
`app/tests/README.md`. Contracts: [`--base` removal](imc-contracts.md) (convert rows).
