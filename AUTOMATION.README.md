# imc — automation recipes (PowerShell + Bash)

How to drive `imc` from a script: detect that something changed, update the managed mods, include
own/custom mods, build one mergepack, deploy it, and run the whole loop on a schedule.

This file is the automation companion to [`EXAMPLES.README.md`](EXAMPLES.README.md); the
per-command reference (flags, values, defaults, JSON shapes) is
[`COMMANDS.README.md`](COMMANDS.README.md), and worked examples plus troubleshooting live in
`EXAMPLES.README.md`. For mod formats, the weekly loop and symptom-based troubleshooting see
[`FAQ.README.md`](FAQ.README.md). Command-gap findings and output/JSON design decisions live in the
wiki's [completed command-backlog record](wiki/pages/imc-command-backlog.md).

`imc` below means the installed executable (`imc.exe`). The helpers take a **single executable**
through the `IMC` environment variable, so set `IMC` when `imc` is not on `PATH`;
`IMC="bun imc.ts"` will not work because the helpers invoke it as one command. A source checkout
can point `IMC` at the dev launchers (`app\imc.ps1` in PowerShell, `app\imc.cmd` in `cmd.exe`).
A wrapper outside the app directory also shifts how a **relative** `app_temp_dir` resolves (the
helper anchors it to the executable's directory), so prefer an absolute `app_temp_dir` when
wrapping.

Contents:

- [1. The contract](#1-the-contract)
- [2. PowerShell](#2-powershell)
- [3. Bash](#3-bash)
- [4. Notes for both shells](#4-notes-for-both-shells)

## 1. The contract

The recipes below assume `imc` is on `PATH` and target this loop:

1. detect that something changed (mod update, extraction, game update, missing deploy);
2. update the managed mods;
3. include own/custom/manually downloaded mods;
4. build one mergepack;
5. deploy it;
6. run the whole thing on a schedule.

### 1.1 Exit codes and streams

**Exit codes** (the reliable control-flow signal):

| code | meaning |
| --- | --- |
| `0` | every requested name/step succeeded (including by-design "nothing to do") |
| `1` | every requested name failed; usage error; uncaught error; failed `unpack` |
| `2` | partial batch (some names succeeded, some failed) |
| `3` | setup or pack/merge failure — "never deploy after a failed pack" |

`imc mods update` (bare) is informational and **always exits 0** - read `summary.updates` from
`--json`. `imc mods update all` uses `0/1/2` for the downloads it performed and reports skipped
pins under `summary.pinned` / `summary.pinnedMods`. `imc mods pin` / `imc mods unpin` return
`{pins, summary:{total, file}}` (list). Pin: `{pins, summary:{total, action:"pin", file, added,
alreadyPinned, permanent}}`. Unpin: `{pins, removed, restored, notPinned, summary:{total,
action:"unpin", file}}` - `removed[]` holds the full former pin objects (same shape as `pins[]`
rows), `restored[]` each the former permanent pin object plus `files` (moved back from `_pinned/`),
`notPinned[]` the operands that were not pinned.

**NexusMods browser-assisted downloads** (`--nexusmods-allow-open` / `-n` on online
`mods download <mod> ...`, `mods update <mod> ...`/`all`/`*`, and repack/pack with inputs): without
the flag a free-account NexusMods download fails with an error naming the flag, no browser opens, the
item counts as failed
(JSON has no `skipped` key; the failure's `error` is the flag error), the rest of the run continues
and the exit code follows the normal `1` (all failed) / `2` (partial) rules. With the flag a
visible Chrome/Edge/Firefox window opens (never headless; dedicated profile under
`<app_temp_dir>/nexus_browser/<browser>/profile`), waits for the user to log in and click Vortex /
"Mod manager download", captures the nxm link in-process, closes the browser and downloads through
the API with the captured pair. Needs a NexusMods API key (checked before any browser opens);
Windows and Linux only (macOS unsupported). The click is interactive, so a non-interactive
scheduled run cannot answer it: omit the flag there and treat a needs-flag failure as a signal to
run the update once by hand with `--nexusmods-allow-open`. `--json` stays machine-only: per-name
success records may add `browserOpened: true` and `fileId`, `mods update all` adds `browserOpened`
and `browserOpenedMods` only when non-zero, and the stderr notices (`Opening NexusMods in
<Browser>: <url>` followed by a blank line, the expected-action block and another blank line, then
`<id>: captured nxm link for file <fid> (<fileName>) - closing <browser>, downloading`) never
carry the nxm `key`/`expires` or the API key. On an interactive TTY these info notices and the
expected-action block are colored with yellow (notices, heading, numbering), cyan key phrases and
plain body text - never red (only errors are red; notices use `process.stderr.write` because Bun
paints `console.error` red). `--debug`/`IMC_DEBUG` alone reports an ignored browser click as
`ignored browser link: <reason> - <link>` (secrets redacted to `***`). A non-`--json` download run
ends with a blank line then a green `Downloaded mods: <names>` on success or a red one when
anything failed / `(none)` (plain when piped or `NO_COLOR`). Browser choice: config
`nexusmods_browser` `auto` (default) / `chrome` / `edge` / `firefox`. `@file:<fid-or-glob>` /
`@type:<value>` selectors pick the Nexus file; `mods update all` re-resolves a remembered
`nexusFileGlob` then `nexusFileType` against the new version's current files (never a stale
`nexusFileId`).

`imc setup repak --check` uses `0` on a match and `3` when missing/mismatched; `imc setup ue4ss`
uses `0` for success/status/already absent, `1` for usage/download/hash/layout/IO errors, an
unsupported `ue4ss_core_version` or a write with no game folder, and `3` for its safety refusals
(`unmanaged-conflict` on install, `not-managed` on uninstall) — direct failures carry `action`
and `code` on the summary of the streamed `steps` document
(`{"ok":false,"error":["abort","<KEY>","<msg>"],"action":...,"code":...,"target":"ue4ss",...}`).

**`setup --json`** (every target, including `setup all`) streams **one valid JSON document** on
stdout: `{"steps": [`, one compact `{"ok":<bool>,"error":<null|["abort","<KEY>","<msg>"]>,"name":"<step>","details":["..."]}`
row per finished step (`details` = the human lines logged while that step ran, same text as stderr,
in order), `,` lines between rows, then the closing tail `], "ok": <bool>, "error":
<null|["abort","<KEY>","<msg>"]>, "summary":` followed by the compact summary
`{"...targetFields","target":"<target>","total":<steps>,"warnings":[...],"engine"?:...}`
(`engine` only on `setup all`). The summary `error` is `null` on success and
the abort triplet on failure (key `SETUP_<STEP_UPPER_SNAKE>_FAILED`, else `SETUP_FAILED` /
`COMMAND_ABORTED`); the process exits with its usual non-zero code (`3` setup failure / check
mismatch, `1` usage or thrown error, `ue4ss`/`repak --check` own codes), and the closing line
still completes the JSON document on failure (including a thrown error). Row basics, error
triplets and the whole contract: [`JSONOUTPUT.README.md`](JSONOUTPUT.README.md).

**Streams:** human results go to stdout; warnings/conflicts/errors go to stderr (and so does the
interactive progress block - a throttled two-row pip/uv-style download display for repo mod
downloads, the `setup` tool installers, `imc update` and `setup wiki`, shown only when stdin,
stdout and stderr are all real non-dumb terminals and not `--json`; `--no-progress` /
`IMC_NO_PROGRESS=1` disables it). The transient progress rows are written straight to stderr and
carry no `[Tag]` marker; they are erased before the buffered marked lines (`[Download] [Mod  i/N]`,
`[Update] [Mod  i/N]`, ...) are flushed. A non-empty stderr is not
a failure signal; use the exit code. Expected user errors are one line on stderr with no stack;
unexpected errors print `Main error:` plus a stack.

**Human output markers:** the human output of repack/merge (`imc <mods…>`, `--modlist`, `--deploy`),
`imc pack`, `imc deploy`, `imc mods extract <names>`, `imc mods update all`/`<names>`,
`imc mods download <names>`, `imc convert`/`--verify` and `setup <target>`/`setup all` prefixes
every non-empty line with one `[Tag]` marker (`[Pack] [ACTION]`/`[Mod  x/N] [ACTION]` for
pack/repack, `[Deploy]`, `[Extract]`, `[Download]` (+ `[Mod  i/N]` per named download item),
`[Update]` (+ `[Mod  i/N]` per downloaded update item), `[Convert]`, `[Convert] [Verify]`,
`[Setup] [<subcommand>]` incl. `[Setup] [all]`).
Error lines on stderr add `[ERROR]` after the tag/sub (`[Tag] [ERROR] rest` or
`[Tag] [Sub] [ERROR] rest`, bold bright red, e.g. `[Pack] [ERROR] Unknown flag: --bogus` or
`[Extract] [ERROR] No downloaded file found for: ...`). Warning lines on stderr add `[WARNING]`
instead (`[Tag] [WARNING] rest` / `[Tag] [Sub] [WARNING] rest`, bold yellow, `console.warn` or a
`Warning:`/`WARNING:` line on the error stream with the redundant prefix dropped; Pack scopes
keep `[Pack] [WARN]`). Setup info-only blocks put `ℹ️` after the tags on their first non-empty
line and paint the message text bold cyan (e.g. `[Setup] [autocomplete] ℹ️ ...`). The markers are part of the plain text,
so captured/piped logs carry them
too and a scheduled script can match lines by tag; blank lines stay blank. They are
never emitted under `--json` (JSON fields, warnings and setup step `details[]` stay raw). Full
table: [`COMMANDS.README.md`](COMMANDS.README.md#human-output-markers).

**Color:** one gate covers every colored surface (the `--help` screen, the `[Tag]` human output
markers, the `imc config` report and search output, the ` | ` mod-listing rows, the `mods update`
compare table, the pack/merge log lines, the download progress bar and the `imc://`/`nxm://` handler
result line): `NO_COLOR` disables, `FORCE_COLOR`
(any value except `0`/`false`) forces - even into a pipe - and otherwise only the interactive
console gets ANSI (markers use the stream's own gate: stdout for log lines, stderr for error
lines). So a
captured or redirected stdout is plain, `$out = imc mods 2>&1` stays parseable without stripping
escape codes, and an explicit `FORCE_COLOR` is the supported way to keep color in a log. `--json`
never carries ANSI. The `-s`/`--simple` listing flag is a text shortcut for the same reason:
it hides the `file:`/`modinfo:`/`repo:` columns; JSON always carries every field (the pair is
refused).

**Filtered help:** `imc --help <command|--option>` prints only the matching help block(s) (for
docs lookup or agent tooling; unknown topics exit `1`, or emit `{ok:false, error:["abort",
"USAGE_INVALID","Unknown help topic: <topic>"], summary:{}}` with `--json`). Exit code `0`.
Bare `imc` (no arguments) prints the full help screen and exits `0`; it only runs the desktop
`DO_SETUP` start-up flow when a `DO_SETUP` file sits next to the binary or `IMC_DO_SETUP` is set,
and it never runs for invocations that pass arguments.

**Inline images:** `imc mods "<term>" --image` (alias `-i`) is a human-TTY option only and is refused with
`--json`, so it is not scriptable. For automation read `imageURL` from the `mods --json` records.

**JSON:** every command accepts `--json`; stdout stays machine-only (warnings/progress on stderr).
The general layout ([`JSONOUTPUT.README.md`](JSONOUTPUT.README.md)): stdout is **one valid JSON
document**. Multi-item commands stream `{"mods": [` / `{"deployed": [` / `{"targets": [` /
`{"steps": [` with one compact row per finished item (`ok`, `error`, `name`, payload), `,` lines
between rows, optional top-level extras (e.g. `checkedAt`), then closing `ok`, `error` and a
nested `"summary":` object on a standalone line. This covers `mods download`/`extract`/`update`
(named, bare and `all`), local listings and `mods` list/search, `deploy`, `convert`/`--verify`,
pack/repack (object `mods` rows `{ok, error, name, dir, originInput, sourcePakPath?}`) and every
`setup <target>` (step rows carry `details[]`, the human lines logged while the step ran). Every
list summary carries `total`. Single-document summary commands (`repos`, `mods meta`,
`mods pin`/`unpin`, `unpack`) nest their totals under `summary`; `config`, `week`, `status`,
`data`, `game updates`, `update`, `help --json` and `help --prompts --json` keep their own
whole-document shapes. `imc config --json` includes the resolved `gameMods` and `permissiblePath`
as top-level keys; a search term (`imc config "*path*" --json`) filters that object to matching
keys/values only (no match: `{}` on stdout, glob hint on stderr, exit `0`), `imc config set <key>
<json> --json` returns `{action:"set", key, value, changed}` (the key is always written explicitly,
even when equal to the package default), and `imc config reset <key>
--json` returns `{action:"reset", key, value, alreadyDefault, changed}` (removes the key; secret values masked;
unknown key/bad JSON exits `1` with `ok:false`); pak/repack returns `{mods, ok, error, summary:{pak, deployed, week, engine,
modpack?, total, warnings}}`; `imc status --json` is the offline repack/deploy verdict. Archive
operations name the backend and elapsed time in text (`(backend <name>, <ms> ms)` where applicable)
and in JSON (`backend`/`durationMs` on `unpack`, `mods extract`, `deploy`, `pack`/repack, `setup`
ue4ss install and `update` install documents; `mods extract` also has `summary.durationMs`).
`backend` labels are `7z-binary` (native 7-Zip binary), `7z-inbuild` (embedded 7z wasm),
`zip-inbuild` (Bun builtins), or `zip-native-<binary>` (native zip tools:
`zip-native-tar`, `zip-native-unzip`, `zip-native-bsdtar`, `zip-native-zip`).

**PowerShell JSON parsing:** pipe the whole stdout straight into `ConvertFrom-Json` and check
`$LASTEXITCODE` - the streamed list document parses as one object (`$doc.mods`, `$doc.summary`,
`$doc.ok`, `$doc.error`). `ConvertFrom-Json` does not change the exit code. For line-by-line
processing (`jq -c`, `Get-Content`) each item line is independently valid JSON, and the compact
object line after `"summary":` is independently valid JSON too; the `,` lines and the closing
`],`/`ok`/`error` lines need the whole-document or row-aware reader.

### 1.2 Generating an AI prompt without blocking

`imc help --no-wait` writes the session files and exits; `--json` implies `--no-wait` and prints
one session document. Use it to forward the prompt to your own harness or to keep the resolved
context for a bug report.

```powershell
imc help --no-wait                      # prompt.<id> + prompt_data.json.<id> under edits_dir
imc help --json | ConvertFrom-Json      # session document; .promptFile points at the prompt
imc help "why does my pack crash?" --json | ConvertFrom-Json   # .question + .logs files
imc help --json --editid 0123456789ab   # fixed id for watchers/tests
imc help --prompts --json | ConvertFrom-Json   # catalog: key/what/placeholders/text + loaded sources
```

- Exit `0`; nothing pauses, no signal files are created and no AI is launched.
- The prompt references the local docs (absolute paths next to the app; for the wiki doc
  `<app_temp_dir>\wiki\index.md` from `imc setup wiki` is checked first, then the app dirs) when
  present, otherwise their GitHub URLs; `docs.*.source` in the document says which.
- The optional question operand is echoed as `.question`; `.logs` carries `detected`, `note` and
  `files[]` (kind, origin, path, exists, size, modified, backups) for the client and/or server
  `Icarus.log` locations. `imc` never reads the log body.
- `.harnesses` lists the configured harness names in launch order (after `<fix:opencode>`
  resolution and any `IMC_HARNESS_CMD` prepend). Each `config.harnesses` entry is
  `{name?, detect?, cmd}`: `detect: true` = always installed (no probe), `false` = never detected,
  a command string = run through the shell (exit `0` = installed), absent = default
  `<first cmd token> -v`. `IMC_HARNESS_CMD='{"name":"","detect":"","cmd":[""]}'` prepends one
  harness when it is a valid JSON object (invalid JSON warns and is ignored). `imc` never installs a
  harness.
- The prompt's `=== START ===` block asks the AI to use its **question tool** (not plain text) for
  the (a)-(d) next-step choice (analyze/fix, create/release, find the right imc command, debug with
  the repack `--edit` prompt) and wait for the answer; a supplied question is answered first.
- `imc help --prompts` is the provenance surface: `sources[0]` is `"<packaged prompts.json>"` and
  every merged user file follows. Each catalog entry is `{key, what, placeholders, text}`.
- `imc setup opencode` prints a status block naming the external OpenCode CLI (desktop bundle /
  `opencode-cli` / legacy `opencode`, with `-v` version) and the local internal install in
  `config.opencode_dir` (+ version), each once, marking the install `imc` uses (internal first)
  with ` - in use.`; any other configured AI harness is listed only when no OpenCode is found.
  With either install present the full `OpenCode (free AI harness):` block is hidden and only the
  short `Then set it up:` steps are printed (`/models`, `/connect`, `imc help` + `e`); otherwise
  it prints the full instructions including `to install now locally, use imc setup opencode now`.
  OpenCode resolves the internal instance in `config.opencode_dir` (`setup opencode now`) first,
  then desktop `opencode-cli.exe`, then `opencode-cli` on PATH, then legacy `opencode` verified
  by `-v` + semver; a desktop app folder without its CLI warns and never falls through to the GUI
  `opencode` shim. The `setup opencode` info probe resolves the external CLI without the internal
  rung so a local internal install never hides the external one. Launching the internal binary forces `--standalone` (unless the template already has
  `--standalone` or `--server`) and injects `OPENCODE_CONFIG_DIR=<opencode_dir>/config`, so its
  local config applies to a private server instead of OpenCode's shared background service (a
  global config is never required or modified). Only the explicit
  `imc setup opencode now` installs the pinned internal OpenCode release into `opencode_dir`
  (download, unpack, write `config/opencode.jsonc` preconfigured for
  `opencode/deepseek-v4.1-flash-free`, verify `-v`, prove config discovery with
  `debug config --standalone`, run the headless functional check `run --standalone <prompt>` with
  no `--model` override and stdin ignored; reuse an existing usable binary, `--force` re-downloads;
  exit `3` on failure, `--json` emits the streamed setup document above). `--latest` (only with `now`) resolves the latest stable
  GitHub release instead of the pin and reuses only when the installed version matches that tag.
  `imc help` and `setup all` never install a harness; `setup all` finishes with the informational
  `rclone`, `opencode`, `wiki`, `autocomplete` then `nxm-handler` reports (`duckcli` is never part
  of `setup all`): rclone status when rclone is installed (on PATH or in `rclone_dir`), OpenCode
  status when OpenCode or another harness exists, instructions otherwise (nothing downloads in
  `setup all`); `wiki` only prints
  the `imc setup wiki [--force]` hint and never touches the network; `autocomplete` only prints the
  `imc setup autocomplete <shell>|all` hint and never edits rc/profile files; `nxm-handler` only
  prints whether `nxm://` is registered, what it is good for and the `imc setup nxm-handler`
  install command (never registers).
- `imc setup wiki [--force]` downloads the repo's `wiki/` tree from GitHub into
  `<app_temp_dir>\wiki` (`index.md` + `pages/*.md`, prefix stripped) for the local-first `imc help`
  docs. The folder is hardcoded like `<app_temp_dir>\repak` (no config key). A direct call reuses an
  existing `index.md` unless `--force` refreshes it; downloads go to a staging folder and replace
  the local wiki atomically, so a failed tree request or file download leaves the existing copy
  untouched (exit `3`; reuse/success exit `0`; `--json` emits the streamed setup document above).
- `imc setup autocomplete [<shell>|all] [--show]` installs per-user shell completions (bash, zsh,
  fish, PowerShell 7 `pwsh`, Windows PowerShell 5.1 `powershell`) from ONE packaged spec
  (`app/autocomplete/spec.json`) rendered into per-shell templates embedded in the binary (the
  same scripts in source runs and the compiled AOT executable; no network access). The script goes
  under `%LOCALAPPDATA%\imc\autocomplete` (Windows) or
  `${XDG_DATA_HOME:-~/.local/share}/imc/autocomplete` (elsewhere) and ONE managed
  `# >>> imc autocomplete >>>` block is upserted into the shell rc/profile (`~/.bashrc`, `~/.zshrc`
  or the PowerShell profile); fish is a drop-in at `${XDG_CONFIG_HOME:-~/.config}/fish/completions/imc.fish`.
  Omitted operand = the default shell (Windows: `powershell`; elsewhere `$SHELL` basename, else
  `bash`); `powershell` installs on Windows only; re-running is idempotent. Exit `0` success, `1`
  validation errors, `3` I/O failure. `--show` prints ONLY one rendered script to stdout for
  redirection (`imc setup autocomplete --show bash > imc.bash`), installs nothing, refuses `all`
  and cannot be combined with `--json` (unlike other setup targets, so scripted callers pass no
  `--json`). There is no AI prompt template for completions - the data is deterministic and AI
  discovery stays on `imc help`.
- `imc setup imc-handler` registers the per-user `imc://` protocol handler (also part of `setup all`);
  `--dry-run` prints the plan and `--unregister` removes only imc's own key/file.
- `imc setup nxm-handler [<token>]` is the **opt-in** per-user `nxm://` handler for NexusMods "Mod manager
  download" links - same Windows HKCU / Linux XDG registration, `--dry-run` and `--unregister`
  surface as `imc-handler`. It is NEVER run by `setup all` (the `nxm-handler` report only prints
  whether it is registered, what it is good for and the install hint): registering it makes imc the
  `nxm://` handler instead of Vortex/Mod Organizer, snapshots a pre-existing foreign handler
  registration once to `<app_temp_dir>/nxm_handler_restore.json` (Windows raw `reg.exe export` of
  `HKCU\Software\Classes\nxm`; Linux previous `xdg-mime` default), and `--unregister` removes imc's
  own registration, clears `nexusmods_apikey` and restores that saved handler. No new link grammar
  - a click runs `imc mods download "<nxm link>"`, an `nxm://` invocation also holds the console
  open like `imc://`. The saved restore file is reused to forward a valid non-Icarus `nxm://` link
  (any domain other than `icarus`: another NexusMods game domain, even one configured as an `nmr`
  registry, or a foreign host) to that previous handler (detached argv spawn, never a shell; raw
  URI never logged;
  JSON `forwarded:true` row + optional `summary.forwarded`; missing/invalid cache or spawn failure
  errors with `NXM_FORWARD_*`). The optional token operand saves the trimmed key to config
  `nexusmods_apikey` (never echoed in output/errors and never backed up; empty/whitespace/control
  characters, extra operands and `--unregister` combinations are refused). Repeated registrations
  keep the original restore file, nothing is written when no handler or imc's own handler was
  registered, and a capture error aborts registration. `--unregister` clears the key, restores the
  saved handler, then removes the restore file; with no restore file it just removes imc's handler
  and clears the key. A corrupt restore file makes `--unregister` warn and leave
  handler/config/restore file unchanged (registration replaces it when a foreign handler was
  captured, and removes it for none/imc's own); a failed restore keeps it for a retry. When the
  cached previous handler is Windows `Vortex.exe` (executable path read from the backup's
  `shell\open\command`), registration also disables Vortex's own NXM handling
  (`Vortex.exe --get settings.downloads`, then `Vortex.exe --set settings.nexus.associateNXM=false`;
  legacy builds exposing `settings.downloads.handleProtocol` get that key) so Vortex does not
  re-register itself on start, and `--unregister` sets the same key to `true` after restoring the
  handler; a failed toggle or missing `Vortex.exe` only warns, and non-Vortex handlers are untouched.
  `--dry-run` and the `setup all` report change nothing; config/restore-file writes happen only after
  the handler step succeeds. MCP `imc_setup` exposes the key as write-only `token` (only with
  `target: "nxm-handler"`, never combined with `unregister`).
  A NexusMods API key is required for every Nexus download (even a full link): configure
  `nexusmods_apikey` in the config or env `IMC_NEXUSMODS_APIKEY` (free key from
  `https://www.nexusmods.com/settings/api-keys`); legacy `IMC_NEXUS_API_KEY` /
  `credentials.json` still work. Search/listing stays keyless. Nexus downloads save under a
  meaningful filename with the canonical archive extension (`.7z`/`.zip`/`.pak`/`.EXMOD`), not the
  opaque CDN UUID path (Content-Disposition, then `modFiles` metadata, then entry name, then sniffed
  extension; sidecars/verification/extraction follow that final name).
- `imc setup ue4ss [latest|<version>] [--pin|--unpin] [--force] [--uninstall] [--json]` manages
  the UE4SS v4 core in
  the v4 layout (`<Win64>/dwmapi.dll` + `<Win64>/ue4ss/`, derived from `icarus_content_path` or
  `ue4ss_win64_dir`). Releases resolve dynamically from GitHub (`latest` → `/releases/latest` with
  the built-in verified 4.0.0 as offline fallback; `<version>` → `/tags/v<version>`; unknown
  versions exit `1` listing the available ones). No flag is a read-only status report (exit `0`;
  `--json` streams the step row
  `{ok, error, name:"ue4ss", details:[...]}` inside the `steps` document then closes with top-level
  `ok`/`error` and nested summary extras
  `{target:"ue4ss", total,
  informational:true, resolved, installed, managed, state, version, pin, pinned, matches, win64Dir,
  ue4ssDir, modsDir, proxyDllPresent, corePresent, logFile, logPresent, mods[], externalModPaths,
  externalModPathKeys[], legacy, install, backups[], help[], warnings}`) with a blank line above the
  `How to install UE4SS:` help; `latest`/`<version>` installs/repairs that core (`force:false`,
  trigger `cli-install`; unmanaged/partial v4 files are refused exit `3`); bare `--force` installs/
  reinstalls/repairs the pinned (or latest) core and backs up and replaces an unmanaged/partial v4
  install (final summary adds
  `action:"install", version, pinned, pin, source, filesWritten, backupDir, preserved[], legacyLeft, recordPath,
  marker`, report warnings join `warnings[]`); `--pin` installs the installed version (latest when
  none) and pins it in `ue4ss_core_version`, `--unpin` clears the pin and installs latest (or the
  given version); `--uninstall` removes the IMC-managed core (summary
  adds `action:"uninstall", removed[], kept[], backupDir, legacyLeft, wasInstalled, pin`, report warnings
  join `warnings[]`) and
  `--force --uninstall` also removes an unmanaged/partial v4 install (with `--unpin` it also
  clears the pin). `now` is no longer valid for `setup ue4ss`; `--pin` cannot combine with
  `--unpin`/`--uninstall`, a version operand cannot combine with `--uninstall` (exit `1`). Every
  install/uninstall backs up to `<app_temp_dir>/backups/ue4ss-loader/` (last 5 per
  label); records and history live under `<app_temp_dir>/installs/`; the legacy flat layout is
  reported, never touched; user mods under `ue4ss/Mods/`, `mods.txt`, `UE4SS.log` and
  player-modified settings are kept. In `setup all` the step installs once when the game folder
  resolves (trigger `setup-all`), skips a matching managed install, reports unmanaged/partial/legacy
  unless `--force`, and does not fail the chain when no game folder is configured.
- `imc setup uassetapi` reports the cooked-asset backend this build can use (the UE5-capable
  backend); it exits `0` when the embedded bundle answers and `3` when the build has none. The
  bundle is baked in by `builder/build_bun.mjs --ue5`; `setup uassetapi` never installs or builds
  anything. `setup all` runs it as an informational step (a build without the bundle does not fail
  the run) and ends by naming the only target it did not trigger (the unselected pak tool); that
  list is text-only, so `--json` consumers read `steps` (the rows inside the streamed document).
- `imc setup repak --check` is the read-only version check: exit `0` when the installed `repak`
  matches the pin, `3` when it is missing or differs. `--json` streams the step row (with `details[]`)
  inside the `steps` document then closes with top-level `ok`/`error` and nested summary extras
  `{check, installed, pinned, matches, target:"repak", total, warnings}` (abort triplet on
  missing/mismatch); `--force` re-downloads the pinned binary.
  `--check` and `--force` together are refused (exit `1`) - branch on the `--check` exit code and
  run `--force` separately. `--force` is accepted by `setup data`/`all`/`repak`/`wiki`/`ue4ss` and
  `setup opencode now` only; `--latest` is accepted by `setup opencode now` only; `--uninstall`,
  `--pin` and `--unpin` are accepted by `setup ue4ss` only; `now` is accepted by `setup opencode`
  only
  (refused on every other setup target, exit `1`);
  `--unregister`/`--dry-run` are accepted by `setup imc-handler` and `setup nxm-handler` only
  (refused on every other target and outside `setup`, exit `1`); a raw `imc setup nxm-handler
  <token>` operand is accepted only for `nxm-handler` (refused with `--unregister` or extra
  operands; the token is validated without echoing it). For
  `setup data`/`all`, `--force` ALWAYS unpacks the complete game data, even with
  `use_data_directly=true` (direct mode is bypassed): it is the recovery path for a missing,
  truncated or corrupt cache - the folder is purged first, so exactly what `data.pak` ships
  remains. A plain `imc setup data` after a game update already leaves a full dump (a marker is not
  data); only `setup all`, pack auto-preparation and `imc convert --fresh` stay marker-only in
  direct mode.
- For the interactive variant, run `imc help` and press `e`; signal files (`continue.<id>` /
  `cancel.<id>`) still work for scripted watchers.

## 2. PowerShell

Save this as `imc-helpers.ps1` next to your scripts. It resolves the effective paths once and
wraps the `status --json` repack/deploy verdict.

```powershell
# imc-helpers.ps1
if (-not $IMC) { $IMC = if ($env:IMC) { $env:IMC } else { 'imc' } }

function Resolve-ImcPath {
    param([string]$Path, [string]$Base)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    if ([IO.Path]::IsPathRooted($Path)) { return [IO.Path]::GetFullPath($Path) }
    return [IO.Path]::GetFullPath((Join-Path $Base $Path))
}

function Get-ImcPaths {
    $raw = & $IMC config --json | ConvertFrom-Json
    if ($LASTEXITCODE -ne 0) { throw "imc config --json failed ($LASTEXITCODE)" }
    # gameMods is resolved by imc. app_temp_dir and its sub-folders stay
    # relative config values, so resolve that ladder here.
    $appDir = Split-Path -Parent (Get-Command $IMC).Source
    $temp = Resolve-ImcPath $raw.app_temp_dir $appDir
    $gameMods = if ($raw.gameMods) {
        $raw.gameMods
    } elseif ($raw.icarus_content_mod_path) {
        Resolve-ImcPath $raw.icarus_content_mod_path $raw.icarus_content_path
    } else {
        Join-Path $raw.icarus_content_path 'Paks\mods'
    }
    [pscustomobject]@{
        Raw       = $raw
        Temp      = $temp
        Downloads = Resolve-ImcPath $raw.downloads_dir $temp
        Extracted = Resolve-ImcPath $raw.extracted_dir $temp
        ExtractedRaw = Resolve-ImcPath $raw.extracted_raw_dir $temp
        Converted = Resolve-ImcPath $raw.converted_dir $temp
        Packed    = Resolve-ImcPath $raw.packed_dir $temp
        Repacked  = Resolve-ImcPath $raw.pak_output_dir $temp
        GameMods  = $gameMods
    }
}

function Get-ImcSyncState {
    $p = Get-ImcPaths
    # v0.1.109+: `status --json` is the offline repack/deploy verdict; the
    # helper no longer compares mtimes by hand. Mod updates are not part of
    # status, so the compare is still queried here.
    $st = & $IMC status --json | ConvertFrom-Json
    if ($LASTEXITCODE -ne 0 -or -not $st) { throw "imc status --json failed ($LASTEXITCODE)" }
    $reasons = [System.Collections.Generic.List[string]]::new()
    $repack = [bool]$st.needsRepack
    $deploy = [bool]$st.needsDeploy

    if ($repack) {
        $reasons.Add("status: repack needed (newest extracted: $($st.extracted.newest); newest pak: $($st.pak.newest))")
    }
    if ($deploy) {
        $reasons.Add("status: deploy needed (newest pak: $($st.pak.newest); newest deployed: $($st.deployed.newest))")
    }
    if ($st.game.check -eq 'available') {
        $repack = $true
        $reasons.Add('a game update is available')
    }

    try {
        $upd = & $IMC mods update --json --simple | ConvertFrom-Json
        if ($upd.summary.updates -gt 0) {
            $repack = $true
            $reasons.Add("$($upd.summary.updates) mod update(s) available")
        }
    } catch {
        $reasons.Add("mods update check failed: $($_.Exception.Message)")
    }

    $pak = $st.pak.newest
    if (-not $pak) { $pak = Join-Path $p.Repacked 'IMC_Merged_Mod_P.pak' }

    [pscustomobject]@{
        Repack  = $repack
        Deploy  = $deploy
        Reasons = $reasons
        Pak     = $pak
        Deployed = $st.deployed.newest
    }
}
```

### 2.1 Check if mods need repacking (or deploying)

```powershell
. .\imc-helpers.ps1
$state = Get-ImcSyncState
$state.Reasons
if ($state.Reasons.Count -gt 0) { exit 10 } else { exit 0 }
```

`10` means "action needed", distinct from an imc failure. The reasons distinguish:
- **repack** — `status` says the newest extracted content is newer than the newest built pak, or a
  game update is available, or `mods update` reports updates;
- **deploy** — `status` says the built pak is newer than the newest deployed pak.

`imc status --json` is the offline authority for repack/deploy; `imc mods update` adds the
"updates available" reason. Neither fetches the network beyond what the cached checks already hold.

`status.assetBackend` reports the cooked-asset backend without any extra call:
`{configured, id, name, maxEngine, installed, version, uassetApi, path, error}`. `maxEngine` is the
highest engine the selected backend can write (`UE4.27` for the default `wasm`, `UE5.7` for
`uassetapi`). A script that must not pack UE5 assets with the wrong backend can gate on
`.assetBackend.maxEngine` and `.assetBackend.installed`. The UAssetAPI backend is bundled in source
runs and `--ue5` builds, so `path` is `null` until an explicit sidecar (`UASSET_WASM2_BIN` or a
binary under `<app_temp_dir>/uasset-wasm2/`) overrides it; `imc setup uassetapi` is the report step. Compiled release
builds omit the embedded bundle unless built with `--ue5` (the game is still UE4.27), so on such a
build a selected `uassetapi` reports `installed:false` with an `error` naming the
`build:bun -- --ue5` rebuild unless a sidecar is configured.

`status.engine` reports the installed build's engine/pak fingerprint, cached per game build:
`{checkedAt, buildId, gameVersion, changelist, lastUpdated, generation, label, minorKnown, source,
sampleAsset, exeVersion, exeVersionSource, legacyFileVersion, fileVersionUE4, fileVersionUE5,
customVersionCount, pak, verdict, reason}`. `generation` is `UE4`/`UE5`/`unknown`; `exeVersion` is
the exact build from the shipping exe's PE version resource (`4.27.2`, `exeVersionSource:
"game-exe"`, both `null` when unreadable); `pak` is `{mountPoint, version, versionMajor,
encrypted, compression, entries, iostore}`; `verdict` is `ok`/`recook`/`refuse`/`unknown`. Gate a
weekly job on `.engine.verdict` (`refuse` means no shipped backend can write that build) without a
second call; an undetected engine is `unknown`, never a false refusal. The same `engine` object rides
on pack/convert `--json` and on a game-target `deploy --json`; a `refuse` verdict also appears in
pack `warnings`. `imc data --json` adds `warnings` only when IoStore (`.utoc`/`.ucas`) is present.

### 2.2 Update mods

```powershell
. .\imc-helpers.ps1

# compare only: 0 updates, N updates, N warnings
$cmp = & $IMC mods update --json --simple | ConvertFrom-Json
"updates: $($cmp.summary.updates)  warnings: $($cmp.summary.warnings)"

# download every update, then re-extract exactly the downloaded names
$res = & $IMC mods update all --json | ConvertFrom-Json
$rc = $LASTEXITCODE
if ($res.summary.downloaded -gt 0) {
    & $IMC mods extract @($res.summary.updatedMods)
    if ($LASTEXITCODE -ne 0) { throw "re-extract failed ($LASTEXITCODE)" }
}
if ($rc -eq 1) { throw 'every update download failed' }
if ($rc -eq 2) { Write-Warning 'some update downloads failed; continuing with the rest' }

# free-account NexusMods updates need a human click in a visible browser (Windows/Linux only):
# run interactively with the flag; without it those items fail with an error naming the flag
# (rc 1/2, other updates still succeed). Scheduled runs should stay flag-less and report them.
& $IMC mods update all --json --nexusmods-allow-open
if ($LASTEXITCODE -eq 1) { throw 'every update download failed' }

# fill missing sidecars first if the store is old
& $IMC mods meta all --fresh
```

`mods update all` only downloads. The `mods extract` step is what makes the new version visible to
the packer.

Pinned mods are skipped by every update, so a scheduled run never needs a per-mod exclusion list:

```powershell
& $IMC mods pin SomeFragileMod OtherMod   # once
& $IMC mods pin --permanent VaultMe       # also move+rename into downloads\_pinned
& $IMC mods pin --json                     # audit the store in CI (update-only vs permanent)
```

To update a pinned mod deliberately, pass a one-shot download pin
(`& $IMC mods update "SomeFragileMod@asset:<id>"`); to allow normal updates again, `mods unpin`
(which also restores files moved by a permanent pin). Pinned rows in `mods search` / `mods download`
carry `pinned: "update"|"permanent"` in `--json` and a `| pinned` marker in text.

### 2.3 Include own / custom / manually downloaded mods

Name resolution scans the configured downloads dir and the extracted dir. Anything else must be
referenced by path (or URL):

```powershell
# one-off own mod
imc D:\mods\MyOwnMod --deploy
imc "D:\mods\My Own Mod.zip" --deploy

# or keep a list that mixes managed names and own paths
@'
# managed
Jimk_Teleporter
laanp-RealLevels
# own / manually downloaded
D:\mods\MyOwnMod
D:\mods\My Own Mod.zip
https://example.com/mods/AnotherMod.EXMODZ
'@ | Set-Content -Encoding utf8 .\mods.txt

imc --modlist .\mods.txt --out D:\work\IMC_Merged_Mod_P.pak --deploy
```

Caveat: files in a **custom** download dir (`mods download --out`) are not auto-discovered by name.
Pass the archive path, or extract them first with `imc mods extract <path> --out <dir>`.

`imc mods download` also accepts `imc://download/<mod>` / `imc://<mod>` operands (the OS handler
form), and one http(s) URL behind that scheme (`imc://https://host/file.zip`, or the browser's
`imc://https//host/file.zip`), which downloads exactly like a plain URL argument. With the opt-in
`imc setup nxm-handler` registered, a NexusMods "Mod manager download" click runs the same command
with an `nxm://…/files/<fid>?key=…&expires=…` operand (no new grammar; `key`/`expires` stay a
credential and are never echoed). A valid `nxm://` operand that is not an Icarus link (any domain
other than `icarus`: another NexusMods game domain or a foreign host) is forwarded raw to the
previous `nxm://` handler saved by `setup nxm-handler` instead of being resolved: the `--json` row is
`{ok:true,error:null,name,archive:null,forwarded:true}`, the summary adds `forwarded` only when > 0,
a forwarded-only run exits `0`, and a missing/corrupt cache or failed launch fails that item with
`NXM_FORWARD_NO_HANDLER`/`NXM_FORWARD_INVALID_CACHE`/`NXM_FORWARD_FAILED`. Nexus downloads save
under a meaningful mod filename + canonical
archive extension (`.7z`/`.zip`/`.pak`/`.EXMOD`), never the opaque CDN UUID path. Every Nexus download needs a NexusMods API key (`nexusmods_apikey`
in the config, env `IMC_NEXUSMODS_APIKEY`, or `imc setup nxm-handler <token>`, free from
`https://www.nexusmods.com/settings/api-keys`); without one the run stops before any request and
prints the free-key URL. The `key`/`expires` pair only authorizes the free-account download on top
of API authentication. A downloaded
modpack/merged mod (or a handler trigger: URI contains `modpack`, URI-end `?modpack`/`#modpack`/
`?modpak`/`#modpak` suffix, or a `.modpak7z`/`.modpakz` extension) triggers a deploy question **only
on an interactive TTY**; scripted runs never hang - they print the `imc pack "<archive>" --deploy`
hint (repack route: any modpack trigger on a `.MODPACKZ`, 7z or legacy zip) or the `imc deploy
"<archive>"` hint (direct route: `.modpak*`, other merged archives). The prompt is
`Deploy it now to <game|gameserver> or download [Y/d]` for one target (Enter/Yes deploy) or
`Deploy it now to Game/Server or download only [G/s/d]` for both (`G`/Enter game, `s` gameserver,
`d` download only); `--json` never prompts. An `imc://` or `nxm://` run additionally holds its
console open with `Press any key to close this window...`, but only when stdin and stdout are real
TTYs and `--json`
is off - automation never waits. A forwarded-only non-Icarus `nxm://` run instead shows only its
`Forwarded to previous nxm:// handler: <operand>` line (no duplicate result/summary line) and closes
its own console after config `nxm_forward_timeout` (`"mm:ss"`, default `"00:04"`) with a live
`Closing in mm:ss...` countdown. A handler run (non-`--json`) also ends with one blank line then a
single colored result line - green `Downloaded mods: <operands>` or red `Failed to download:
<failed>` (partial/`Deploy failed`/`No mods downloaded` variants; forwarded operands print
`Forwarded to previous nxm:// handler: <operands>` joined with ` | `; top-level errors use the same red
line). In `--json` the per-name record and the summary carry `mergedPack`,
`deploySignals` and `deploySuggested`; a handler trigger adds `handlerTrigger` (`"modpack"` |
`"modpak"`), `triggerReason` and `deployRoute` (`"repack"` | `"deploy"`); a confirmed deploy that
fails exits `3`. The record's `week`
falls back to a `w<n>` token in the archive name (`Icarus server modpack - w262.7z` → `"262"`) when
the source entry carries none; the human notice prints `compat week: w<n>` and, on a mismatch with
the current game build, a `caution:` line. Both are informational - nothing is blocked or merged.

### 2.4 Create a mergepack

```powershell
. .\imc-helpers.ps1
$p = Get-ImcPaths
$pak = Join-Path $p.Repacked 'IMC_Merged_Mod_P.pak'

# v0.1.109+: consume the pack document instead of guessing the output path
$pack = & $IMC --modlist .\mods.txt --out $pak --json | ConvertFrom-Json
if (-not $pack.ok) { throw "pack failed: $($pack.error)" }
$pak = $pack.summary.pak   # resolved artifact path
```

`--out <file>.pak` is used verbatim; the base name also names the merged EXMOD inside the pak and
the alongside `<base>.md` list. A mergepack needs 2+ mods; with one input the same `--out` path is
still used verbatim, but there is no merged `.md` and no merged EXMOD.

Add `--recoverable [mode]` to pick the mergepack's output shape (see `COMMANDS.README.md` → *Merged
output modes*): `minimal` (default) = recipe only, `exmod` = merged rows + per-mod EXMOD rows under
`_imc/`, `mixed` = full self-contained per-mod folders (offline rebuild), `patch` = the working merged
pak plus a flat CrystalFerrai patch set at the content root (explicit only, never auto),
`false`/`none` = no recipe (IMM-identical). Bare `--recoverable` = auto (`exmod` when every
constituent is rows-only, else `mixed`); a repack adopts its input pak's mode unless the flag
overrides it. The pack document's `summary` gains `modpack: {mode, constituents[], patches?[],
degraded[], unrecoverable[]}` (`patches[]` = `{file, kind, target}` per emitted CF document, patch
mode only); script a health check on `degraded`:

```powershell
$pack = & $IMC --modlist .\mods.txt --recoverable mixed --out $pak --json | ConvertFrom-Json
if (-not $pack.ok) { throw "pack failed: $($pack.error)" }
if ($pack.summary.modpack.degraded.Count) {
  Write-Warning "$($pack.summary.modpack.degraded.Count) table(s)/asset(s) are baked payload copies (mixed: carried as-is on repack, not re-derived - run imc convert for merge semantics)"
}
```

A degraded build still exits `0`; `degraded[]` is the machine-readable signal, `warnings[]` the
human one.

**Online fallback (repack and `imc pack`):** a mod input that is not available locally (a true local
miss - never an ambiguous local match, a typed non-container path, a `-f` filter miss or a
path-shaped token) is downloaded from the online repos, extracted and packed automatically. Unpinned
merged-pack constituents fall back the same way; pinned constituents never auto-download a different
version. `nexus://<domain>/<id>` / `nxm://` link operands (with `@file:`/`@type:`) are accepted; a
foreign-domain `nxm://` link errors and is never forwarded. Premium/API-key downloads work without a
flag; a free-account NexusMods 403 fails with the `NEXUS_NEEDS_FLAG` error naming
`--nexusmods-allow-open` unless `-n` is passed (visible browser, interactive). A successful download
adds the same `Downloading "..."` stderr lines; the local-miss report is printed only after a failed
online attempt. In `--json` mode the local-miss/online failure lines land in `summary.warnings`.

#### 2.4.1 Build a container instead of a pak (`imc pack`)

```powershell
# one mod -> Alpha.EXMODZ (IMM-native rows + payload)
$c = & $IMC pack Alpha --type exmod --json | ConvertFrom-Json
if (-not $c.ok) { throw "pack failed: $($c.error)" }
$container = $c.summary.container   # resolved archive path

# mod-manager presets: jkimm -> exmod+exmodz, cfimm -> patch+patchzip, slimm -> bundle+bundlezip,
# imcmm -> patch+modpackz (7z .MODPACKZ) (aliases exmod/patch/bundle/modpack, case-insensitive;
# flags override the preset field: --type replaces the type, --container replaces the envelope)
$p = & $IMC pack Alpha --preset jkimm --json | ConvertFrom-Json
if (-not $p.ok) { throw "pack failed: $($p.error)" }
"{0} {1}" -f $p.summary.type, $p.summary.containerType   # exmod exmodz

# several mods -> offline-rebuildable .MODPACKZ in a chosen folder (trailing \ = dir)
& $IMC pack Alpha Beta --type mixed --out D:\dist\ --json | ConvertFrom-Json | ForEach-Object {
  if (-not $_.ok) { throw "pack failed: $($_.error)" }
  $_.summary.container
}

# 7z envelope (7-Zip first, embedded 7z wasm fallback; --container is envelope-only, --type still picks the layout)
& $IMC pack Alpha --type mixed --out D:\dist\Alpha.MODPACKZ --json | ConvertFrom-Json | ForEach-Object {
  if (-not $_.ok) { throw "pack failed: $($_.error)" }
  "{0} {1} {2}" -f $_.summary.containerType, $_.summary.ext, $_.summary.container
}

# a CrystalFerrai patch set, renamed; fail the script on a table the type cannot express
& $IMC pack Alpha --type patch --name "Alpha w<week>" --json | ConvertFrom-Json | ForEach-Object {
  if (-not $_.ok) { throw "pack failed: $($_.error)" }
  if ($_.summary.delta.payloadOnly.Count) { Write-Warning "shipped as dumps: $($_.summary.delta.payloadOnly -join ', ')" }
}

# unmerged bundle: contiguous numbered per-mod archives + root ue4ss/Mods folders + .bundle.json
$b = & $IMC pack Alpha Beta --type bundle --json | ConvertFrom-Json
if (-not $b.ok) { throw "bundle failed: $($b.error)" }
$b.summary.container                # IMC_Merged_Mod.bundle.zip
$b.summary.bundle.archives          # per-mod archive names, contiguous 01_.. (pure-UE4SS mods consume no number)
$b.summary.ue4ss | ForEach-Object { "{0} ({1}) -> {2}" -f $_.name, $_.kind, $_.folder }
foreach ($c in @($b.summary.conflicts)) { Write-Warning "UE4SS conflict: kept $($c.kept), skipped $($c.skipped)" }

# pack with the verified official UE4SS core (bare = latest; or --with-ue4ss 4.0.0)
$w = & $IMC pack Alpha --type mixed --with-ue4ss --json | ConvertFrom-Json
if (-not $w.ok) { throw "pack failed: $($w.error)" }
$w.summary.core                     # {version, asset, placement, folder, entry, verified, sha256}
```

`imc pack` is scriptable exactly like a repack: same inputs (`--modlist`, URLs, `nexus://`/`nxm://`
link operands, `--week`, `--force*`, automatic online fallback, `--nexusmods-allow-open`/`-n`),
same exit codes (`1` usage incl. an invalid `--preset` or `--preset` outside `pack`/`deploy`, `3`
merge/expressibility/write failure or missing 7-Zip with `archive_backend="native"`), and
a JSON document of its own - streamed `mods` rows `{ok, error, name, dir, originInput,
sourcePakPath?}`, `ok`/`error`, and nested `summary: {type, name, container, containerType, ext,
entries, bytes, backend, durationMs, withData, week, delta, ue4ss[], core, total, conflicts?, warnings[]}`. `total` is the
input count; `containerType` is the selected
`--container` token; `ext` is the actual output extension (an explicit `--out` file keeps its own
ext, or gets the container ext appended when it has none). `delta` is `{rows, patches, dumps,
payloadOnly[]}` for `exmod`/`patch` and `null` for `mixed`/`minimal`/`none`/`bundle`. `ue4ss` is
`[{name, kind, folder, entries}]` for the carried component folders (`ue4ss/Mods/<Name>` in normal
containers and at the bundle root, game-root under `--with-path`); `core` is the `--with-ue4ss`
summary or `null`; a root-component input (the folder itself directly contains
`Scripts/*.lua`/`dlls/*.dll`) contributes zero payload and skips `.EXMOD` synthesis (a synthesized
metadata `.EXMOD` is never written inside the source); `conflicts` (`[{name, kept, skipped}]`) appears only when
non-empty (bundles always include `conflicts: []` and add `bundle: {mods, file, archives}`,
with `delta: null`). `--type bundle` needs `--container bundlezip` and vice versa; a bundle with no
mod archive or component exits `3` (`bundle needs at least one mod archive or component`). It
never writes a `.pak` and never deploys, so it is the artifact step for a distribution pipeline.
`--preset <jkimm|cfimm|slimm|imcmm>` (aliases `exmod`/`patch`/`bundle`/`modpack`, case-insensitive) replaces
`--type` + `--container` with a mod-manager pair; an explicit `--type` or `--container` overrides the
preset's own field and the resulting pair is what `summary.type`/`summary.containerType` report.
`--id "owner/name"` (or `owner/`, or bare `name`) pins the owner-qualified identity written into
the `.EXMOD` header and `mod.info`; the owner ladder is `--id` > `IMC_MOD_ID_OWNER` > config
`mod_id_owner` > OS user, so a CI job can set `IMC_MOD_ID_OWNER` once instead of passing `--id` on
every run. A repack's merged spec states the effective `type` in the same header.

A plain repack with UE4SS components keeps the `.pak` data-only: the folders land beside the build
at `<app_temp>\repack_build\<build>\ue4ss\Mods\<Name>\` (info line `UE4SS components carried (N): ...
- they are not inside the pak`), ready for `--deploy` or a later `imc pack`. A merge-order
`.md` and in-pak `readme.txt` carry the `⚠️ UE4SS` notice (non-`.modpack*` builds; version = explicit
version / container `core.version`, else config pin, else the installed managed core, else
`latest`); for 2+ mods the merge-order `.md` also ends with the raw `<modpack ... />` tag after
three newlines unless config `add_modpack_tag` is `false` (`.modpack.json` `pack.version` = real
merged spec version, e.g. `1.0+2`).

A bash equivalent:

```bash
# bash equivalent
container=$(imc pack Alpha Beta --type mixed --out "$OUT" --json | jq -r '.summary.container') || exit 3
```

No container ships merged `data/**/*.json` unless `--with-data` is passed; `--type none` refuses
(exit `3`) when the merge touched tables.

### 2.5 Deploy mods

```powershell
. .\imc-helpers.ps1
$p = Get-ImcPaths
$pak = Join-Path $p.Repacked 'IMC_Merged_Mod_P.pak'

# deploy to <gameMods> (Paks\mods) and read the result from the document
$pack = & $IMC --modlist .\mods.txt --out $pak --deploy --json | ConvertFrom-Json
if (-not $pack.ok) { throw "pack/deploy failed: $($pack.error)" }
$deployed = $pack.summary.deployed   # $null when --deploy was not requested

# deploy into the current content week's subfolder: Paks\mods\w<week>
imc --modlist .\mods.txt --out $pak --deploy --week
imc --modlist .\mods.txt --out $pak --deploy --week 260

# or copy an already-built pak manually
$week = [int](& $IMC week)
$targetDir = Join-Path $p.GameMods "w$week"
New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
Copy-Item -LiteralPath $pak -Destination (Join-Path $targetDir 'IMC_Merged_Mod_P.pak') -Force
```

`--deploy` copies the pak and, for a merged pack, the `<base>.md` list. When the build carried
UE4SS components, `--deploy` auto-installs/updates the local game UE4SS core first (required
version: config pin `ue4ss_core_version`, else `latest`; unmanaged/partial refused and the side
components skipped), then copies them to `<Win64>\ue4ss\Mods\<Name>\` (or the `UE4SS-settings.ini`
`ModsFolderPath`). It never deploys after a failed pack (exit 3).

#### Deploy an already-built pack to a server

`imc deploy` never repacks; use it when the pack already exists. `--name` renames the upload,
`--readme` adds the readme as a separate file (bare = `<basename>.md`), `--readme-detailed`
generates a detailed readme (merge-order mod list with `#`-links at top, then each mod's readme
under `## <mod>` with headings demoted +2; missing readmes become placeholders; single-mod/pure
UE4SS artifacts get a one-entry list), and both `--name`/`--readme` accept `<week>` and `<version>`;
`--name` also `<name>`/`<basename>` (the pak base, the same resolver as `imc pack --name`), and
`summary` reports `readmeDetailed`:

```powershell
$week = (& $IMC week --json | ConvertFrom-Json).week
$pak  = Join-Path $p.Repacked 'IMC_Merged_Mod_P.pak'
$name = "Icarus server modpack - w$week"

imc deploy $pak --compress 7z --with-path --name $name --readme "<name>.md" --readme-detailed `
    --target 'D:\temp\icarus- server nabil-mod pak' `
    --target 'ftps://user:pass@example.com/web' --json | ConvertFrom-Json
```

Uploaded files: `Icarus server modpack - w<week>.7z` and `Icarus server modpack - w<week>.7z.md`.
The default compressed name already drops `.pak` and a trailing `_P` (`IMC_Merged_Mod_P.pak` →
`IMC_Merged_Mod.7z`). `user:pass@` is redacted from stdout/JSON/errors; only the real transfer URL
keeps it, so prefer `.env`/secret stores over literals on a command line.

To ship an already packed container byte-for-byte instead of rebuilding a compressed archive, use
`imc deploy <file> --verbatim --target <dir|url> [--name <base>] [--readme "<name>.md"]`: it uploads
the one direct regular-file operand byte-for-byte (no unpacking, repacking, extraction or
compression) with its own basename, or `--name <base>` renames it (the packed file's extension is
kept, default readme follows as `<uploaded>.md`). A readme beside the file (`<file>.md`,
`<file>.readme.md`, then `<file base>.readme.md`/`<file base>.md`/`.txt` and the folder fallback)
uploads as `<uploaded>.md` by default, or `--readme` names it (e.g. `<name>.md` ->
`Icarus server modpack - w<week>.MODPACKZ.md`); `--readme` only names an existing readme (it
never generates one). It refuses `--preset`/`--compress`/`--with-path`/`--with-ue4ss`/`--readme-detailed`,
and reports `origin: "verbatim"` with `summary.verbatim: true` in JSON.

To build the **small handler-deployable archive** from a built pak, use a deploy preset:
`imc deploy $pak --preset pak7z --name $name --readme "<name>.md" --target D:\web --json` writes
`<name>.MODPAK7z` (7z: `.pak` + `ue4ss/` components if any + readme) or `--preset pakz` for the
zip variant `<name>.MODPAKZ`. The modpak presets ignore `--with-path` (notice printed); an explicit
`--compress` overrides only the compression format and keeps the modpak suffix. `--preset pak`
(default), `7z` and `zip` keep the normal deploy behavior / compression; `--preset exmodz`
compresses zip as `<name>.EXMODZ` and keeps `--with-path`. Every compressed deploy archive also
carries a basic `.EXMOD` (`IMC_Merged_Mod.EXMOD`, rows `EndOfMod`; `--name` overrides the identity
base; sidecar author/version/week when present) at the archive root, except `exmodz` with
`--with-path` where it nests beside the pak/readme. `summary.preset` is present when `--preset`
was given. The handler prompt offers deploy to the single target or
download only (`[Y/d]`), and `Game/Server` or download only (`[G/s/d]`) when both targets are found.

Deploying an artifact that carries UE4SS component folders (a typed path, an extracted mod, a
downloaded container, or the newest packed pak with its side `ue4ss/Mods/` folder) is scriptable too: the
JSON summary carries `mods[].ue4ss: [{name, kind}]`, `ue4ss: [{name, kind, target, ok,
error?, removed?}]`, `core: {state, action, version, previousVersion, command, targets[]}` and
`coreAuto[]` actions. Local
game targets write `<Win64>\ue4ss\Mods\<Name>\` (or the ini `ModsFolderPath`); a local non-game target writes
`<target>\ue4ss\Mods\<Name>\` (or `<target>\Icarus\Binaries\Win64\ue4ss\Mods\<Name>\` with `--with-path`)
and mirror-prunes stale files (player `config.lua` kept; removals in `ue4ss[].removed`). Without
`--compress`, remote targets upload paks to the target root and components to `ue4ss\Mods\<Name>\`, or
with `--with-path` paks to `Icarus/Content/Paks/mods/` and components to
`Icarus/Binaries/Win64/ue4ss/Mods/<Name>/`. `--compress --with-path` nests paks under
`Icarus/Content/Paks/mods/` and components under `Icarus/Binaries/Win64/ue4ss/Mods/<Name>/` inside
the archive (without `--with-path`: paks at the root, components at `ue4ss\Mods\<Name>\`). Deploying a
bundle whose inner archives yield no `.pak`/component warns on stderr and reports
`mods[].skippedArchives` (deploy never repacks). **Local game/gameserver targets auto-install/update
the UE4SS core** before copying components: required version = `--with-ue4ss` → container
`core.version` → config pin `ue4ss_core_version` → `latest`; a matching managed install logs
`UE4SS enabled (<ver>)`, a missing/mismatched install is installed/upgraded/downgraded/repaired
(exit `2` when an unmanaged/partial core is refused and components are skipped, hint
`imc setup ue4ss latest --force`). Remote targets never install the core (`--with-path` +
`--with-ue4ss` uploads the verified core files under `Icarus/Binaries/Win64/...`). A direct
root-component folder or root-component archive
resolves as one component named from the folder basename or archive stem without IMM
`_P`/version/week suffixes (e.g. `DllPkgMod_P.zip` → `ue4ss\Mods\<Name>\` or `<Win64>\ue4ss\Mods\<Name>\`);
`data`/`_imc`/`ue4ss`/`ue4ss mods`/`_ue4ss_install`/loader folder/framework mod names and loader
files never deploy.
A remote target also prints the reminder that the server
host needs `imc setup ue4ss` (Lua/C++ add-ons such as mod 367 need UE4SS on the server and on
players). `--readme-detailed` includes the bold `⚠️ UE4SS is required — current UE4SS core
version: <v>.**` notice right below the title (version = `--with-ue4ss` → container `core.version` →
config pin → installed managed core → `latest`) and, for 2+ mods, ends with the raw `<modpack ... />`
tag after three newlines (sidecar tag wins; else the 2+-constituent `.modpack.json` recipe without
`id`); config `add_modpack_tag: false` omits the tag.

### 2.6 Set a scheduler task

Weekly, after the Friday content-update cutover:

```powershell
$script = 'C:\imc\sync.ps1'
$action = New-ScheduledTaskAction -Execute 'pwsh.exe' `
    -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$script`" -Apply -Deploy"
$trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Friday -At '18:30'
Register-ScheduledTask -TaskName 'imc sync' -Action $action -Trigger $trigger `
    -Description 'Update, repack and deploy Icarus mods after the weekly content update.' `
    -RunLevel Highest
```

`-RunLevel Highest` needs an elevated registration. The `schtasks` equivalent:

```powershell
schtasks /Create /TN "imc sync" /SC WEEKLY /D FRI /ST 18:30 `
  /TR "pwsh.exe -NoProfile -ExecutionPolicy Bypass -File C:\imc\sync.ps1 -Apply -Deploy" /F
```

A scheduled task runs with a different working directory; use absolute paths inside `sync.ps1`
(`$PSScriptRoot` is safe).

### 2.7 All together: `sync.ps1`

```powershell
# sync.ps1 - check first, act only with -Apply
param(
    [switch]$Apply,
    [switch]$Deploy,
    [int]$Week = -1
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'imc-helpers.ps1')

$list = Join-Path $PSScriptRoot 'mods.txt'
if (-not (Test-Path -LiteralPath $list)) { throw "missing mod list: $list" }

$state = Get-ImcSyncState
if ($state.Reasons.Count -eq 0) {
    Write-Host 'imc: in sync'
    exit 0
}
Write-Host ('imc: ' + ($state.Reasons -join '; '))
if (-not $Apply) { exit 10 }

# 1. game update -> refresh the cached game data first
#    (a plain `setup data` leaves a full dump; --force is for a forced re-dump)
$data = & $IMC data --json | ConvertFrom-Json
if ($data.update.check -eq 'available') {
    & $IMC setup data
    if ($LASTEXITCODE -ne 0) { throw "setup data failed ($LASTEXITCODE)" }
}

# 2. update + re-extract managed mods
$upd = & $IMC mods update all --json | ConvertFrom-Json
$updateRc = $LASTEXITCODE
if ($upd.summary.downloaded -gt 0) {
    & $IMC mods extract @($upd.summary.updatedMods)
    if ($LASTEXITCODE -ne 0) { throw "mods extract failed ($LASTEXITCODE)" }
}
if ($updateRc -eq 1) { throw 'every update download failed' }
if ($updateRc -eq 2) { Write-Warning 'some update downloads failed; continuing' }

# 3. one mergepack from managed + own mods
$packArgs = @('--modlist', $list, '--out', $state.Pak, '--json')
if ($Deploy) { $packArgs += '--deploy' }
if ($Week -ge 0) { $packArgs += @('--week', [string]$Week) }
$pack = & $IMC @packArgs | ConvertFrom-Json
if ($LASTEXITCODE -ne 0 -or -not $pack.ok) { throw "pack failed ($LASTEXITCODE): $($pack.error)" }

Write-Host "imc: pak $($pack.summary.pak)"
if ($Deploy) { Write-Host "imc: deployed $($pack.summary.deployed)" }
exit 0
```

Run it:

```powershell
.\sync.ps1                 # check only; exit 10 when action is needed
.\sync.ps1 -Apply -Deploy  # update, extract, pack, deploy
.\sync.ps1 -Apply -Deploy -Week 260
```

## 3. Bash

Bash needs `jq`. On Windows use Git Bash or WSL; paths are resolved the same way as the
PowerShell helper.

```bash
#!/usr/bin/env bash
# imc-helpers.sh
set -euo pipefail
IMC=${IMC:-imc}

resolve_imc_path() {
  local p=$1 base=$2
  if [[ $p = /* || $p =~ ^[A-Za-z]:[\\/] ]]; then
    printf '%s\n' "$p"
  else
    printf '%s\n' "$base/$p"
  fi
}

imc_paths() {
  local cfg
  cfg=$("$IMC" config --json)
  # gameMods is resolved by imc. app_temp_dir and its sub-folders stay
  # relative config values, so resolve that ladder here.
  local temp appdir
  temp=$(jq -r '.app_temp_dir' <<<"$cfg")
  appdir=$(dirname "$(command -v "$IMC")")
  temp=$(resolve_imc_path "$temp" "$appdir")
  TEMP_DIR=$temp
  DOWNLOADS=$(resolve_imc_path "$(jq -r '.downloads_dir' <<<"$cfg")" "$temp")
  EXTRACTED=$(resolve_imc_path "$(jq -r '.extracted_dir' <<<"$cfg")" "$temp")
  EXTRACTED_RAW=$(resolve_imc_path "$(jq -r '.extracted_raw_dir' <<<"$cfg")" "$temp")
  CONVERTED=$(resolve_imc_path "$(jq -r '.converted_dir' <<<"$cfg")" "$temp")
  PACKED=$(resolve_imc_path "$(jq -r '.packed_dir' <<<"$cfg")" "$temp")
  REPACKED=$(resolve_imc_path "$(jq -r '.pak_output_dir' <<<"$cfg")" "$temp")
  local gm mods
  gm=$(jq -r '.gameMods // ""' <<<"$cfg")
  if [[ -n $gm ]]; then
    GAME_MODS=$gm
  else
    mods=$(jq -r '.icarus_content_mod_path // ""' <<<"$cfg")
    if [[ -n $mods ]]; then
      GAME_MODS=$(resolve_imc_path "$mods" "$(jq -r '.icarus_content_path' <<<"$cfg")")
    else
      GAME_MODS="$(jq -r '.icarus_content_path' <<<"$cfg")/Paks/mods"
    fi
  fi
}

imc_sync_state() {
  imc_paths
  # v0.1.109+: `status --json` is the offline repack/deploy verdict.
  local st
  st=$("$IMC" status --json)
  REPACK=$(jq -r 'if .needsRepack then 1 else 0 end' <<<"$st")
  DEPLOY=$(jq -r 'if .needsDeploy then 1 else 0 end' <<<"$st")
  local reasons=()
  if (( REPACK )); then reasons+=("status: repack needed"); fi
  if (( DEPLOY )); then reasons+=("status: deploy needed"); fi
  if [[ $(jq -r '.game.check' <<<"$st") == available ]]; then
    REPACK=1
    reasons+=("a game update is available")
  fi
  local upd n
  upd=$("$IMC" mods update --json --simple)
  n=$(jq -r '.summary.updates' <<<"$upd")
  if (( n > 0 )); then
    REPACK=1
    reasons+=("$n mod update(s) available")
  fi
  PAK=$(jq -r '.pak.newest // empty' <<<"$st")
  [[ -n $PAK ]] || PAK="$REPACKED/IMC_Merged_Mod_P.pak"
  DEPLOYED=$(jq -r '.deployed.newest // empty' <<<"$st")
  REASONS=("${reasons[@]}")
}
```

### 3.1 Check if mods need repacking

```bash
#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "$0")/imc-helpers.sh"

imc_sync_state
if ((${#REASONS[@]})); then
  printf 'imc: %s\n' "${REASONS[*]}"
  exit 10
fi
echo 'imc: in sync'
```

### 3.2 Update mods

```bash
. ./imc-helpers.sh

cmp=$("$IMC" mods update --json --simple)
echo "updates: $(jq -r '.summary.updates' <<<"$cmp")  warnings: $(jq -r '.summary.warnings' <<<"$cmp")"

rc=0
res=$("$IMC" mods update all --json) || rc=$?
mapfile -t updated < <(jq -r '.summary.updatedMods[]?' <<<"$res")
if ((${#updated[@]})); then
  "$IMC" mods extract "${updated[@]}"
fi
(( rc != 1 )) || { echo 'every update download failed' >&2; exit 1; }
(( rc != 2 )) || echo 'warning: some update downloads failed' >&2

# free-account NexusMods updates need a human click in a visible browser (Windows/Linux only):
# add --nexusmods-allow-open when a person can answer the window; without it those items fail
# with an error naming the flag and rc is 1/2 (other updates still succeed).
rc=0
res=$("$IMC" mods update all --json --nexusmods-allow-open) || rc=$?
(( rc != 1 )) || { echo 'every update download failed' >&2; exit 1; }
```

### 3.3 Include own / custom / manually downloaded mods

```bash
cat > mods.txt <<'EOF'
# managed
Jimk_Teleporter
laanp-RealLevels
# own / manually downloaded
/mnt/d/mods/MyOwnMod
/mnt/d/mods/My Own Mod.zip
https://example.com/mods/AnotherMod.EXMODZ
EOF

"$IMC" --modlist mods.txt --out "$REPACKED/IMC_Merged_Mod_P.pak"
```

### 3.4 Create a mergepack and deploy

```bash
. ./imc-helpers.sh
imc_paths

"$IMC" --modlist mods.txt --out "$REPACKED/IMC_Merged_Mod_P.pak"
"$IMC" --modlist mods.txt --out "$REPACKED/IMC_Merged_Mod_P.pak" --deploy
"$IMC" --modlist mods.txt --out "$REPACKED/IMC_Merged_Mod_P.pak" --deploy --week

# or consume the pack document (v0.1.109+)
pack=$("$IMC" --modlist mods.txt --out "$REPACKED/IMC_Merged_Mod_P.pak" --deploy --json)
jq -e '.ok' <<<"$pack" >/dev/null || { echo "pack failed: $(jq -r '.error' <<<"$pack")" >&2; exit 1; }
echo "pak: $(jq -r '.summary.pak' <<<"$pack")  deployed: $(jq -r '.summary.deployed' <<<"$pack")"
```

### 3.5 Cron

```cron
# every Friday 18:30, after the content-update cutover
30 18 * * 5 APPLY=1 DEPLOY=1 /home/me/imc/sync.sh >> /home/me/imc/sync.log 2>&1
```

Use a lock so a slow run cannot overlap the next one:

```bash
exec 9>"$HOME/imc/.sync.lock"
flock -n 9 || { echo 'another sync is running'; exit 0; }
```

### 3.6 All together: `sync.sh`

```bash
#!/usr/bin/env bash
set -euo pipefail
APPLY=${APPLY:-0}
DEPLOY=${DEPLOY:-0}
WEEK=${WEEK:-}
LIST=${LIST:-$(dirname "$0")/mods.txt}
. "$(dirname "$0")/imc-helpers.sh"

imc_sync_state
if ((${#REASONS[@]} == 0)); then
  echo 'imc: in sync'
  exit 0
fi
printf 'imc: %s\n' "${REASONS[*]}"
[[ $APPLY == 1 ]] || exit 10

# 1. game update -> refresh cached game data (a plain `setup data` leaves a
#    full dump; --force is for a forced re-dump)
if [[ $(jq -r '.update.check' <<<"$("$IMC" data --json)") == available ]]; then
  "$IMC" setup data
fi

# 2. update + re-extract
rc=0
upd=$("$IMC" mods update all --json) || rc=$?
mapfile -t updated < <(jq -r '.summary.updatedMods[]?' <<<"$upd")
if ((${#updated[@]})); then
  "$IMC" mods extract "${updated[@]}"
fi
(( rc != 1 )) || { echo 'every update download failed' >&2; exit 1; }

# 3. one mergepack from managed + own mods
args=(--modlist "$LIST" --out "$PAK" --json)
[[ $DEPLOY == 1 ]] && args+=(--deploy)
[[ -n $WEEK ]] && args+=(--week "$WEEK")
pack=$("$IMC" "${args[@]}")
jq -e '.ok' <<<"$pack" >/dev/null || { echo "pack failed: $(jq -r '.error' <<<"$pack")" >&2; exit 1; }

echo "imc: pak $(jq -r '.summary.pak' <<<"$pack")"
[[ $DEPLOY == 1 ]] && echo "imc: deployed $(jq -r '.summary.deployed' <<<"$pack")"
```

Run it:

```bash
./sync.sh                 # check only; exit 10 when action is needed
APPLY=1 DEPLOY=1 ./sync.sh
APPLY=1 DEPLOY=1 WEEK=260 ./sync.sh
```

## 4. Notes for both shells

- Names with spaces are fine: pass each name as its own argument (PowerShell array splatting,
  Bash `"${updated[@]}"`).
- `--modlist` is the stable way to keep managed names and own paths in one place; it avoids
  command-line length limits for large sets.
- `--week` on a pack is the **deploy** subfolder. It does not change the merge base (that is
  `--data`, or the base ladder on convert: no flag = installed build).
- `mods update all` downloads; `mods extract` applies; the packer reads the extracted tree.
  Non-`--json` `mods update all` prints no comparison list: only the download lines and the final
  `[Update]` summary (warnings are counted there; use bare `mods update` or `--json` for the
  per-mod compare report).
- NexusMods free-account downloads need `--nexusmods-allow-open` (`-n`) on online `mods download
  <mod> ...`, `mods update <mod> ...`/`all`/`*`, or repack/pack with inputs (`imc <mod> ...`,
  `imc pack ...`), and a person at the visible browser window clicking Vortex / "Mod manager
  download" (Windows/Linux only; requires `nexusmods_apikey`; browser from config
  `nexusmods_browser=auto|chrome|edge|firefox`). Repack/pack download a missing mod automatically
  even without the flag (premium/API-key); the flag only gates the free-account browser click.
  Without the flag such a free-account download fails with an error naming it (no browser; exit
  1/2 via the normal rules, repack/pack exit 1) - scriptable runs can detect that from the exit
  code / failed record `error` and retry interactively. `@file:<fid>` /
  `@file:<glob>` / `@type:<value>` select the Nexus file; `mods update all` re-resolves the
  sidecar's remembered `nexusFileGlob`/`nexusFileType` against the new version's current files.
- Named `mods download/extract/update <names> --json` stream **one valid JSON document**: the
  `{"mods": [` opening line, one compact row per finished item, `,` lines between rows, closing
  top-level `ok`/`error`, and `"summary":` followed by the compact summary object on its own line.
  Every list summary carries `total`. `ConvertFrom-Json` / `jq` on the whole stdout parses the
  document; each item line is also valid JSON on its own. A forwarded non-Icarus
  `nxm://` success row is `{ok:true,error:null,name,archive:null,forwarded:true}` and the download
  summary gains `forwarded` only when > 0; failures carry `NXM_FORWARD_NO_HANDLER`,
  `NXM_FORWARD_INVALID_CACHE` or `NXM_FORWARD_FAILED`. `mods update all` streams the same compare
  document (the stream opens before downloads; `checkedAt` extra; `total` = expanded targets);
  `mods meta` stays a single-document summary; `convert` and `--verify` stream `targets` rows;
  `setup` streams `steps` rows with `details[]`; repack/pack stream object `mods` rows.
  `convert --json` records the resolved output (`format: "auto"` by default plus a per-table
  `channel` of `exmod`/`patch` and `copied: true` for carried payload), the resolved `diff` policy
  (`forward`/`2way`), and `--verify` accepts `patch`, `exmod` and `auto` folders (exit `2` names the
  mismatched table row or payload file).
- If `mods update` reports warnings (`not found in online repos`, locally patched), they are not
  failures; the mod stays in the pack as-is.
- `imc repos -s` (or `--simple`) prints only the repo URLs, one per line, never colored - pipe it
  straight into a script (`imc repos -s | ...`). `imc repos --json` stays the machine form
  (`{repos:[{url, type, typetitle, registries}], summary:{total}}`); the two do not combine
  (`-s --json` exits 1).
  The source list is the ordered `config.registries` array of `{type, url, name}` entries; a store
  value replaces the bundled list wholesale (`[]` = none). `imc setup repos` exits `3` only when the
  configured registries yield an EMPTY merged repo list - one unavailable source is tolerated while
  another entry still provides repos.
- `imc deploy` is the no-repack path: it uploads/copies a pak that is already built (or the newest
  one in `pak_output_dir`) to the game folder or to repeatable `--target` folders/URLs. Use it when
  the build is done and only the copy step failed or the target changed:
  `imc deploy <mod> --target <folder|url> [--preset <pak|7z|zip|pak7z|pakz|exmodz>] [--compress [7z|zip]] [--with-path] [--with-ue4ss [<version>]] [--json]` (`0` all, `1` none,
  `2` partial). Deploy presets: `pak` = default, `7z`/`zip` = compress keeping `.7z`/`.zip`,
  `pak7z` = 7z + `.MODPAK7z`, `pakz` = zip + `.MODPAKZ` (handler archives: `.pak` + `ue4ss/` +
  readme; ignore `--with-path`), `exmodz` = zip + `.EXMODZ` (keeps `--with-path`); every compressed
  archive carries a basic `.EXMOD` (`IMC_Merged_Mod.EXMOD`, flat root; nested only for `exmodz` +
  `--with-path`); `--compress` overrides only the compression format and keeps the suffix; invalid
  preset exits `1`; `--preset` only with `pack`/`deploy`). `--verbatim` uploads one already packed file byte-for-byte instead (e.g. the built
  `.MODPACKZ` container + its paired readme via `--readme "<name>.md"`; no unpack/repack/compress;
  refuses `--preset`/`--compress`/`--with-path`/`--with-ue4ss`/`--readme-detailed`; `--name <base>` renames
  the upload keeping the file's extension, default readme `<uploaded>.md`). `--with-path` uses the game-root layout (`Icarus\Content\Paks\mods\` +
  `Icarus\Binaries\Win64\ue4ss\Mods\<Name>\`) inside the archive with `--compress`, or nested under
  the target folder without it (a local game target keeps paks flat and components in
  `<Win64>\ue4ss\Mods\<Name>\` and auto-installs/updates the core).
  `ftp://`/`ftps://` uploads trust the server certificate by default (self-signed/expired mod
  servers); add `--secure` to verify it. On `ftp(s)`/`dav(s)` targets rclone is tried first when
  installed (`copy` for a whole UE4SS component/core folder with `--transfers`/`--checkers`,
  `copyto` for paks/readmes, `--size-only` skips files already equal so retried uploads continue
  with the missing ones), then Cyberduck CLI (`duck -e overwrite --upload <dir>/ <folder>
  --parallel`) as the first fallback, then native curl (folder uploads run parallel curl
  processes). A failed upload waits 10 s then retries up to 10 times
  (`IMC_DEPLOY_RETRIES`/`IMC_DEPLOY_RETRY_DELAY_MS`/`IMC_DEPLOY_PARALLEL` tune it).
  Mapped cloud schemes (`s3`, `b2`, `azure`/`azureblob`, `smb`/`cifs`, `swift`, `gcs`/`gs`/
  `googlecloudstorage`, `qingstor`, `onedrive`, `dropbox`, `drive`/`googledrive`, `pcloud`, `mega`)
  try rclone first (URL `user:pass@` and query parameters become rclone backend options), then
  Cyberduck CLI (`duck`); unmapped schemes need Cyberduck CLI (`imc setup duckcli`). `imc setup
  rclone` prints why/how to install the recommended rclone upload helper (also reported at the end
  of `setup all`), and
  `imc setup rclone now` downloads the pinned rclone release into `rclone_dir` (`<rclone_dir>/rclone(.exe)`,
  reused when its version matches the pin); `imc deploy` then uses a PATH rclone first and the
  cached copy under `rclone_dir` second.
- `imc pack <mods> --type <t>` (or `--preset <name>`) is the container path for a distribution
  pipeline: same merge, no `.pak`, no deploy. One of `--type`/`--preset` is required; `--type`
  (`exmod`/`mixed`/`minimal`/`none`/`patch`/`bundle`; content and layout) and
  `--preset <jkimm|cfimm|slimm|imcmm>` (aliases `exmod`/`patch`/`bundle`/`modpack`, see above) are
  both optional when the other is given, and `--container <exmodz|zip|patchzip|bundlezip|modpackz|patch7z|7z>`
  picks only the envelope (defaults `exmod` → `.EXMODZ`, `patch` → `.patch.zip`, `mixed`/`minimal`/`none` →
  `.MODPACKZ` (7z), `bundle` → `.bundle.zip`; `modpack7z`/`.MODPACK7z` is removed; 7z envelopes
  try installed 7-Zip first with the embedded 7z wasm fallback, and
  `archive_backend="native"` requires 7-Zip, missing exits `3`; a legacy zip `.MODPACKZ` is
  sniffed by magic bytes, still read as zip, and repacks + deploys like a 7z `.MODPACKZ` on a
  handler modpack trigger). `--out` ending in `\` or `/` is a
  directory (`<name><container-ext>`); any other `--out` is a file kept verbatim (container ext
  appended only when the basename has none; a disagreeing ext warns). Exit `1` = usage, `3` =
  merge/expressibility/7-Zip/write failure. Its document is the streamed `mods` rows (objects) +
  `ok`/`error` + nested `summary: {type, name, container, containerType, ext, entries, bytes,
  backend, durationMs, withData, week, delta, ue4ss[], core, total, warnings[]}` (not the repack `pak`
  document).

## 5. MCP clients (AI agents)

`imc start mcp` serves the CLI as an MCP server over **Streamable HTTP** (`POST
http://127.0.0.1:7331/mcp` by default); `imc start mcp-stdio` is the same protocol surface over
stdio (opt-in, for clients that cannot speak HTTP). Both expose typed tools for every command
surface plus `imc_run` for an arbitrary argv. Register the server once with the client; the client
then calls tools instead of composing shell lines. Repacks go through `imc_pack`; the container
command has its own `imc_pack_container` tool (`mods`, `type` or `preset`, `container`, `name`,
`withData`, `out`, the merge flags). Both accept `nexusmodsAllowOpen` (`--nexusmods-allow-open`,
browser click for free-account NexusMods downloads in the automatic online fallback; premium/API-key
downloads work without it). For direct URLs, request/response payloads and
runnable curl / JavaScript `fetch` examples see
[`APIENDPOINTS.README.md`](APIENDPOINTS.README.md).

```jsonc
// OpenCode - remote Streamable HTTP (start `imc start mcp` yourself first)
{
  "mcp": {
    "imc": {
      "type": "remote",
      "url": "http://127.0.0.1:7331/mcp",
      "enabled": true
    }
  }
}
```

```jsonc
// OpenCode - stdio (the client launches the server)
{
  "mcp": {
    "imc": {
      "type": "local",
      "command": ["bun", "<checkout>/app/imc.ts", "start", "mcp-stdio"],
      "enabled": true
    }
  }
}
```

```jsonc
// Claude Desktop / generic mcpServers
{ "mcpServers": { "imc": { "command": "imc", "args": ["start", "mcp-stdio"] } } }
```

- Replace `<checkout>` with the path to the imc checkout (`bun` accepts forward slashes); the
  `imc` command form works once the binary is on `PATH`.
- **Endpoint config**: `mcp_http_host` (default `127.0.0.1`, localhost only) and `mcp_http_port`
  (default `7331`, `0` = OS picks) select the Streamable HTTP bind; `--host <ip>` / `--port <n>`
  override them for one run (e.g. `imc start mcp --host 0.0.0.0 --port 8100`). `--port` takes an
  integer `0-65535`; `mcp-stdio` refuses both flags (no HTTP endpoint). The bound URL is logged to
  stderr. `0.0.0.0` exposes it with **no authentication**. The endpoint path is always `/mcp`.
- **HTTP shape**: a JSON-RPC request returns `application/json`; a notification returns `202` with
  no body; `GET`/`DELETE` return `405` (`Allow: POST`). A foreign `Origin` is `403`, a non-JSON
  body `415`, malformed JSON `400 -32700`, and an unsupported `MCP-Protocol-Version` `400`.
- **Sandbox the session**: pass `-c <overlay.json>` after `start mcp` / `start mcp-stdio` (it is
  forwarded to every tool call). Relative dirs resolve from the client's working directory, so an
  absolute overlay is the reliable choice.
- **Every result is the real CLI**: `structuredContent` carries `{ok, exitCode, command, data}` when
  stdout is JSON; `isError` mirrors a non-zero exit. Whole-document stdout (including the streamed
  `{"mods": [...]}` / `{"steps": [...]}` documents) comes back as one parsed object; the legacy
  NDJSON fallback turns any remaining multi-line stream into an array.
- **No interactive tools**: `--edit` is refused and `help`/`ai` always run with `--no-wait`;
  `help --prompts` is read-only and safe (the MCP tool exposes it as `prompts:true`). Use the
  normal terminal for a human edit pause.
- Resources `imc://docs/commands`, `imc://docs/examples`, `imc://docs/automation` and
  `imc://docs/faq` expose the local READMEs to the client.

## License and third-party notices

`imc` is MIT-licensed. Third-party code and code ported or derived from a third-party source -
including the Apache-2.0 **CrystalFerrai/IcarusModManager** `cfp` patch channel - are listed with
their copyright notices and full license texts in
[THIRD-PARTY-NOTICES.md](https://github.com/BananaAcid/icarus-mod-cli/blob/main/THIRD-PARTY-NOTICES.md).
`LICENSE` and `THIRD-PARTY-NOTICES.md` ship with every release.
