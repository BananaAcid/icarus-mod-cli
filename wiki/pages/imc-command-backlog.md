---
type: archive
area: commands
updated: 2026-12-02
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.1.109
---

# Command output and automation ergonomics (completed)

Completed design record for the command surface (moved from `app/TODO_COMMAND_OPTIMIZATION.md`, 2026-12-02). **No further entries** — the backlog is done. Reference: `app/COMMANDS.README.md`, `app/EXAMPLES.README.md`, `app/AUTOMATION.README.md`; shipped detail is the 0.1.109 changelog entry.

> [!warning] Superseded
> The NDJSON streaming shapes described below (v0.1.109, and the 0.2.212 setup NDJSON) were replaced
> in 0.2.217 by the streamed one-document layout, completed in 0.2.219 for every command in
> [imc-json-layout](imc-json-layout.md): all multi-item commands (including `mods download/extract/
> update <names>`, bare/`all` update, `deploy`, `convert`/`--verify`, pack/repack, `setup <target>`,
> listings/search) stream one valid JSON document with a domain list (`mods`/`deployed`/`targets`/
> `steps`), closing `ok`/`error` and a nested `summary` object on its own line; summary-only info
> commands nest totals under `summary`.

## What already works

- **Exit codes carry the control flow.** `0/1/2/3` separates success, total failure, partial batches
  and setup/pack failures. The pack flow never deploys after a failure (`3`), and duplicate inputs /
  merge clashes also use `3`.
- **Errors are usable.** Expected user errors are message-only on stderr; unexpected errors keep
  `Main error:` plus a stack.
- **Read-side JSON is solid.** `config`, `repos`, `data`, `game updates`, `update`, the `mods`
  listings, `mods meta`, `mods update`, `convert` and `--verify` all emit JSON.
- **Search already streams.** `imc mods "<term>" --json` prints the header first, then one record
  per match, then the closing `], "total": N}`. The local download/extract listings use the same
  streamed-array shape.

- bare `imc mods update` is informational and **always exits `0`** — read `summary.updates`;
- warnings/conflicts also go to stderr, so **stderr is not a failure signal**.

## T1 — `--json` on every command (v0.1.109)

Every command accepts `--json` and emits a documented document; the human default is unchanged.

| surface | document |
| --- | --- |
| `week` | `{"week": "260"}` (string, matching config/data; the human form stays a bare number) |
| pack / merge | `{ok, pak, deployed, week, mods[], warnings[]}` |
| `mods extract <names>` | NDJSON per name, then `{ok, extracted: [{name, dir}], failed: [{name, error}], total}` |
| `mods update <names>` | NDJSON per name, then `{ok, updated, failed, total}` |
| `mods download <names>` | NDJSON per name, then the classic document with `ok` |
| `unpack` | `{ok, outDir, target}` (+ `error` on failure) |
| `setup` | `{ok, target, steps: [{name, ok}], warnings[]}` |
| `--deploy` | not a command: its result is the pack/merge document's `deployed` field |

`--json` is never silently ignored. A surface that cannot emit a document rejects the flag with a
usage error (exit `1`) instead of accepting and printing prose — the house rule "refuse instead of
silently ignore".

## T2 — stream multi-item results

Commands that produce many items, where each item takes real time, print each result as it is known
instead of buffering a final document. `mods` search/list already does this.

| command | per-item work | status |
| --- | --- | --- |
| `mods` list/search | fetch each repo's modinfo | streams a single JSON array (documented exception) |
| `mods download <names>` | network per name | **NDJSON** per name + summary (v0.1.109) |
| `mods extract <names>` | unpack per name | **NDJSON** per name + summary (v0.1.109) |
| `mods update all` | network per update | single document (pinned probes); TTY progress line |
| `mods update <names>` | network per name | **NDJSON** per name + summary (v0.1.109) |
| `mods meta all` | sidecar per mod | single document (pinned probes); TTY progress line |
| `convert` | table/asset diff per target | single report document (pinned probes); TTY progress line |
| `convert --verify` | re-apply per patch | single report document (pinned probes) |
| pack / merge | merge per input, then build the pak | one final document; human lines -> stderr (v0.1.109) |
| `setup all` | download/extract per step | `{steps:[{name,ok}]}` (v0.1.109) |
| `data --fresh`, `repos --fresh` | small/fast | final only (fine as-is) |
| `game updates` | two apps | final only (fine as-is) |

**Line format.** New streaming surfaces use **NDJSON**: one complete JSON object per line, then a
final summary line, so a fatal mid-stream error leaves every earlier line valid. The search/list
surfaces keep their single streamed JSON array as a documented exception; the pinned single-document
surfaces (`mods update all`, `mods meta`, `convert`, `--verify`) stay one document because the probes
parse the whole stdout.

## T3 — errors must not corrupt `--json`

- With `--json`, **stdout is machine-only**. Progress, warnings, `ExpectedError` one-liners and
  `Main error:` stacks all go to stderr.
- `flushBuffered` routes `stream:'log'` lines to stderr when `--json` is set (fixed in v0.1.109:
  `mods download <names>` and the other pooled flows are pure).
- A fatal error after streaming has begun must not invalidate what was already emitted:
  - NDJSON: the stream ends with the final summary (`ok:false`); the top-level catch emits
    `{ok:false,error}` only when nothing reached stdout yet;
  - streamed array: a mid-stream fatal error may truncate the array — consumers trust the exit code.
- Warnings stay stderr and never become stdout lines.
- Exit codes do not change (`0/1/2/3`).

## T4 — live progress line in an interactive TTY (v0.1.109)

`progressTick`/`progressClear`/`progressDone` in `main.ts`:

- Gated on `process.stderr.isTTY`; a throttled (`~10 Hz`, plus the final tick) status line uses
  `\r` and space-padding (no ANSI, so `NO_COLOR` and legacy consoles are safe).
- stdout is untouched, so `--json` stays pure and pipes stay clean; non-TTY runs print nothing.
- One writer (the drain loop) clears the line before real stderr output and on error/exit.
- `--no-progress` and `IMC_NO_PROGRESS=1` disable it.

## T5 — `--json` for setup (v0.1.109)

Setup is mostly install/one-time work, not the weekly loop:

- **Needed by a weekly repack script:** `setup data` (after a game update), optionally
  `setup repos` / `setup mods` to refresh metadata.
- **One-time/bootstrap:** `setup 7zip`, `setup repak`, `setup unrealpak`, `setup specs`,
  `setup registry.json`, `setup migrate`, `setup mergeoptions`.

**Decision:** every setup target accepts `--json` and emits
`{ok, target, steps: [{name, ok}], warnings[]}` via console/exit patching, so one implementation
covers `setup all` and every single step. `steps` lists only the steps that actually ran. The exit
code stays `0/3`.

> [!warning] Superseded (0.2.212)
> `imc setup <target> --json` (every target incl. `setup all`) now streams NDJSON: one
> `{"name":"<step>","ok":<bool>}` line per finished step, then one final summary
> `{...targetFields, ok, target, steps, warnings, engine?, error?}`. `error` is present iff
> `ok === false`; a failure or thrown error closes the stream with `error` before its non-zero exit.
> The single-document shape below describes 0.1.109. See
> [testing](imc-testing.md#automation-contract-01109) and the 0.2.212 changelog entry.

## `--json` coverage (v0.1.109)

| command | JSON | pure stdout | notes |
| --- | --- | --- | --- |
| `config` | yes | yes | raw values + resolved `paths` block |
| `week` | yes | yes | `{"week":"260"}`; human form stays a bare integer |
| `status` | yes | yes | repack/deploy verdict, newest extracted/pak/deployed |
| `repos` | yes | yes | `repos[]`, `total` |
| `data` | yes | yes | `week`, `update.check`, `data[]` |
| `game updates` | yes | yes | `apps[]` with `check`/`action` |
| `update` | yes | yes | `current`, `releases[]` |
| `mods` (list/search) | yes | yes | streamed array; `search`, `mods[]`, `total` |
| `mods download` (listing) | yes | yes | streamed array; local store listing |
| `mods download <names>` | yes | yes | NDJSON per name + final document |
| `mods extract` (listing) | yes | yes | streamed array; local store listing |
| `mods extract <names>` | yes | yes | NDJSON per name + final document |
| `mods meta` | yes | yes | `written/present/failed/records`; final document |
| `mods update` (bare) | yes | yes | `summary.updates`; `--simple` filters `mods[]` |
| `mods update all` | yes | yes | `updateAll.updatedMods/failedMods`; final document |
| `mods update <names>` | yes | yes | NDJSON per name + final document |
| `unpack` | yes | yes | `{ok, outDir, target}` |
| `setup` | yes | yes | `{ok, target, steps[], warnings[]}` |
| `convert` | yes | yes | report + final `--json` document |
| pack / merge | yes | yes | `{ok, pak, deployed, week, mods[], warnings[]}` |
| `--deploy` | — | — | reported inside the pack/merge document as `deployed` |

> [!warning] Superseded (0.1.115)
> `imc config --json` no longer has a `paths` block. The table above describes 0.1.109; current
> output puts the resolved `gameMods` and `permissiblePath` keys top-level and leaves the other
> directories as relative config values. See [config store](imc-config-store.md#imc-config).

## Status — completed

- **Per-item streaming for the pinned surfaces** (`mods update all`, `mods meta all`, `convert`,
  `--verify`, pack/merge) is a deliberate non-goal: their probes parse the whole stdout, so a shape
  change needs a probe rewrite first. TTY progress covers the wait.
- The backlog is closed. Do not add new gaps here; a new command-output task starts a new record.

## Shipped history

The retired workarounds and the v0.1.109 shipping order are in
[command ergonomics history](imc-command-backlog-history.md); that page is evidence, not a backlog.
