---
type: entity
area: architecture
updated: 2026-12-23
sources: [2026-12-14-todos-code-rework, app-agents-md-2026-12-02]
as-of: 0.2.232
---

# Command-module layout (one file per command)

The 2026-12 rework split the 20,050-line `main.ts` into one module per command surface. WHERE a
symbol lives is the codemap; this page holds the layout RULES and why they exist.

## The layout

- `app/app/commands/<name>.ts` — one entry per command surface (`config.ts`, `mods_list.ts`,
  `setup.ts`, `pack.ts`, ...). The old `command_` prefix is gone.
- `app/app/commands/<command>__<part>.ts` - a support file owned by ONE command: `convert__core.ts`
  (the pure convert core), `setup__steps.ts` (the setup chain as data) and the 17 `repack__*.ts`
  modules split out of `repack.ts` (2026-12-23: context/bindings, prepare, edit, ue4ss, identity,
  bundle, payload, table_plan, payload_tables, checks, accounting, apply, patcher, assets,
  patch_set, merged, tail). Double underscore, always.
- `app/app/{core,engine,repos,mods,asset,platform}/` — pure / CLI-agnostic shared modules;
  `types/wasm.d.ts` holds the ambient wasm typing. `main.ts`, `prompts.json`, `ue4/` and `ue5/`
  stay at `app/app/` root.
- A 12–40-line command module is intentional (`setup`'s `specs`, `registry`, `opencode`, `duckcli`
  steps). Do not merge them back into one "content" file.

## Module boundaries

A command module imports node builtins, its domain modules and `core/` — **never `main.ts`**. A
cycle breaks the source run and every text-extraction test. Runtime values (paths, the live config
object, `spawnTool`, AI-harness hooks) enter through a host context instead:

| shape | when | examples |
| --- | --- | --- |
| explicit `host` parameter | small surface, few values | `commands/start.ts`, `commands/deploy.ts` |
| pushed `set<X>Context(host)` | a moved body with dozens of values and exported glue | `setConvertCliContext`, `setRepackContext`, `setDownloadsContext`, `setMods*Context`, `setArchivesContext`, `setPakToolsContext` |

The pushed form binds the host ONCE and keeps the module's lines using `main.ts`'s names (`APP_TEMP`,
`CFG`, ...) as module-level bindings, which is what let ~2,000-line bodies move byte-identically.
`cfg` is the live config object, so in-place mutations stay visible. `main.ts` keeps only the host
literal plus one `set...Context(...)` call. `repack.ts` follows the same rule for its split:
`repack__context.ts` holds the types, the `RepackHost` live bindings and `setRepackContext`, and
every `repack__*.ts` phase imports only the bindings it uses; per-invocation state travels as an
explicit object parameter (`finalFlag`, `MergeAccounting`, the phase params/result objects) so the
recursive bundle inner builds stay re-entrant.

`main.ts` retains: header/runtime/types, `MAIN_COMMANDS` + `main()`, the cross-flag guards, the
resolver/merge/download engines that were not extracted, and the fall-through `runRepackCommand`
call. It is ~6,600 lines now, down from 20,050.

## Moves are verbatim

No reformatting, message edits, output reordering or exit-code changes. Every phase ran
`tsc` + `imc -h` + the command golden + `test_help_color`, plus the touched surface's probe. A
helper that could not move without a behaviour change stayed where it was.

## One home per helper

The audit's duplicates are single-sourced: `isRecord` (`core/utils.ts`; the laanp parser's lookalike
is `recordLooksStructured`), `isPlainObject` (an alias of `isRecord`, kept so ~31 call sites did not
have to be renamed), `readTextOrNull`/`rmQuiet` (utils only), `captureJsonConsole`
(`core/cli_output.ts`), `optionalArgValue` (`core/parse_args.ts`), `runNameBatch` (`core/name_batch.ts`), the listing row
builder (`core/listing.ts`), the setup chain (`commands/setup__steps.ts`), `stripMountPrefix`
(`mods/mod_files.ts`), the `config` value grammar (`core/config_keys.ts`), the laanp merge channel
helpers (`asset/laanp_merge.ts`) and the `mods update` version verdict (`mods/mod_version.ts`).
`main.ts` carries no CLI/argument types of its own: `CliArgs`/`ModInputSpec` live in
`core/parse_args.ts` and the repo / download / pack request shapes live in
`repos/repo_parsers.ts`, `repos/downloads.ts` and `commands/repack.ts`.

Two dedupes are deliberately REJECTED:

- `zip_tools.ts` keeps its own `errMsg` mirror — `probe_zip_extract_e2e.mjs` pins "zip_tools imports
  node builtins only"; the mirror carries a do-not-dedupe comment.
- The four operand flows (`unpack`, `mods extract`, `mods meta`, pack) share the resolution LANGUAGE
  (`mods/operand_resolve.ts`) but not one function: their miss/ambiguity text, JSON documents and
  exit codes differ.

Renamed bug magnets (internal only, output byte-identical): `normalizeModVersion`,
`highlightVersionParts`, `pickGithubAsset`, `stdinIsTTY`, `spawnTool`, `recordLooksStructured`.
Host-context property KEYS (`runTool:`, `isTTY:`) were never renamed.

## Tests that read source text

Several tests extract real function text from a module and compile it standalone. When a symbol
moves, retarget the test to the new file **in the same commit** and keep its markers. `tests/README.md`
is the inventory.

## Open items

- `FLAG_SCOPES` (one table for the ~45 cross-flag guards in `main()`) is deferred by user decision:
  the messages are user-facing, so a table rewrite needs a verbatim-string gate. It is not needed for
  the split.
- The P2 leftovers: the laanp merge helpers (with the config/version helpers next to them) moved to
  `asset/laanp_merge.ts`, `core/config_keys.ts` and `mods/mod_version.ts` (2026-12-14) — dead
  `ContribRun`/`CfAsset*`/`JsonTable` copies and the duplicate `normalizeModVersion` went with it.
  The config store moved to `core/config_store.ts` in the same pass: it exports the live
  `CONFIG_STORE_*`/`PERMISSIBLE_BASE` bindings and takes the app dir, package defaults, per-user data
  dir, writability probe and `deepMergeConfig()` through `ConfigStoreHost` (pushed once by
  `initConfigStore()`), so the module never imports `main.ts`. The argv grammar followed into
  `core/parse_args.ts` (`CliArgs`/`ModInputSpec`, `ARGV_VALUE_FLAGS`, `rawCommandHead()`,
  `optionalArgValue()`, `parseArgs()`) with the usage error, resolved `--out` default, filter grammar
  and the three command-word recognizers entering through `ParseArgsHost`. Nothing of the P2 list is
  left in `main.ts`.

## Source

2026-12-14-todos-code-rework — the implementation
contract, the per-phase decisions and the gate evidence.
