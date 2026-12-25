---
type: entity
area: help
updated: 2026-12-19
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.2.236
---

# `imc help` / `imc ai` — AI help session

`imc help` (alias `imc ai`) starts an interactive, path-aware **AI help session**. It is **not** the
CLI help: `imc --help` / `-h` / `-?` prints the one-screen command reference. Shipped in 0.1.112.

## What it is

| surface | name | behavior |
| --- | --- | --- |
| `imc --help`, `-h`, `-?` | **CLI help** | prints the human usage screen and exits; with a `<command\|--option>` topic prints only that help block (see [overview](imc-overview.md#command-surface)) |
| `imc help` | **AI help session** | writes a prompt, pauses, `e` launches an AI |
| `imc ai` | **AI help session** (alias) | identical to `imc help` |
| `imc help "<question>"` | **AI help session** with a question | the question is answered first (no START menu) |
| `imc help --prompts` | **Prompt catalog** | prints every prompt's purpose/placeholders/text + loaded override files; no session |
| `imc setup opencode` | **OpenCode info/instructions** | reports the external OpenCode CLI and the local internal install in `config.opencode_dir` (each once, with version, the one `imc` uses marked ` - in use.`), any other AI harness only when no OpenCode exists, then the short `Then set it up:` steps when an install exists or the full install/setup instructions when none does; never installs |
| `imc setup opencode now [--force] [--latest]` | **Internal OpenCode install** | downloads the pinned release (or the latest stable release with `--latest`) into `opencode_dir`, writes the DeepSeek config, verifies `-v`, proves that local config is discovered (`debug config --standalone` lists the config document + DeepSeek model), then runs a headless functional check (`run --standalone <prompt>`, no `--model` override) |
| `imc setup rclone [now]` | **rclone info/install** | info mode reports whether rclone is installed (on `PATH` or in `config.rclone_dir`) and prints why/how to install it (never downloads); `now` downloads the pinned rclone `v1.76.1` release into `config.rclone_dir` (`rclone(.exe)`), verifies `rclone version` against the pin, and reuses a matching cached copy - `imc deploy` then resolves the PATH copy first and this cached copy second |
| `imc setup wiki [--force]` | **Local wiki download** | downloads the repo `wiki/` tree from GitHub into `<app_temp_dir>/wiki` (the `repakDir()` placement rule, no config key), so `imc help` resolves the wiki locally first; inside `setup all` the step is info-only and never touches the network |

- It reuses the [`--edit` pause engine](imc-pack-flow.md#--edit-pause): `prompt.<id>` +
  `prompt_data.json.<id>` in `edits_dir`, `continue.<id>` / `cancel.<id>` signals, and a keypress
  pause. The launched AI runs with `cwd = process.cwd()`, so it can inspect the mod the user is
  sitting in; every resolved path is embedded in the prompt so it never has to guess.
- Terminology is binding: "AI help session" in prose, `helpSession` / `runHelpSessionCommand` in
  code. Do not use "help" for the session where it could be confused with `showUsage()`.
- `help` and `ai` are reserved command heads. A mod literally named `help`/`ai` needs a path or
  archive path (`./help`, `C:\...\help.EXMODZ`), as with the other keyword commands.

## Contract and flags

| input | behavior |
| --- | --- |
| `imc help` | interactive AI help session (prompt + pause) |
| `imc ai` | exact alias of `imc help` |
| `<question>` | optional free text after the keyword (quote it); every bare word is joined and answered first |
| `--no-wait` | write the prompt/session files, print their paths, exit `0`; no pause, signals or AI |
| `--json` | implies `--no-wait`; emit one session document on stdout, exit `0`; no editing/launch |
| `--prompts` | print the prompt catalog (key, purpose, placeholders, text + loaded sources), exit `0`; no session files, no pause, no AI |
| `--editid <12hex>` | enforce the session id (tests/watchers); valid **without** `--edit` here |
| `--config <file>` | global config overlay (tests/sandboxes) |
| `--no-progress` | accepted, no effect |
| pack/convert/setup/mods flags, `--modlist`/`-` | rejected, never silently ignored |

Allowed set: `--config/-c`, `--no-progress`, `--editid`, `--no-wait`, `--json/-j`, `--prompts`, plus
the global `-h/--help/-?` and `-v/--version` handled earlier. `--no-wait` on any other command is an
error. `--prompts` never opens a session, so `--no-wait`, `--editid` and a question are rejected with
it. A `-`/`--modlist` operand stays a repack input source and is rejected here.

- Exit codes: wait-mode continue (any key) `0`; cancel `1` (`Help cancelled.`); no-AI menu `3` `0`;
  `--no-wait` / `--json` success `0`; prompt-build failure `1`.
- The prompt is written **before** the no-AI menu, so choosing `3` still leaves the session files.
- v1 keeps the normal game-content prerequisite (`discoverConfig()` gate); help cannot run before
  setup. See the follow-ups below.

## Session files

- `edits_dir\prompt.<id>` — full help prompt; `edits_dir\prompt_data.json.<id>` — machine-readable
  session data; `continue.<id>` / `cancel.<id>` — signals (wait mode only).
- `--editid` enforces the 12-hex id and never regenerates it. A pre-created `prompt.<id>` is
  **reused** (its text is kept) while the data file is refreshed with the current run's context.
- Stale `continue`/`cancel` files are not cleared — the caller owns them (same as `--edit`).

## No-AI flow

Detection uses the `config.harnesses` list (`{name?, detect?, cmd}`, plus an optional prepended
`IMC_HARNESS_CMD` entry) through `findInstalledHarnessTools()`: `detect: true` = installed without a
check, `detect: false` = ignored, a `detect` command string runs through the shell (exit `0` =
installed), absent = default `<first cmd token> -v`; unresolved `<fix:opencode>` entries stay
uninstalled. OpenCode resolves through `app/core/opencode_cli.ts`: the internal instance in
`config.opencode_dir` (`opencode.exe` on Windows, `opencode` elsewhere; exists only) first, then
the Windows desktop bundle `%LOCALAPPDATA%\Programs\ai.opencode.desktop\resources\opencode-cli.exe`
(exists only), then `opencode-cli` on PATH, then legacy `opencode` on PATH /
`~/.bun/bin/opencode(.exe)` verified with `-v` + semver; a desktop app folder without its CLI warns
once and never falls through to the GUI `opencode` shim. Launching the internal binary forces
`--standalone` (unless the template already has `--standalone` or `--server`) and injects
`OPENCODE_CONFIG_DIR=<opencode_dir>/config`, so its local preconfigured model and permissions apply
to a private server instead of OpenCode's shared background service; global config discovery is
never required or modified. Only installed entries (their `detect` path) are used, in config order.

- **TTY, wait mode**: print the OpenCode instructions and loop a `1` open URL / `2` repeat / `3` exit
  menu until the user exits or a harness appears. `1` prints the URL and opens it with the platform
  opener; `2` only reprints; `3` exits `0`. Restore raw mode afterwards.
- **Non-TTY**: print the instruction block once, then continue to the normal signal-file pause, so
  `--editid` + `continue`/`cancel` tests stay deterministic.
- **`--no-wait` / `--json`**: skip detection and the menu entirely; only write the files/document.
- **The help session never installs OpenCode or any other AI harness** — there is no installer
  callback in the no-AI flow; the only installer is the explicit `imc setup opencode now` command.

`imc setup opencode` (without `now`) is the canonical info-only command. Its status block reports
each OpenCode install found, once: the external CLI path plus its version when `-v` reports one
(`OpenCode is installed at <path> (version <x>).`; the external probe skips the internal rung so an
internal install never hides it), and whether a local internal install exists in
`config.opencode_dir` (`Local internal OpenCode is installed at <exe> (version <x>).` or
`Local internal OpenCode is not installed (expected at <exe>).`). The install `imc` actually uses
(the internal copy wins over an external CLI, same order as the resolution above) is marked
` - in use.`; the same path is never printed twice. When neither install exists the block prints
`OpenCode is not installed.` or the other configured AI harnesses. With either install present,
the full `OpenCode (free AI harness):` instruction block is hidden and only the short
`Then set it up:` steps are printed: 1. choose a free model with `/models`; 2. select your own
provider with `/connect`; 3. use it with IMC via `imc help` and `e`. When none exists the full
instructions appear, including the exact line `to install now locally, use imc setup opencode now`,
the `managed` pinned install and `latest` hints, the npm/bun install commands, the docs URL and
free-model guidance. It always exits `0`, never edits config, never writes files (except the setup
`--json` streamed `steps` document on stdout: `{"steps":[` + `{"ok":true,"error":null,"name":"opencode"}`
row + closing `ok`/`error` and a nested `summary` (target extras, `target`, `warnings`); human text goes to stderr). A direct call always prints the
status block and then either the short setup steps (install found) or the full instructions (none).
`setup all` runs it last: the short status (both installs when present, ` - in use.` on the one
`imc` uses) when OpenCode, another harness or a local internal install is present, and the full
instructions otherwise; it never runs `now`.

`imc setup opencode now [--force] [--latest]` installs a pinned internal OpenCode (`v2.5.1`) into
`config.opencode_dir` (default `<app_temp_dir>\opencode`; `tempDirFromConfig` rule): downloads the
release asset for the current OS/arch (`opencode-windows-x64.zip`, `-windows-arm64.zip`,
`-linux-x64.tar.gz`, `-linux-arm64.tar.gz`, `-darwin-x64.zip`, `-darwin-arm64.zip`; ia32 and
`linux-arm` fail exit `3`), unpacks `<opencode_dir>/opencode.exe` (Windows) or
`<opencode_dir>/opencode`, and writes `<opencode_dir>/config/opencode.jsonc` (`$schema`, model
`opencode/deepseek-v4.1-flash-free`, `update: "disable"`, deny-read permissions for `.env*` and
`*.key`). It verifies `-v`, resets the cached CLI resolution, proves that this local config is
actually discovered (`debug config --standalone` must emit JSON naming the internal config document
with model `opencode/deepseek-v4.1-flash-free` under `OPENCODE_CONFIG_DIR`; a mismatch fails exit `3`
without running the functional check), then runs the headless functional check
`run --standalone "answer in short, if you are ready for prompt input"` (no `--model` override, so
the preconfigured config must supply the model) with `OPENCODE_CONFIG_DIR` set to the internal config
folder and stdin ignored (OpenCode `run` hangs on a piped stdin, so the shared `spawnTool` takes
`stdin: 'ignore'`). The internal binary is launched with `--standalone` too (forced unless the
template already has `--standalone` or `--server`), so the local config never depends on a global
OpenCode config. An existing usable binary is reused and reconfigured/checked unless `--force`. `--latest` ignores the pin and resolves the newest
stable release from GitHub (`/repos/anomalyco/opencode/releases/latest`, same OS/arch asset map);
the existing binary is reused only when its `-v` version matches the latest tag (otherwise it is
updated), lookup failure exits `3` without downloading, and `--force --latest` re-downloads the
latest release. Failure exits `3`; `--json` streams the setup `steps` document (step row then
closing summary, `error` abort triplet on failure). `now` is valid only for `setup opencode`; `--latest` only with `setup opencode now`;
other operands and `--force`/`--latest` without `now` are refused exit `1`.

`imc setup rclone` (without `now`) is the info-only form: it reports the resolved install (`rclone is
installed at <path>` or not installed, checking `PATH` first, then `<rclone_dir>/rclone(.exe)`) and
prints why to install it plus the install commands; it never downloads and always exits `0`.
`imc setup rclone now` installs the pinned rclone `v1.76.1` release for the current OS/arch
(`https://downloads.rclone.org/v1.76.1/rclone-v1.76.1-<osarch>.zip`; wins x64/arm64/386, linux
x64/arm64/386, osx x64/arm64; linux-arm/darwin-ia32 fail exit `3`) into `config.rclone_dir`
(default `<app_temp_dir>\rclone`; `<rclone_dir>\rclone.exe` on Windows, `<rclone_dir>/rclone`
elsewhere): download (with the shared live progress block) -> extract -> move the binary into
`rclone_dir` -> verify `rclone version` matches the pin. A cached binary whose version already
matches is reused (no download); stale/unusable cached binaries are replaced. Download, unpack,
missing-binary, version-run or version-mismatch failures exit `3`; there is no `--force`/`--latest`
(`--force` and `--latest` are refused exit `1`, and `now` is valid only for `setup opencode` or
`setup rclone`). `imc deploy` resolves rclone as the PATH copy first, then the cached copy under
`rclone_dir`; `setup all` runs `setup rclone` info-only (never downloads).

## Documentation references

The prompt never inlines the docs; it points the AI at them **local-first**:

1. for the wiki doc first the downloaded `setup wiki` folder `<app_temp_dir>/wiki/index.md`, then
   the existing candidates: an absolute local path when the file exists in the app/config dir,
   then the running script's dir, then the installed package dir (first hit wins);
2. otherwise the GitHub raw URL (`HELP_DOC_URLS`), emitted even while the docs are unpublished so
   a later release makes it valid without a code change.

Five documents resolve this way: the four READMEs plus the wiki (`wiki/index.md` →
`https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/refs/heads/main/wiki/index.md`).
`HELP_DOC_URLS` / `HELP_DOC_FILES` in `commands/help.ts` are the one place to change the repo, ref
or filenames; `resolveHelpDocs({ wikiDir })` puts the `wikiDir` candidate ahead of app/script/
package dirs for the `wiki` key only. `FAQ.README.md` is read **first** and links the other three;
the wiki is the binding contract record (the FAQ is the user-facing guide). `prompt_data.json`
records `source: local | url | mixed` plus each doc's `path`/`url`, including `wiki`. When a ref is
already a GitHub URL, the prompt tells the AI to use that URL directly and not search the local
drive for a local copy.

## Setup wiki and local docs

`imc setup wiki [--force]` downloads the `BananaAcid/icarus-mod-cli` `main` `wiki/` tree into
`<app_temp_dir>/wiki` (hardcoded, same placement rule as `repakDir()`; no config key). It lists the
tree through GitHub's recursive git-tree API (`https://api.github.com/repos/BananaAcid/icarus-mod-cli/git/trees/main?recursive=1`),
rejects a truncated tree, unsafe relative paths and a missing `index.md`, then downloads every blob
from `https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/refs/heads/main/wiki/...`,
stripping the repo `wiki/` prefix so the local layout is `index.md` + `pages/*.md`.
`app/core/wiki_setup.ts` owns the pure URL/tree/path helpers (`wikiDirFor()`, `parseWikiTree()`,
`wikiRawUrl()`, `wikiLocalPath()`, `WIKI_INDEX_URL`); `app/commands/setup_wiki.ts` owns
`runSetupWiki()`.

- Direct call: an existing `<app_temp_dir>/wiki/index.md` is reused (prints how to refresh); `--force`
  downloads a fresh copy. Downloads land in `<app_temp_dir>/wiki.staging-<pid>`; only after every
  file (and `index.md`) arrived is the old folder renamed to `wiki.old-<pid>`, the staging folder
  renamed into place, and the backup dropped. A failure removes staging, restores the old folder if
  the install move failed, and never damages an existing wiki; exit `3` / `{ok:false}` on failure.
- `setup all` ends with this step as **info-only**: it prints whether `<app_temp_dir>/wiki` exists
  and tells the user to run `imc setup wiki [--force]`; it never downloads or touches the network
  and never fails the run (only the info-only `nxm-handler` report follows it).

> [!warning] Publishing follow-up
> The raw README URLs assume the files at the repo root on `main`; the wiki raw URL assumes `/wiki`
> is published. Checkouts that ship the files work offline; publishing both is a release task.
> `setup wiki` needs the `/wiki` tree published at `main` on GitHub.

## Icarus.log diagnosis (0.2.167)

The prompt always carries the resolved `Icarus.log` locations so the AI can diagnose a crash, a mod
that does not load, or two mods fighting over the same rows. `resolveIcarusLogs()`
(`commands/help.ts`) is pure and never reads the log body; `main.ts` supplies the install roots.

1. Each client/server install root from the configured content root and the `steamapps` appmanifests
   (`1149460` client, `2089300` server): `<installRoot>\Icarus\Saved\Logs\Icarus.log`.
2. The UE per-user default: `%LOCALAPPDATA%\Icarus\Saved\Logs\Icarus.log` (shared with a server
   started without `-UserDir=`); a duplicate path is deduped with the install rung winning.
3. Each location's newest three `Icarus-backup-*.log` siblings, newest first, with size/modified.

A dedicated server may move `Saved` with `-UserDir=`/`-saveddirsuffix=` or the log with
`-LOG=`/`-ABSLOG=`; when no file exists the prompt note tells the AI to ask for the exact path
instead of guessing. `detected` is `client`/`server`/`both`/`none`; `configuredKind` is the fallback
when no manifest root resolves (portable install).

## Prompt contents

Every prompt (pack `--edit`, convert `--edit`, and each `help.*`) is a template in the packaged
`prompts.json`; a `prompts.json` in a Config-Location is deep-merged over it key by key. The root
`info` map documents each template's purpose and placeholders; `imc help --prompts` prints that
catalog (and `--prompts --json` emits `{key, what, placeholders, text}` per prompt). The prompt
stays well under the Windows argv limit because the docs are referenced, never inlined; if it
grows, prefer `{prompt_file}` in `harnesses`. Sections:

- `CONTEXT` / `SCOPE` — this is the AI help session, not the CLI help; inspect first and don't change
  files until asked. In scope: using IMC (commands/flags/order, interpreting output, download →
  extract → pack/convert → deploy), debugging existing mods, creating/releasing mods. Out of scope:
  IMC troubleshooting (install/update, missing harness, OS/PATH, CLI bugs) → FAQ, `imc --help`,
  `imc update`, repo issues.
- `DOCUMENTATION` / `FIRST` — FAQ first, then command reference/automation/examples/wiki/repo; get
  the real surface from `imc --help` / `imc config --json`, `imc week --json`, `imc data`, `imc status`.
- `USER QUESTION` (`help.question`, optional) — the joined operand, answered first instead of the
  START menu; the other blocks still supply the resolved paths.
- `ICARUS LOG FILES` (`help.logs`/`help.logLine`/`help.logBackup`/`help.logNone`) — every resolved
  client/server/user-data log path with found state, size/time and the newest backups, plus the
  `-UserDir=`/`-LOG=` override note.
- `DIAGNOSING FROM Icarus.log` (`help.diagnose`) — what to look for and how to report: pak mounts,
  missing rows/properties, asset/engine errors, crash lines; correlate with `imc status`/`imc mods
  list`, isolate by repacking, quote the first error, never claim an unproven cause.
- `PROMPTS AND PLACEHOLDERS` — where the words come from: packaged `prompts.json`, the user-override
  merge, `{{placeholder}}` fill, the `--prompts` catalog, and which key is which (`pack.prompt` is
  the repack edit prompt, `convert.prompt` its convert counterpart, `help.prompt` this session).
- `RESOLVED PATHS` / `PAK TOOLS` / `CONFIG` — every machine path, repak vs UnrealPak preference and
  install state, config layers and the keys that matter.
- `ANALYZE` / `CREATE` / `RELEASE` — concrete workflows; `EXAMPLES` — Icarus-Mods repo/archive, IMM
  blank templates, the EXMOD spec; `WEEK AND BASE` — computed weeks, "never invent a week".
- `DEBUGGING A MOD WITH THE REPACK --edit PROMPT` (`help.debug`) — the handoff from answering
  questions to editing a mod: `imc <mod> --edit`, press `e`, edit the extracted folder + `.EXMOD`,
  write the summary into `continue.<id>`, then `imc <mod> --out <dir> --json` before deploying.
- `STEAM DEPOT` (`depot.block`) — the shared deeper-debug block (also in the pack/convert prompts)
  for a wrong/missing game base.
- `SAFETY` — never modify game files or the data cache, never install software, ask before
  destructive actions, never deploy after a failed pack, redact secrets/paths.
- `START` — use the **question tool** (not plain text) to ask the (a)-(d) next-step question
  (analyze/fix vs create/release vs "which command for this task" vs "debug with the repack
  `--edit` prompt") and wait for the answer. A `USER QUESTION` wins over this menu.

## Internals

Prompt-data / `--json` shape, implementation map, test inventory, decisions (D1–D18) and open
follow-ups: [AI help session internals](imc-help-session-internals.md).

## Source

Resolved from the retired `app/TODO_imc_help_command.md` design/handoff (implementation shipped in
0.1.112; later scope/release guidance and `pak_tool` in 0.1.113; the prompt catalog, wiki doc and
`--edit` debug handoff in 0.1.135; the optional question + `Icarus.log` diagnosis in 0.2.167; the
internal OpenCode install `setup opencode now` in 0.2.195; `--latest` and the availability/local/version
info output in 0.2.196; forced `--standalone` + local-config proof for the internal install/launch
and the START question-tool instruction in 0.2.199; `setup wiki [--force]` and local-first
`<app_temp_dir>/wiki/index.md` resolution in 0.2.201; `setup rclone now` cached upload-helper
install and PATH-first/cached deploy resolution in 0.3.238).
Release record:
2026-12 changelog (archive not published).

