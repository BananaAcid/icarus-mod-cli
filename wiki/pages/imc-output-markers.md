---
type: entity
area: output
updated: 2026-12-29
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-27-user-docs-sync-surface-note]
as-of: 0.3.247
---

# Human output markers (`[<Tag>]`)

The human (non-`--json`) output of the approved action commands starts every non-empty line with
exactly ONE leading marker: `[Tag] rest`, or a composite `[Tag] [Sub] rest`. Blank lines stay
blank. Error lines (written to stderr) carry an additional `[ERROR]` marker after the leading
tag/sub: `[Tag] [ERROR] rest` or `[Tag] [Sub] [ERROR] rest`, with `[ERROR]` and the message in
bold bright red (`1;31`). Warning lines (written to stderr) carry `[WARNING]` instead:
`[Tag] [WARNING] rest` / `[Tag] [Sub] [WARNING] rest` in bold yellow (`1;33`), with a redundant
`Warning: ` / `WARNING: ` prefix dropped. Setup info-only blocks (hints/instructions/status texts
that only announce what a separate subcommand does) carry `ℹ️` after the tag/sub on their first
non-empty line and paint the message text bold cyan (`1;36`), e.g.
`[Setup] [autocomplete] ℹ️ shell completions are not installed by setup all - install them with:
imc setup autocomplete <shell>|all`. The marker is always part of the plain text (piped/captured
logs carry it); colors are added only through the shared `isColorEnabled()` gate in
`app/core/help_color.ts` (`NO_COLOR` wins, `FORCE_COLOR` forces, `TERM=dumb` off, interactive
TTY), gated per stream (stdout for log lines, stderr for warning/error lines). Under `--json`
(`JSON_MODE`) no marker is emitted anywhere: JSON fields, stderr status lines, warning/error
arrays and setup step `details[]` stay raw.

## Marker grammar

- One leading marker per non-empty output line; an empty `rest` renders as `[Tag]` /
  `[Tag] [Sub]`. Composite markers keep one leading command tag only.
- Error lines (`console.error` inside a scoped command, always stderr) become
  `[Tag] [ERROR] rest` or `[Tag] [Sub] [ERROR] rest` (or the empty-rest forms). `[ERROR]` and
  `rest` are bold bright red when stderr color is on; the tag/sub keep their palette colors. ANSI
  already present in the message is stripped so it cannot hide the error. Lines already carrying
  a structured pack-log action (`[Pack] [ERROR] ...`, `[Mod x/N] [CONFLICT] ...`) keep their
  existing markers and colors.
- Warning lines (`console.warn` inside a scoped command, always stderr) become
  `[Tag] [WARNING] rest` or `[Tag] [Sub] [WARNING] rest`; a `Warning:` / `WARNING:` line written
  through `console.error` renders the same way instead of `[ERROR]`. `[WARNING]` and `rest` are
  bold yellow (`1;33`) when stderr color is on; the redundant `Warning: ` / `WARNING: ` prefix is
  dropped (the marker states it), ANSI is stripped, and the tag/sub keep their palette colors.
  Pre-tagged error lines (`[Tag] [Sub] Warning: ...`) get `[WARNING]` after their tags too.
  Inside a Pack scope `console.warn` keeps the structured `[Pack] [WARN] rest` fallback.
- `imc pack` / repack keep the richer `pack_log.ts` layout: `[Pack] [ACTION] text`,
  `[Mod  x/N] [ACTION] text` and width-matched indented continuation lines.
- Other console lines written inside a pack flow (not already pack-log-shaped) become
  `[Pack] [INFO|WARN|ERROR] text` (`WARN` for console.warn, `[Pack] [ERROR]` for console.error);
  top-level `imc pack` parse/usage errors become `[Pack] [ERROR] rest` (e.g.
  `[Pack] [ERROR] Unknown flag: --bogus`).
- `imc convert` keeps `base:` / `diff:` / `output:` / `auto:` / `asset pass:` / `warning:` labels
  in `rest` (`[Convert] diff: forward ...`); its stderr lines render as `[Convert] [ERROR] ...`.
- `imc convert --verify` uses the composite scope `[Convert] [Verify] ...` for every human line
  (notes, target rows, summary and errors: `[Convert] [Verify] [ERROR] ...`). There is no
  standalone `[Verify]` tag.
- `imc setup <target>` and `imc setup all` use `[Setup] [<subcommand>] ...` (e.g.
  `[Setup] [repak] ...`, `[Setup] [registry.json] ...`, `[Setup] [specs] ...`); `setup all` logs
  each step as `[Setup] [<step>] ...` and the closing/fingerprint lines as `[Setup] [all] ...`.
  Errors inside a step/subcommand are `[Setup] [<sub>] [ERROR] rest`; warnings are
  `[Setup] [<sub>] [WARNING] rest` (e.g. UE4SS kept-settings / ModsFolderPath warnings). Historical
  `Setup repos sources:` / `Setup repo registries:` become `[Setup] [repos] sources:` /
  `[Setup] [repos] repo registries:`; `Setup <step> failed:` becomes `[Setup] [<step>] failed: ...`.
  Setup info-only blocks (`setup autocomplete` / `wiki` / `nxm-handler` / `rclone` / `duckcli` /
  `opencode` / `uassetapi` inside `setup all`, direct `setup ue4ss` status, `setup all` engine
  fingerprint) print through `logInfoLines`: each non-empty line is `[Setup] [<sub>] rest` with
  the message bold cyan (`1;36`), the first non-empty line gets `ℹ️` after the tags, blank lines
  stay blank and the historical `Setup <x>:` prefix is stripped. Outside a command scope (unit
  tests calling the step modules directly) or under `--json` the raw legacy lines are unchanged.
- `imc mods download <names>` uses `[Download]` plus a per-mod counter on every line of that
  item's download block and deploy prompt: `[Download] [Mod  i/N] ...` (padded to the width of
  `N`, e.g. `[Mod 1/2]`, `[Mod  1/12]`); per-item failures are `[Download] [Mod  i/N] [ERROR] ...`;
  the final summary keeps `[Download] Downloaded mods: ...`. A forwarded-only line carries the
  same item counter. `modCounter(i, total)` in `cmd_log.ts` formats the padded label.
- `imc mods update <names>` and the download pass of `imc mods update all` use the same per-mod
  counter with the `[Update]` tag: `[Update] [Mod  i/N] ...` (cyan sub-marker, magenta tag). For
  named update `N` is the number of operand names and every line of that item (`installed
  version`, download block, `repo version`) carries the counter; for `update all` `N` is the
  number of update candidates actually being downloaded (buffered download lines are flushed
  under the candidate's scope, per-item failures are `[Update] [Mod  i/N] [ERROR] ...`). The
  silent compare pass, the `no candidates` message and the closing
  `[Update] N checked, ...` summary stay counter-free.
- The active scope tag always wins over a mapped historical prefix (e.g. `convert:` lines inside
  `convert --verify` become `[Convert] [Verify]`, `Setup:` inside `setup all` becomes
  `[Setup] [<step>]` while a step runs and `[Setup] [all]` outside it).

## Eligible commands

| surface | marker(s) | scope site |
| --- | --- | --- |
| repack/merge (`imc <mods…>`, `--modlist`, `--deploy`), `imc pack` | `[Pack]` / `[Mod  x/N]` (+ `[Pack] [INFO\|WARN\|ERROR]` fallback) | `pack_log.ts`; `withCmdScope('Pack', ...)` in `commands/repack.ts` and `commands/pack.ts`; raw tag from `main.ts` |
| `imc deploy` | `[Deploy]` | `withCmdScope('Deploy', ...)` in `commands/deploy.ts` (`runDeployCommand`, `runDeployCliCommand`) |
| `imc mods extract <names>` | `[Extract]` | `withCmdScope('Extract', ...)` in `commands/mods_extract.ts` (no-name listing stays untagged) |
| `imc mods download <names>` | `[Download]` + `[Mod  i/N]` per item | `withCmdScope({ tag: 'Download' }, ...)` in `commands/mods_download.ts`; `downloads.ts` passes `itemScope` to `core/name_batch.ts` (no-name listing stays untagged) |
| `imc mods update all` / `imc mods update <names>` | `[Update]` + `[Mod  i/N]` per downloaded item | `withCmdScope('Update', ...)` in `commands/mods_update.ts` (`all`, per-candidate `withCmdScope({ tag: 'Update', sub: modCounter(i, total) }, ...)` around the buffered flush) and `commands/mods_list.ts` (named, `itemScope` on `name_batch`); bare compare stays untagged |
| `imc convert` / `imc convert --verify` | `[Convert]` / `[Convert] [Verify]` | `withCmdScope({ tag: 'Convert', sub: 'Verify' }, ...)` in `commands/convert.ts` when `--verify` is set (outer and inner verify scope), else `withCmdScope('Convert', ...)` |
| `imc setup <target>` / `imc setup all` | `[Setup] [<subcommand>]` (incl. `all`) + per-step `[Setup] [<step>]` | `withCmdScope({ tag: 'Setup', sub: args.setupTarget }, ...)` in `commands/setup.ts`; `repak --check` and each step run in `withCmdScope({ tag: 'Setup', sub: <step> }, ...)` |

Not eligible (deliberately untagged): `imc unpack`, `mods meta all`, listing/search/table
commands, bare `imc mods update` compare table, `setup autocomplete --show` (pure stdout script),
`start`, `help` and self-update (`imc update`).

## Tag palette

| marker | SGR | ANSI 16 |
| --- | --- | --- |
| `[Pack]`, `[Convert]` | `1;34` | bold blue |
| `[Deploy]`, `[Setup]` | `1;32` | bold green |
| `[Extract]`, `[Setup] [<subcommand>]` (incl. `[all]`) | `1;33` | bold yellow |
| `[Download]`, `[Download]`/`[Update]` `[Mod  i/N]`, `[Convert] [Verify]` (`[Verify]` sub-marker) | `1;36` | bold cyan |
| `[Update]` | `1;35` | bold magenta |
| `[ERROR]` + error message | `1;31` | bold bright red |
| `[WARNING]` + warning message | `1;33` | bold yellow |
| info-only block message (incl. `ℹ️` prefix) | `1;36` | bold cyan |
| unknown tag / sub-marker | none | plain |

The tag/sub-marker text, the `[ERROR]` marker/message, the `[WARNING]` marker/message and the
message text of an info-only block are painted; the rest of a non-error/non-info line keeps its
own colors (pack_log colors, progress-notice colors, etc.). Stripping ANSI reproduces the plain
line byte for byte.

## Command boundary scope

`app/core/cmd_log.ts` owns the helpers (`cmdTag`, `cmdLine`, `cmdWith`, `cmdMarkLines`,
`cmdPaint`, `cmdStrip`, `cmdFormat`, `cmdLog`, `cmdColorOn`, `cmdErrorTag`, `cmdErrorLine`,
`cmdErrorFormat`, `cmdWarningTag`, `cmdWarningLine`, `cmdWarningFormat`, `cmdInfoLine`,
`logInfoLines`, `INFO_EMOJI`, `packScopedLine`, `stripAnsi`) and `withCmdScope(scope, fn)`, where
`scope` is `string | CmdScope` (`{ tag: string; sub?: string }`):

- While a scope is active the console `log` / `info` / `warn` / `error` methods are patched once
  (the outermost scope installs the patch and `finally` restores it; nesting overrides the active
  scope and restores the outer one). Each written line is normalized to one marker: already
  tagged lines pass through (painted once), the historical prefixes (`Deploy:`, `Download:`,
  `Update:`, `Update all:`, `Extract:`, `convert ...:`, `convert verify:`, `Setup ...:`,
  `Setup all:`) are mapped at the write to the active `{ tag, sub }`, and untagged lines get the
  active marker.
- A `console.error` line instead renders `[Tag] [sub] [ERROR] rest` in bold bright red using the
  active scope (so errors inside `convert --verify` are `[Convert] [Verify] [ERROR] ...`, inside
  a setup step `[Setup] [<step>] [ERROR] ...`, inside a download item
  `[Download] [Mod  i/N] [ERROR] ...`, inside an update item `[Update] [Mod  i/N] [ERROR] ...`).
  Already-tagged error lines get `[ERROR]` added unless
  they carry a structured pack-log action marker, which passes through unchanged. A `console.warn`
  line (or a `Warning:` / `WARNING:` line on the `console.error` stream) renders
  `[Tag] [WARNING] rest` in bold yellow on the stderr gate instead, with the `Warning: ` prefix
  dropped; `cmdLog(scope, text, 'warn')` uses `cmdWarningFormat`.
- In a Pack scope, indented `[ACTION]` continuation lines pass through painted, and fallback
  lines become `[Pack] [INFO|WARN|ERROR] rest` (`WARN` for console.warn; console.error becomes
  `[Pack] [ERROR] rest`).
- `core/name_batch.ts` accepts an optional `itemScope(i, total)` so a per-item drain can wrap
  `flushBuffered` + `onOutcome` in a nested `withCmdScope`; `downloads.ts` uses it for
  `[Download] [Mod  i/N]` (temporary install prompt included, summary outside the item scope) and
  `mods_list.ts::runNamedModsUpdate` for `[Update] [Mod  i/N]`. `mods_update.ts` wraps each
  candidate's `flushBuffered(o.logs)` in the same way for `update all` downloads.
- The live two-row download progress block is written directly to stderr by
  `core/cli_output.ts` (`liveDownloadProgress`), outside the scope console patch, so its transient
  rows stay unprefixed (`Downloading "Alpha Mod"` / bar) and are erased with `progressClear()`
  before the buffered `[Tag] [Mod  i/N] ...` lines are flushed; it remains interactive-TTY only
  and silent under `--json`/`--no-progress`.
- The outermost scope records `lastCmdScope()`; `main.ts` calls `noteCmdTag(rawArgvRootTag(argv))`
  before parsing and `noteCmdTag(eligibleRootTag(args))` after, so parser-rejected flags (e.g.
  `imc pack --bogus` -> `[Pack] [ERROR] Unknown flag: --bogus`, `imc setup bogus` ->
  `[Setup] [bogus] [ERROR] ...` when resolvable) and top-level `ExpectedError` / `Ue4ssError`
  lines carry the command marker via `cmdErrorFormat(lastCmdScope(), message)`.
- Colors go through the per-stream gate: `cmdColorOn('stdout')` checks `process.stdout`,
  `cmdColorOn('stderr')` checks `process.stderr` (`isColorEnabled({ stream })`); `--json` turns
  both off. So a piped stdout with a TTY stderr (or vice versa) colors only the TTY stream.
- Under `--json` (`JSON_MODE`) `withCmdScope` installs no patch and runs the body untouched, so
  `--json` human stderr keeps its legacy module text (`Deploy: ...`, `Setup <step>: ...`,
  `convert base: ...`) unmarked. Other wiki pages that quote those prefixed module strings
  describe that raw `--json` stderr form; in human mode they render as `[Tag] ...` or
  `[Tag] [sub] ...` (and `[Tag] [sub] [ERROR] ...` on stderr).

## Tests and record

- Unit battery: `tests/test_cmd_log.mjs` (172 checks: per-stream gate, palette incl. sub-marker
  colors, helpers, `modCounter`, composite scopes/markers incl. `[Update] [Mod  i/N]`, streams,
  prefix mapping to active scope, Pack fallback, nesting/restore/throw, `noteCmdTag`/`lastCmdScope`,
  colored output, error rendering `[Tag] [ERROR]` / `[Tag] [sub] [ERROR]` bright red incl.
  pack-log pass-through and multi-line/empty cases, warning rendering `[Tag] [WARNING]` /
  `[Tag] [sub] [WARNING]` bold yellow from `console.warn` + `Warning:`/`WARNING:` error-stream
  lines with prefix dropped (Pack `[WARN]` preserved), `logInfoLines`/`cmdInfoLine` info blocks
  (first-line `ℹ️`, bold cyan message, blank lines, legacy prefix strip, raw outside scope/JSON),
  JSON no-op).
- Pinned probes updated for the markers: `test_name_batch`, `test_nxm_forward`,
  `probe_mods_update_all`, `probe_setup_mergeoptions`, `probe_setup_7zip`,
  `probe_repo_registries`, `probe_data_direct`, `probe_setup_ue4ss` (101: info `ℹ️` status + yellow
  `[WARNING]` UE4SS warnings), `probe_deploy` (text-mode
  finish lines; its `--json` vectors keep the raw `Deploy:` text), `probe_convert_depot_e2e`,
  `probe_convert_pak_exmod`, `probe_url_operand`, `ue4/probe_convert_e2e`, and golden entries
  V14/V15/V17/V18/V23/V25 in `tests/golden/probe_command_golden.json`.
  `probe_ue4ss_pack_e2e` runs deploy vectors with `--json` and therefore still pins the raw
  `Deploy:` stderr lines.
- `COMPARE.md` at the repo root holds the color-preserved before/after terminal captures for every
  approved command (HTML tables with side-by-side code blocks, captured with `FORCE_COLOR=1`).
- Live progress under markers was verified in a real PTY (120 cols): the two-row
  `Downloading "Alpha Mod"` bar redraws in place, clears on `progressClear()`, and the flushed
  `[Download] [Mod 1/1] ...` / `[Update] [Mod 1/1] ...` lines print cleanly above the prompt
  with colors; piped/`--no-progress`/`--json` runs never show the block.
