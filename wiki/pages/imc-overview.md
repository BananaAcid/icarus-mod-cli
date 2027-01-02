---
type: entity
area: overview
updated: 2026-12-27
sources: [app-agents-md-2026-12-02, app-codemap-2026-12-02, app-changelog-2026-12-02, 2026-12-23-todos-ue4ss-rework]
as-of: 0.3.243
---

# imc — Icarus mod-manager CLI

`imc` is a mod manager for the game *Icarus*: it downloads mods from GitHub-based registries,
extracts and merges them against the game's own data tables, and packs the result into a `.pak`
the game can load.

## Shape

| Fact | Value |
| --- | --- |
| Entry | `imc.ts` at the repo root — it only does `import './app/main.ts'` |
| Launchers | **Dev only**: `imc.cmd` (cmd.exe) and `imc.ps1` (PowerShell, forwards `@args` verbatim so `&`-bearing signed URLs stay intact). The released entry is the compiled `imc`/`imc.exe` |
| Code | `app/app/main.ts` (~7.8k lines) plus `app/app/commands/*.ts` (one entry per command surface) and the `core/ engine/ repos/ mods/ asset/ platform/` modules |
| Runtime | **Bun only** since v0.1.75. `engines.bun >= 1.4.6`. Node.js was dropped entirely. |
| Language | TypeScript, **erasable syntax only** — no enums, namespaces, or parameter properties |
| Repo root | `app/` (also the `APP_DIR` of a source run) |
| Release binary | `bun build --compile` single executable |

The launcher exists so `package.json` and `config.json` stay at the package root where `APP_DIR`
expects them.

## Gates after every change

```powershell
cd app
bun imc.ts -h                        # real parse + run (Bun has no --check; node --check gave a FALSE OK on .ts)
bunx tsc --noEmit -p tsconfig.json   # must exit 0 / error set must not grow vs baseline
```

Do not trust `node --check` on `.ts` — it reported success on files Bun refused to parse.

## Command surface

| Surface | Purpose |
| --- | --- |
| `imc` (no arguments) | prints the full usage and exits `0`; when a `DO_SETUP` file sits next to the binary or `IMC_DO_SETUP` is set, it runs the desktop first-run flow instead ([DO_SETUP start-up](imc-do-setup.md)) |
| `imc <mod> ... [--edit] [--deploy] [--week]` | pack/merge flow (the default command) |
| `imc deploy [<mod> ...] [--target [<target>] ...]` | upload/copy already-built `.pak`s without repacking (or with `--verbatim` one already packed file byte-for-byte; see [deploy](imc-deploy.md)) |
| `imc mods list\|search\|download\|extract\|update\|meta` | registry browsing and the local mod store |
| `imc convert <mod>` | derive CrystalFerrai `.patch` / `.EXMOD` from a mod's whole table dumps or cooked assets |
| `imc setup <step>` | environment setup (imc-handler, 7zip, repak, data, specs, registry, repos, mods, migrate, mergeoptions, ue4ss); `setup opencode` reports the external + local internal installs/versions, marks the one in use, and prints the short `Then set it up:` steps when found or full instructions/install hints when missing; `setup duckcli` prints fallback info/instructions only; `setup rclone` does the same for the recommended upload helper, `setup opencode now [--latest]` installs the pinned/latest internal OpenCode copy, and `setup rclone now` downloads the pinned rclone `v1.76.1` into `rclone_dir` (`imc deploy` then uses a PATH rclone first, then that cached copy); `setup wiki [--force]` downloads the repo `wiki/` into `<app_temp_dir>/wiki` (info-only at the end of `setup all`); `setup imc-handler` registers `imc://` (see [url handler](imc-url-handler.md)); `setup nxm-handler` is the opt-in `nxm://` handler (never run by `setup all`, which only reports what it is good for and how to install it; see the same page); `setup ue4ss [latest|<version>] [--pin|--unpin] [--force] [--uninstall] [--json]` status/install a
version/`--pin`/`--unpin`/`--force`/`--uninstall` of the UE4SS core from the dynamic release catalog
(built-in verified 4.0.0 offline fallback; see [UE4SS support](imc-ue4ss-support.md)) |
| `imc help` \| `imc ai` | **AI help session** (not the CLI help): path-aware prompt + pause, `e` launches a configured AI |
| `imc --help [<command\|--option>]` / `-h` / `-?` | the **CLI help** - the one-screen command reference, or only the matching entry block(s) when a topic is given (`--help=<topic>` is the same query) |
| `imc unpack <pak>` | unpack a pak |
| `imc data`, `imc week` | game-data cache listing / current content week |
| `imc status` | offline "needs repack / needs deploy" verdict for the weekly loop |
| `imc game updates` | multi-app (client + dedicated server) update report |
| `imc repos`, `imc config`, `imc update` | repo listing, config display/search/edit, self-update |
| `imc start [mcp\|mcp-stdio]` | host the long-running services: `mcp` = Streamable HTTP (default, `/mcp`), `mcp-stdio` = opt-in stdio (see [MCP](imc-mcp-server.md)) |

The AI help session is deliberately separate from the CLI help: `imc --help` prints the command
reference and exits, while `imc help` writes a prompt and pauses (see
[AI help session](imc-help-session.md)). Bare `imc` without a `DO_SETUP` trigger prints the same
full usage as `imc --help` and exits `0`; the desktop first-run flow is on
[DO_SETUP start-up](imc-do-setup.md).

**Filtered help:** `imc --help <command|--option>` (or `--help=<topic>`) prints only the matching
help block(s) built by `showUsage()` - no topic and `--help --config <overlay>` stay the full screen
(golden byte-identical). Command queries match the leading literal command words of `Usage:` entries
as a prefix (`pack`, `setup`, `setup ue4ss`, `mods download`; an optional leading binName is
ignored; `repack` selects the bare `imc <mod> ...` block); every matched entry keeps its
continuation lines. Option queries (leading `-`, e.g. `--force`, `-f`, `--json`) match flag tokens
in the `Options:` flag column and the `Filters` block, returning all matching blocks in screen order
with one blank line between non-adjacent entries (adjacent entries stay contiguous). Matching lives
in the pure `app/core/help_filter.ts` (`filterHelpLines()`); output still goes through `logHelp()`
so the color gate is unchanged. An unknown topic exits `1` with `Unknown help topic: <topic>` on
stderr (with `--json`: `{ok:false, error:["abort","USAGE_INVALID","..."], summary:{}}`). MCP
`imc_help` accepts the same topic as optional `topic`.

Color is decided by ONE gate for every colored surface - the `--help` screen, the ` | ` listing
rows, the `mods update` compare table and the pack/merge log lines: `NO_COLOR` (any value) disables it, `FORCE_COLOR` (any
value except `0`/`false`) forces it even into a pipe, and otherwise only an interactive stdout
(`isTTY`, `TERM` not `dumb`) is colorized. `imc --help` documents the knobs in its `Environment:`
block; `--json` never carries ANSI. The syntax highlighting reads the program name from
`package.json` `binName`, never a hardcoded `imc`; the first command word after it is highlighted
(`imc setup` colors `setup`, `imc <mod>` and `imc "<search term>"` stay uncolored), while hyphenated
literals such as `imc-handler` and `mcp-stdio` stay plain.

The ` | ` mod listings (`imc mods`, `imc mods <term>`, `mods download`, `mods extract`, the
`mods meta`/`mods pin` identity rows, and `imc repos` / `imc mods list`) use that same gate. The
keyword of each section is underlined, the value keeps a per-role color from
`Bun.color(..., 'ansi-16')` and the `|` itself is gray. Without an override a piped/redirected
listing, `--json` and the golden captures stay byte-identical, and `mods update`'s fixed-width
compare table only tints its changed version part. One shared renderer (`app/listing_color.ts`) owns
the palette. `-s`/`--simple` is a text-output filter: on a mods listing it hides the path/URL columns
(`file:`, `modinfo:`, `repo:`), while on `imc repos` / `imc mods list` it prints only the repo URLs
(one per line, never colored). A listing with `--json` refuses the pair (the document always carries
every field), and a named update/download/extract is refused too.

The pack/merge log (`imc pack` / bare repack) uses that same gate: tagged `[Mod  x/N] [ACTION]` and
`[Pack] [ACTION]` lines with width-matched continuation indents for `[SCRIPT]`/`[DATA]`/`[INFO]`/`[MODS]`
details, plain layout unchanged when ANSI is stripped; format rules and test gate live on
[testing](imc-testing.md#structured-packmerge-log-02190).

Every command accepts `--json`; stdout is one valid JSON document (see
[json layout](imc-json-layout.md)). Multi-item commands (`mods download/extract/update <names>`,
bare `mods update`/`update all`, `deploy`, `convert`/`--verify`, pack/repack, `setup <target>`,
listings/search) stream the domain list rows with `,` lines between them, then closing
`ok`/`error` and a nested compact `summary` object on its own line; summary-only info commands
(`repos`, `mods meta`, `mods pin`/`unpin`) nest totals under `summary`. An interactive-TTY
progress display goes to stderr (`--no-progress` disables it; only when stdin, stdout and stderr
are all non-dumb terminals and `--json` is off). Repo mod downloads, the `setup` installers (`opencode now`,
`rclone now`, `7zip`, `repak`, `unrealpak`, `ue4ss now`/`--force`), `imc update` and `setup wiki` show a two-row
pip/uv-style block - `Downloading <what> (<total> MB)` over a colored bar with
`written/total MB`, `speed MB/s` and `elapsed h:mm:ss` - erased before real output; format/gating
rules live on [testing](imc-testing.md#output-stream-convention). The full flag/value/default
reference is `app/COMMANDS.README.md`.

Dispatch is a **first-match-wins** table (`MAIN_COMMANDS`) whose order *is* the grammar; anything
that matches nothing falls through to the pack flow. See [pack flow](imc-pack-flow.md).

## Configuration is a three-layer ladder

`package.json` `config` (read-only defaults) → live store `<appdir>\config.json` (sparse overrides,
plus any key explicitly `imc config set` to its default) → `--config/-c` JSON overlay (in memory
only). `CFG` is exactly that composition.
See [config store](imc-config-store.md).

## Where to look

- [build and versioning](imc-build-and-versioning.md) — version scheme, single binary, file discipline.
- [merge rules](imc-merge-rules.md) — F1–F10, D1–D3 (EXMOD dependencies), the safety rules, IMM parity.
- [deploy](imc-deploy.md) — upload/copy built paks without repacking, resolution tiers, transports, compression.
- [convert](imc-convert.md) — the whole-file → `.patch`/`.EXMOD` command, base ladder, buckets;
  [convert assets](imc-convert-assets.md) — the complete-or-refuse `Actor` diff.
- [testing](imc-testing.md) — exit codes, output-stream convention, environment pitfalls,
  automation contract.
- `app/COMMANDS.README.md` — every command with positionals, flags, values, defaults and JSON shapes.
- `app/EXAMPLES.README.md` — runnable examples for every command.
- `app/AUTOMATION.README.md` — PowerShell/Bash recipes (repack check, updates, own mods,
  mergepack, deploy, scheduler).
- [command backlog](imc-command-backlog.md) — completed output/JSON/automation design record:
  exit-code and stream behavior, `--json` coverage, T1–T5 decisions.

## Source

Full original document: app-agents-md-2026-12-02 —
preamble + `## INDEX` at the top.
