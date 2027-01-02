# imc — command reference

Every command, its positionals, its flags and its defaults. For worked end-to-end examples see
[`EXAMPLES.README.md`](EXAMPLES.README.md); for scheduled runs and shell recipes see
[`AUTOMATION.README.md`](AUTOMATION.README.md); for workflows, mod formats and troubleshooting see
[`FAQ.README.md`](FAQ.README.md); for the MCP HTTP/stdio API (URLs, JSON-RPC payloads, curl and
JavaScript `fetch` clients) see [`APIENDPOINTS.README.md`](APIENDPOINTS.README.md). `imc --help`
prints the same surface in one screen, and `imc --help <command|--option>` prints only that entry
(see [Global options](#global-options)).

`imc` below means the installed executable (`imc.exe`). From a source checkout use
`bun imc.ts` with the same arguments. Always quote arguments that contain `&` (signed URLs);
signed values are redacted in output.

Bare `imc` (no arguments) prints the full usage screen and exits `0` (same as `imc --help` with no
topic). When a `DO_SETUP` file sits next to the binary or `IMC_DO_SETUP` is set, bare `imc` instead
runs the desktop first-run flow: for the first bare start of a version it shows info, runs
`setup all` plus any extra setup step names listed in the file / env, then records the version in
`<app_temp_dir>\run.json`; later bare starts offer a newer `imc update` release and run
`setup repos` + `setup mods`. Normal invocations with arguments never trigger it. See
[`FAQ.README.md`](FAQ.README.md) § 2.1 for the desktop `_setup.zip` variant (e.g.
`imc-windows-x64_setup.zip`).

## JSON, streaming and progress

- `--json` / `-j` is accepted on **every** command. stdout is machine-only; human progress,
  warnings and errors go to **stderr**.
- **General layout** (see [`JSONOUTPUT.README.md`](JSONOUTPUT.README.md) for the full contract and
  worked examples): every command's stdout is one valid JSON document. Multi-item commands stream
  it with the domain list first (`{"mods": [`, `{"deployed": [`, `{"targets": [` or `{"steps": [`),
  one compact JSON row per line with a line containing only `,` between rows, then optional
  top-level extras (e.g. `checkedAt`), `"ok"`, `"error"`, and `"summary":` followed by the compact
  summary object alone on its own line.
  - Rows start `ok`, `error` (`null` or `[kind, "SOME_MSG_KEY", "msg"]`; kinds `warning`/`error`/
    `abort`), `name`, then payload fields. Pack/repack rows are objects too
    `{ok, error, name, dir, originInput, sourcePakPath?}`; `setup` step rows are
    `{ok, error, name, details}` where `details` is the string list of human lines logged while
    that step ran.
  - `ok` and `error` stay top-level closing keys, separate from `summary`. `error` is `null` or an
    abort triplet `["abort", "SOME_MSG_KEY", "msg"]`. The nested `summary` holds counts, flags and
    metadata; it never repeats the item list or per-item messages. Every list summary carries
    `total` (the number of rows/targets/steps/operands; `mods update` reports the checked `total`
    next to the emitted `shown`).
  - The summary object line is independently valid JSON, so the document can be consumed row by row.
  - Streamed commands: `mods download`/`extract`/`update` (named, bare, and `all`), local listings,
    `mods` list/search, `deploy`, `convert`/`convert --verify`, pack/repack (object `mods` rows),
    and `setup <target>`.
- **Single-document summary commands**: `repos` (compact), `mods meta` (list and write),
  `mods pin`/`unpin`, `unpack`, and early convert aborts emit one pretty JSON document with nested
  `summary` (action ones also carry `ok`/`error`; info ones do not add them). Their summary object
  is inline in the pretty document rather than on a standalone line.
- **Single-document info commands (no `summary` wrapper)**: `config`, `week`, `status`, `data`,
  `game updates`, `update`, `help --json` and `help --prompts --json` print their own whole JSON
  document; their shapes are listed per command below.
- **AI help session**: `imc help --json` / `imc ai --json` prints one session document. `--json`
  implies `--no-wait` here: no pause, no signal files, no AI launch (see below).
- A failed `--json` run still leaves a parseable document on stdout: an active streamed document is
  closed with the abort summary (`COMMAND_ABORTED`) or its own documented abort key; an
  unexpected top-level error emits `{ok:false, error:["abort","COMMAND_ABORTED","<message>"],
  summary:{}}`.
- On an interactive TTY (stdin, stdout and stderr all real non-dumb terminals, and not `--json`) a
  throttled progress **block** is written to **stderr** only. Disable it with
  `--no-progress` or `IMC_NO_PROGRESS=1`. It never affects JSON or redirected/piped output: a
  `--json` run (even in a terminal), redirected stdout/stderr or a non-TTY stdin stays silent. The
  block is two rows - `Downloading <what> (<total> MB)` over a 30-cell bar with `written/total MB`,
  `speed MB/s` and `elapsed h:mm:ss` (a pip/uv-style display, updated every 250 ms); each update
  redraws the block in place in ONE stderr write (cursor-up + overwrite, no erase-first blank frame)
  and the block is erased only right before real output. Streaming downloads use it for live byte counts (`Downloading "<name>"
  (140.0 MB)`), because the per-name report lines are buffered until each download finishes. The
  `setup` installers (`setup opencode now`, `setup rclone now`, `setup 7zip`, `setup repak`, `setup unrealpak`,
  `setup ue4ss latest`/`<version>`), `imc update` and `setup wiki` share the same helper
  (`Downloading OpenCode <ver>`, `Downloading rclone <ver>`, `7-Zip <ver>`, `7-Zip 7zr.exe`, `repak <ver>`, `UnrealPak`,
  `UE4SS <ver>`, `imc <version>`, `wiki <file>`). The same gate drives the transient compress bar
  (`imc pack`/`repack` 7z/zip writes) and upload meter (`imc deploy` rclone `--stats-one-line` or duck
  stdout rows, or curl stderr rows - plus one shared batch bar summing all files when the curl
  fallback uploads a folder in parallel); the `Uploading <what> (<total> MB)` row appends a dim
  italic `[rclone]`/`[duck]`/`[curl]` driver tag (plain `[driver]` under `NO_COLOR`). Those
  redraw in place the same way, are cleared only right before real output (not after an upload
  step) and never appear when piped or under `--json`.
- **NexusMods browser notices**: with `--nexusmods-allow-open`, stderr gets live credential-free
  notices `Opening NexusMods in <Browser>: <url>`, then a blank line, the expected-action block
  (`What to do in the browser:`, `  1. Log in to NexusMods ...`, `  2. Click "Mod manager
  download" ... (or Vortex ...)`, the capture/cancel hint), another blank line, and
  `<id>: captured nxm link for file <fid> (<fileName>) - closing <browser>, downloading`; the TTY
  progress block is cleared before the browser opens and resumes afterwards. Colors (only on an
  interactive stderr TTY, shared `isColorEnabled` gate: `NO_COLOR` wins, `FORCE_COLOR` forces,
  non-TTY plain): info notices and the opening/captured-link lines are yellow; the expected-action
  block has a yellow heading and yellow numbering, cyan key phrases (`Log in to NexusMods`,
  `"Mod manager download"`, `Vortex`), plain body text and a yellow hint readable on dark
  terminals. Only error messages use red/orange/reddish colors; notices are written via
  `process.stderr.write`, never Bun's red `console.error`. Ignored browser links are reported as
  `ignored browser link: <reason> - <link>` only in debug mode (`--debug` / `IMC_DEBUG`), with
  `key`/`expires`/`user_id`/tokens/signatures redacted to `***`; a click on the wrong file always
  prints the guidance line. Only `nxm://` navigation events are considered, so normal page loads
  are ignored silently. No nxm `key`/`expires` or Nexus API key is ever printed, stored or written
  to a sidecar.
- **Normal download summary**: a non-`--json` `mods download`/`mods update` run ends with a blank
  line then `Downloaded mods: <names>` (or `Downloaded mods: (none)`), green on full success and red
  when anything failed or nothing was downloaded (shared TTY/`NO_COLOR`/`FORCE_COLOR` gate, plain
  when piped). Handler-URI (`imc://`/`nxm://`) runs keep their single handler result line below.

Exit codes: `0` success, `1` total failure/usage error, `2` partial batch, `3` setup/pack failure.

## Human output markers

The human output of the action commands starts every non-empty line with ONE leading `[Tag] `
marker (blank lines stay blank). Error lines (stderr) add `[ERROR]`: `[Tag] [ERROR] rest`, with
`[ERROR]` and the message in bold bright red. Warning lines (stderr) add `[WARNING]` instead:
`[Tag] [WARNING] rest`, bold yellow, with a redundant `Warning: ` / `WARNING: ` prefix dropped.
Setup info-only blocks (hints/status texts that point at a separate subcommand) put `ℹ️` after
the tags on the first non-empty line and paint the message text bold cyan, e.g.
`[Setup] [autocomplete] ℹ️ shell completions are not installed by setup all - install them with: imc setup autocomplete <shell>|all`.
The plain text always carries the markers; colors are added only through the shared color gate
below.

| command | marker |
| --- | --- |
| repack / merge (`imc <mods…>`, `--modlist`, `--deploy`), `imc pack` | `[Pack] [ACTION] text` and `[Mod  x/N] [ACTION] text` (the structured pack/merge log; continuation lines stay indented). Other console lines inside a pack flow get `[Pack] [INFO\|WARN\|ERROR] text`, and top-level `imc pack` errors (e.g. an unknown flag) get `[Pack] [ERROR] text` (e.g. `[Pack] [ERROR] Unknown flag: --bogus`) |
| `imc deploy` | `[Deploy] text` (e.g. `[Deploy] finished OK - all 1 upload(s) succeeded`); stderr errors are `[Deploy] [ERROR] rest` |
| `imc mods extract <names>` | `[Extract] text`; errors are `[Extract] [ERROR] rest` (e.g. `[Extract] [ERROR] No downloaded file found for: ...`) |
| `imc mods download <names>` | `[Download] text` for the closing summary and `[Download] [Mod  i/N] text` for each mod's lines/prompt (counter padded to the width of `N`, e.g. `[Download] [Mod 1/2] Downloading ...`, `[Download] [Mod  2/12] ...`); errors are `[Download] [ERROR] rest` or `[Download] [Mod  i/N] [ERROR] rest` inside an item |
| `imc mods update all` / `imc mods update <names>` | `[Update] text` (incl. the closing `[Update] <n> checked, ...` summary) and `[Update] [Mod  i/N] text` on every line of each downloaded item (`N` = update candidates for `all`, operand names for named update); errors are `[Update] [ERROR] rest` or `[Update] [Mod  i/N] [ERROR] rest` inside an item |
| `imc convert` | `[Convert] text` (`base:`, `diff:`, `output:` labels stay after the tag: `[Convert] diff: forward ...`); lines written to stderr (e.g. the `base:`/`diff:` notes and `carried ... payload file(s)`) are errors: `[Convert] [ERROR] base: ...` |
| `imc convert --verify` | `[Convert] [Verify] text`; errors/notes on stderr are `[Convert] [Verify] [ERROR] rest` (there is no standalone `[Verify]` tag) |
| `imc setup <target>` | `[Setup] [<target>] text` (e.g. `[Setup] [repak]`, `[Setup] [registry.json]`, `[Setup] [specs]`); warnings are `[Setup] [<target>] [WARNING] rest`; errors are `[Setup] [<target>] [ERROR] rest`; info-only blocks (e.g. `setup ue4ss` status, `setup opencode`/`setup rclone` instructions, `setup autocomplete`/`wiki`/`nxm-handler` hints) put `ℹ️` after the tags on their first non-empty line and paint the message text bold cyan |
| `imc setup all` | each step logs `[Setup] [<step>] text`; the closing/fingerprint lines are `[Setup] [all] text`; warnings are `[Setup] [<step>] [WARNING] rest`; errors are `[Setup] [<step>] [ERROR] rest`; info-only step blocks (autocomplete, wiki, nxm-handler, rclone, duckcli, opencode, uassetapi, engine fingerprint) put `ℹ️` after the tags on their first non-empty line with the message text bold cyan |

- The historical module prefixes (`Deploy:`, `Download:`, `Extract:`, `Update:`/`Update all:`,
  `Setup:`, `Setup <name>:`, `Setup all:`, `convert:`, `convert verify:`, ...) are replaced by the
  active tag/sub at the write; `convert verify:` lines become `[Convert] [Verify] ...`,
  `Setup <step> failed:` becomes `[Setup] [<step>] failed: ...`, and
  `Setup repos sources:` / `Setup repo registries:` become `[Setup] [repos] sources: ...` /
  `[Setup] [repos] repo registries: ...`.
- Error lines (`console.error` inside a command scope, always stderr) are `[Tag] [ERROR] rest`
  (or `[Tag] [ERROR]` when empty). `[ERROR]` and the message are bold bright red when stderr
  color is on; the tag keeps its palette color, and ANSI already in the message is stripped.
  Lines that already carry a structured pack-log action (`[Pack] [ERROR] ...`,
  `[Mod x/N] [CONFLICT] ...`) keep their existing markers/colors. Top-level errors (e.g. a
  parser-rejected flag before dispatch) use the command's root tag: `[Pack] [ERROR] Unknown flag:
  --bogus`; not-eligible commands keep their old error text.
- Warning lines (`console.warn` inside a command scope, always stderr) are `[Tag] [WARNING] rest`
  or `[Tag] [sub] [WARNING] rest`, bold yellow; a `Warning:`/`WARNING:` line written through
  `console.error` renders the same way instead of `[ERROR]`, and the redundant prefix is dropped.
  Inside a Pack flow `console.warn` keeps the structured `[Pack] [WARN] rest` fallback.
- Setup info-only blocks (`setup autocomplete`/`wiki`/`nxm-handler` hints, `setup rclone`/`duckcli`
  and `setup opencode` instruction/status texts, `setup uassetapi`, `setup ue4ss` status, the
  `setup all` engine fingerprint) are `[Setup] [<sub>] rest` with only the message text bold
  cyan; the first non-empty line reads `[Setup] [<sub>] ℹ️ rest` and blank lines stay blank.
  Outside a command scope or under `--json` the raw legacy `Setup <x>:` lines are unchanged.
- Colors (marker text, plus `[ERROR]`/`[WARNING]` + message on stderr lines and the message text
  of info-only blocks; the rest of a non-error/non-info line keeps its own colors/plain text):
  `[Pack]` and `[Convert]` bold blue, `[Deploy]` and `[Setup]` bold green, `[Extract]` and every
  `[Setup] [<subcommand>]` (incl. `[Setup] [all]`) bold yellow, `[Download]`, the `[Mod  i/N]`
  sub-marker of `[Download]`/`[Update]` and the `[Verify]` sub-marker of `[Convert] [Verify]`
  bold cyan, `[Update]` bold magenta, `[ERROR]`/error text bold bright red, `[WARNING]`/warning
  text bold yellow, info-block message text (incl. `ℹ️`) bold cyan; unknown tags/sub-markers
  stay plain. Stripping ANSI reproduces the plain line exactly. The gate is per stream: log/info
  lines follow the stdout gate, warning/error lines follow the stderr gate.
- **Not tagged** (deliberately unchanged): `imc unpack`, `mods meta all`, listing/search/table
  commands, bare `imc mods update` (compare table), `setup autocomplete --show` (pure script on
  stdout), `start`, `help` and self-update (`imc update`). Markers never appear under `--json`:
  JSON fields stay raw, human stderr lines keep their legacy module text unmarked (e.g.
  `Deploy: ...`, `Setup <step>: ...`, `convert base: ...`), and setup step `details[]` holds the
  raw lines logged while the step ran. Under `--json` a named `mods download` or named
  `mods update` keeps raw `Downloading ...` lines without the `[Mod  i/N]` counter. Deploy examples elsewhere in this file that quote the raw
  `Deploy:` text describe that `--json` stderr form; in human text mode those lines render as
  `[Deploy] ...` / `[Deploy] [ERROR] ...`.

## AI help session (`imc help` / `imc ai`)

```powershell
imc help|ai [<question>] [--no-wait] [--editid <setid>] [--prompts] [--json]
```

`imc help` and `imc ai` are the **AI help session**. They are **not** the CLI help: `imc --help`,
`-h` and `-?` print the usage screen (optionally filtered: `imc --help <command|--option>`). The session writes a path-aware prompt and pauses, like
`--edit`:

- `prompt.<id>` — the full help prompt;
- `prompt_data.json.<id>` — machine-readable session data;
- `continue.<id>` / `cancel.<id>` — signal files (wait mode only);

all under `edits_dir`. Press `e` to launch a configured AI agent with the prompt (working
directory = your current directory); any other key continues, ESC/Ctrl+C cancels.

| input | meaning |
| --- | --- |
| (none) | write the prompt and pause (`e` = launch AI, `s` = show a hidden prompt, ESC/Ctrl+C = cancel) |
| `<question>` | optional free text (quote it: `imc help "why does my pack crash?"`); every bare word after the keyword is joined into the question and answered first |
| `--no-wait` | write the files, print their paths, exit `0`; no pause, no signals, no AI launch |
| `-j`, `--json` | implies `--no-wait`; one session document on stdout, no editing or launching |
| `--editid <12hex>` | enforce the session id (tests/watchers); valid without `--edit` for this command |
| `--prompts` | print the prompt catalog (key, purpose, placeholders, text + the override files) and exit `0`; no session, no pause |
| `-c`, `--config <file>` | config overlay for this run (tests/sandboxes) |
| `--no-progress` | accepted, no effect |

- **Rejected, not ignored**: pack/convert/setup/mods flags (`--deploy`, `--week`, `--out`,
  `--force`, `--edit`, ...), a `-`/`--modlist` mod input, and `--no-wait`/`--editid`/a question
  together with `--prompts` (the catalog never opens a session).
- **Exit codes**: continue `0`; cancel `1`; choosing `3` in the no-AI menu `0`; `--no-wait` /
  `--json` success `0`; validation errors `1`.
- **No AI harness**: a TTY prints the OpenCode install/setup instructions and a menu (`1` opens
  the docs/install page, `2` repeats the instructions, `3` exits); a non-TTY prints them once and
  still uses the signal files. `imc` never installs a harness on its own (only the explicit
  `imc setup opencode now` command does). Harness detection and OpenCode CLI resolution are
  described under [AI agents and OpenCode](#ai-agents-and-opencode).
- **Docs are referenced, never inlined**: local absolute paths when the READMEs exist next to the
  app - and for the wiki doc `<app_temp_dir>\wiki\index.md` first (filled by `imc setup wiki`),
  falling back to the app/script/package dirs - otherwise their GitHub URLs. The prompt tells the AI
  to read the FAQ first, the wiki for binding contracts, and to get the command surface from
  `imc --help`.
- **Prompts are data**: every prompt (pack `--edit`, convert `--edit`, help) is a template in the
  packaged `prompts.json`; a user `prompts.json` in a Config-Location is deep-merged over it. The
  root `info` map documents each prompt's purpose and placeholders, and `--prompts` prints it.
  `prompt.<id>` is the only place the rendered prompt text lives. The prompt's `=== START ===`
  block tells the AI to use its question tool (not plain text) for the a/b/c/d next-step choice
  (analyze/fix, create/release, find the right command, debug with `--edit`) and wait for the
  answer; a supplied question is answered first.
- **Crash / mod-incompatibility diagnosis**: the prompt always carries the resolved `Icarus.log`
  locations for the configured install (game client and/or dedicated server, from the configured
  content root plus each client/server Steam appmanifest), the UE per-user default
  (`%LOCALAPPDATA%\Icarus\Saved\Logs\Icarus.log`) and the newest three `Icarus-backup-*.log`
  siblings, each with size/time. Move a server's Saved folder with `-UserDir=`/`-saveddirsuffix=`
  or its log with `-LOG=`/`-ABSLOG=`; when no file is found, the prompt tells the AI to ask for the
  exact path instead of guessing. `imc` never reads the log body - the launched AI does.

`--json` document: `{editId, promptFile, promptDataFile, imc, docs, week, paths, pakTools,
question, logs, harnesses}` (the constant `ok`/`kind`/`command`/`mode`/`waited` fields are not
emitted on stdout; `kind:"help"` stays only in the `prompt_data.json` file). `question` is the
joined free-text operand (`null` when absent). `logs` is `{detected, note, files:[{kind, origin,
installRoot, appid, path, exists, size, modified, backups }]}`. `docs` carries each document's
`source` (`local`/`url`), resolved `path` (local only) and always its `url`; it includes `wiki`.

`imc help --prompts --json` emits one catalog document instead:
`{schemaVersion, sources, prompts:[{key, what, placeholders, text}]}` (no `ok`/`command`/`mode`).
`sources` starts with `"<packaged prompts.json>"` and lists each user file that was merged.

## Global options

| flag | values | meaning |
| --- | --- | --- |
| `-h`, `--help`, `-?` | optional `<command\|--option>` | print the CLI help (the command reference); `imc help` is the AI help session. With a topic, print only the matching `Usage:` block(s) (command words match as a prefix, e.g. `pack`, `setup ue4ss`, `repack` for the bare `<mod>` entry) or `Options:`/`Filters` block(s) (flag token, e.g. `--force`, `-f`), keeping continuation lines; `--help=<topic>` is the same query as one token, and `-c`/`--config <file>` still applies the config overlay with the full screen. Unknown topic: exit `1`, stderr `Unknown help topic: <topic>` (or a `--json` error document `{ok:false, error:["abort","USAGE_INVALID","..."], summary:{}}`) |
| `-v`, `--version` | — | print the version |
| `-j`, `--json` | — | machine output (see above) |
| `--no-progress` | — | disable the interactive-TTY progress block on stderr (`IMC_NO_PROGRESS=1` does the same) |
| `-c`, `--config <file>` | JSON file | deep-merge a config overlay for this run only (never persisted; first occurrence wins) |
| `-d`, `--description` | — | with `imc mods` listings/search: show descriptions |
| `-r`, `--readme` | — | with `imc mods` listings/search: show READMEs |
| `-f`, `--filter <f>` | `field:value` | repeatable AND-filter for `imc mods`, repack and `unpack`; `field` = `name`, `author`, `version`, `week`/`compatibility`, `imageURL`, `readmeURL`, `description`, `files`, `filetype`, `id`, `registry`/`source`, `any`/`all`/`*`; comma = OR inside one filter; `/re/` or `/re/i` = regex; an empty value (or `<field>:` with nothing after it) is a no-op |
| `--files` | — | with `imc mods` list/search: also list every downloadable container id |
| `-i`, `--image` | — | with `imc mods "<search term>"` (text only, never with `--json`): print an inline Kitty/Sixel image under each matched row when the entry has an `imageURL`; unsupported terminals are a silent no-op; `IMC_IMAGE_PROTOCOL=kitty\|sixel\|off` forces the protocol |
| `-s`, `--simple` | - | bare `imc mods update`: keep only updates/warnings. A mods listing (`mods`, `mods <term>`, `mods download`/`mods extract` without names): hide the path/URL columns (`file:`, `modinfo:`, `repo:`). `imc repos` / `imc mods list`: print only the repo URLs. Refused with a named update/download/extract, and `--json` (JSON always carries every field) |
| `-n`, `--nexusmods-allow-open` | - | with online `mods download <mod> ...`, `mods update <mod> ...`/`all`/`*`, or repack/pack with inputs (`imc <mod> ...`, `imc pack <mod> ...`): allow a visible (never headless) Chrome/Edge/Firefox window for a free-account NexusMods download so the user can log in and click Vortex / "Mod manager download". Needs a NexusMods API key (checked before any browser opens); Windows and Linux only (macOS unsupported). Off: that item fails with an error naming this flag (no browser opens), other items continue, exit code `1` all failed / `2` partial. Repack/pack download a missing mod from the online repos automatically even without this flag (premium/API-key); the flag only allows the browser click for free-account 403s. Rejected on bare `mods update`, the no-name `mods download` listing, bare `imc`, `imc convert`, no-input `imc pack` and every other command. Browser choice: config `nexusmods_browser` = `auto` (default: Chrome, then Edge, then Firefox, first installed) or explicit `chrome`/`edge`/`firefox` (unknown values warn once and fall back to `auto`) |

ANSI color is decided by ONE gate for every colored surface (the `--help` screen, the `[Tag]`
human output markers, the ` | ` mod-listing rows, the `mods update` compare table and the
pack/merge log lines): `NO_COLOR` (any
value, even empty) disables it, `FORCE_COLOR` (any value except `0`/`false`) forces it - even into
a pipe - and otherwise only an interactive TTY (`isTTY`, `TERM` not `dumb`) gets color; the
`[Tag]`/`[ERROR]` markers are gated per stream (stdout for log lines, stderr for error lines). A
piped/redirected run stays plain and byte-identical unless `FORCE_COLOR` overrides it, `--json`
never carries ANSI, and `imc --help` documents all four knobs in its `Environment:` block.

Syntax highlighting takes the program name from `package.json` `binName`; in usage lines the first
command word after it is highlighted too (`imc setup` colors `setup`, while `imc <mod>` and
`imc "<search term>"` stay uncolored).

The ` | ` rows of the non-JSON mod listings (`imc mods`, `imc mods <term>`, `imc mods download`,
`imc mods extract`, and the `mods meta`/`mods pin` identity rows) follow the same gate: section
keywords are underlined, each value keeps its role color, and the `|` is gray. The `mods update`
compare table is fixed-width and only tints its changed version part.

## repack / merge

```powershell
imc <mod> [<mod> ...] [--out <dir|pak>] [--deploy] [-f <f> ...] [--nexusmods-allow-open|-n] [--json]
```

Pack one mod, or merge several into one pak. Inputs are resolved in order; the later mod wins on
merge conflicts.

Output lines are tagged for long merges: `[Mod  x/N] [ACTION] text` for per-mod events,
indentation-matched continuation lines (`            [SCRIPT] ...` / `[DATA]` / `[INFO]`) and
`[Pack] [ACTION] text` plus 7-space continuations for global events (`[MERGE]`, `[WRITE]`,
`[PAK]`, `[DEPLOY]`). The plain text layout is identical without ANSI; colors follow the shared
gate above.

- **Data base**: the versioned game-data cache. With the default `use_data_directly=true` (and
  repak installed) it holds a marker plus only the tables the merge needs, extracted from
  `data.pak` on demand; a missing/stale direct-mode cache is prepared automatically when
  `data.pak` exists. An explicit `imc setup data` always leaves a real dump (it reuses a
  fingerprint-current full dump, otherwise it unpacks every table - a marker alone is not data).
  `use_data_directly=false` (or no repak) uses the legacy full dump, which must already exist
  (`imc setup data`); `imc setup data --force` always re-dumps (even in direct mode, and a fresh
  full cache is kept). `--data <dir>` uses an already-unpacked tree as-is.
- **Positionals**: `<mod> ...` — a bare name, a path to a `.pak`/`.exmodz`/`.modpackz`/`.zip`, a
  folder, an `http(s)` URL, or a `nexus://<domain>/<id>[@file:...][@type:...]` / `nxm://<domain>/mods/<id>[/files/<fid>]`
  link operand.
- **Online fallback**: a mod that is not available locally is downloaded from the online repos,
  extracted and packed automatically. Only a **true local miss** triggers it — an ambiguous local
  match (`Too many possibilities`), a typed non-container path, a `-f` filter miss, or a path-shaped
  token (`.\`, `..\`, any backslash, absolute path) never downloads. Unpinned merged-pack
  constituents fall back the same way; a pinned constituent never auto-downloads a different
  version. `nexus://`/`nxm://` operands are online-only; `@file:`/`@type:` selectors work as in
  `mods download`. A foreign-domain `nxm://` link (not `icarus`) is an error and is never forwarded.
  Premium/API-key downloads work without `-n`; a free-account NexusMods 403 without `-n` fails with
  the needs-flag error naming `--nexusmods-allow-open`. The local-miss report is deferred and
  printed only after the online attempt also fails.
- **Default output**: `pak_output_dir` from the config (relative values under `app_temp_dir`),
  as `<mod>_P.pak` for one mod or `IMC_Merged_Mod_P.pak` for a merge. A merged build also writes the
  merge-order `<pak base>.md` next to the pak (with the ⚠️ UE4SS notice, version = explicit version
  else config pin else installed managed core else `latest`, and for 2+ mods the raw
  `\n\n\n<modpack ... />` tag appended at the end unless config `add_modpack_tag` is `false`), and
  the merged in-pak `readme.txt` carries the same notice (non-modpack builds).
- **UE4SS side components**: detected component folders are carried to
  `<app_temp>/repack_build/<build>/ue4ss/Mods/<Name>/` and deployed on `--deploy` to
  `<Win64>/ue4ss/Mods/<Name>/` (or the ini `ModsFolderPath`), after the local game core is
  auto-installed/updated (required version: config pin `ue4ss_core_version`, else `latest`; an
  unmanaged/partial install is refused and the side components skipped, hint
  `imc setup ue4ss latest --force`).
- **JSON**: streamed `mods` document with one object row per input mod in final merge order
  `{ok, error, name, dir, originInput, sourcePakPath?}` (`sourcePakPath` is set only when a
  payload-only single-mod `.pak` input is copied as-is); closing `ok`/`error` and nested summary
  `{pak, deployed, week, engine, modpack?, total, warnings}` (`total` is the input count in the
  pack);
  `deployed` is `null` without `--deploy`. `engine` is the cached engine/pak fingerprint `imc
  status` reports; a `refuse` verdict also adds its reason to `warnings`. For a merge, `modpack` is
  `{mode, constituents[], patches?[], degraded[], unrecoverable[]}`: `mode` is
  `none`/`minimal`/`exmod`/`mixed`/`patch`, `patches[]` (patch mode only) lists every emitted
  CrystalFerrai document as `{file, kind: table|asset, target}`, `degraded[]` lists every table/asset
  the build could not make exactly reconstructible (`{table, status, producedBy[], reason}`), and
  `unrecoverable[]` names the tables the repack self-check expected but could not rebuild. A degraded
  merge still exits `0`. A failure closes the open stream with `ok:false`,
  `error:["abort","PACK_FAILED","<msg>"]` and summary `{pak:null, deployed:null, week, engine:null,
  modpack:null, total, warnings}`.
- **Container instead of a pak**: `imc pack <mod> ... --type <t>` runs this same merge and writes a
  distributable archive; see [pack](#pack-container-no-pak).

| flag | values | meaning |
| --- | --- | --- |
| `-o`, `--out <dir\|pak>` | directory or `.pak` | output directory, or an exact pak path (its base name is reused for the merged EXMOD and `.md`) |
| `--id <id>` | `owner/name`, `owner/`, `name` | owner-qualified id written to the merged `<base>.EXMOD` and `mod.info`. `owner/name` sets both parts, `owner/` replaces only the owner (name derived), bare `name` replaces only the name (owner from the ladder). Ladder: `--id` > env `IMC_MOD_ID_OWNER` > config `mod_id_owner` > OS user > `imc-convert`. An id that already carries an owner is preserved unless `--id` overrides it |
| `--deploy` | — | copy the resulting pak (and the merge-order `.md` for a merge) into the game mods dir; when UE4SS components are carried the local game core is auto-installed/updated first (required version: config pin, else `latest`; D-G1) and components go to the `ModsFolderPath` from `UE4SS-settings.ini` (D-G2), else `<Win64>/ue4ss/Mods` |
| `--week [<n>]` | integer | deploy into `w<n>`; bare `--week` uses the current content week |
| `--data <folder>` | folder | use an already-unpacked `data.pak` tree as the merge base for this run (used as-is; no on-demand extraction; the pack never creates it) |
| `--modlist <file\|->` | file or `-` | add inputs from a file/stdin (repeatable, expanded at its position; blank/`#` lines skipped) |
| `--force` | - | bypass merge safety errors (including payload conflicts and EXMOD dependency ordering) |
| `--force-uassets` | - | same, only for cooked asset binaries; the later mod wins |
| `--force-reorder` | - | reorder the inputs so every EXMOD `.dependencies[]` entry is merged first |
| `--merge-uassets` | - | merge overlapping cooked assets as Actor deltas instead of aborting (config `merge_uassets=true` makes it the default) |
| `--recoverable [false\|minimal\|exmod\|mixed\|patch]` | mode | merged output mode; bare = auto (`exmod` when every constituent is rows-only, else `mixed`; auto never picks `patch`). `false`/`none` = no recipe (IMM-identical, store-dependent), `minimal` (default) = recipe only, `exmod` = merged rows + per-mod EXMOD rows under `_imc/`, `mixed` = full self-contained per-mod folders (offline rebuild), `patch` = the working merged pak plus a flat CrystalFerrai patch set at the content root (explicit only). See the mode matrix below |
| `--recover-data-only` | - | `exmod` repack only: rebuild from the shipped EXMOD rows, never the mod store/folders (refused with `--recoverable patch`) |
| `--edit [<id>]` | 12-hex id | pause before the merge (pack) or after the output is written (convert); write `continue.<id>`/`cancel.<id>` under `edits_dir` |
| `--editid <setid>` | 12 hex | enforce the edit session id (companion of `--edit`) |
| `-n`, `--nexusmods-allow-open` | - | allow the visible NexusMods browser for a free-account download during the automatic online fallback (needs an API key; Windows/Linux only; `is only valid with ... repack/pack with inputs`); without it a free-account 403 fails with the needs-flag error and no browser opens |

The `--edit` prompt (pack and convert) and the AI help prompt are all templates in the packaged
`prompts.json`, user-overridable through a Config-Location copy. `imc help --prompts` lists every
prompt with its purpose and placeholders; the help prompt's DEBUGGING section explains the handoff
(`imc <mod> --edit` → `e` → edit → continue → `imc <mod> --out <dir> --json` verifies before deploy).
The convert prompt runs after the output exists and carries the output folder, the
`convert-report.md` path and the per-target table.

### AI harnesses and OpenCode

`config.harnesses` drives the `e` launch in `--edit` and `imc help`: an ordered list of
`{ name?, detect?, cmd }` entries.

- **`cmd`** is a command template with `{prompt}` (the full multi-line prompt, passed as ONE argv
  element - no shell) and `{prompt_file}`; a template without a placeholder gets the prompt appended
  last. A string array (or a standalone `&&`) chains commands in order and stops at the first
  failure - `["kimi -p {prompt}", "kimi --continue"]` seeds the Kimi session headlessly, then
  attaches its TUI. Quote a token that must keep a space inside its template.
- **`detect`** decides whether the harness is installed: `true` = always passes (no check),
  `false` = ignored/never detected, a command template string = run through the shell (exit `0` =
  installed), absent/`null` = default `<first cmd token> -v`. An empty or invalid `detect` warns
  and falls back to the default. Detect commands use shell-compatible quoting (cmd, PowerShell and
  bash) because they run through a shell, unlike launches. `Mini SWE Agent` ships with
  `"detect": "mini --help"`.
- **`<fix:opencode>`**: a standalone token in `cmd` (or `detect`) is replaced with the resolved
  OpenCode CLI path and the entry's `detect` is forced `true`. Resolution order: the internal
  instance installed by `imc setup opencode now` in `config.opencode_dir` (`opencode.exe` on
  Windows, `opencode` elsewhere; existence only, never spawned), then the Windows desktop bundle
  `%LOCALAPPDATA%\Programs\ai.opencode.desktop\resources\opencode-cli.exe` (existence only, never
  spawned), then `opencode-cli` on PATH, then legacy `opencode` on PATH and
  `~/.bun/bin/opencode(.exe)` verified by running `<path> -v` through the shell (exit `0` + semver).
  If the desktop app folder exists but its CLI binary is missing, a warning is printed once and
  OpenCode stays unresolved - the desktop GUI shim `opencode` is never probed or launched. With no
  resolved CLI, `<fix:opencode>` entries get `detect: false`. Non-Windows platforms use the
  internal instance and the PATH candidates. Launching the internal binary also forces
  `--standalone` (unless the template already has `--standalone` or `--server`) and injects
  `OPENCODE_CONFIG_DIR=<opencode_dir>/config`, so its local preconfigured model/permissions apply
  to a private server instead of OpenCode's shared background service; global config is never
  needed or modified.
- **`IMC_HARNESS_CMD`**: set it to one JSON object
  `'{"name":"","detect":"","cmd":[""]}'` (same entry shape) to prepend a harness for that run;
  invalid JSON or a non-object is warned and ignored.
- **Seeded list** (bundled `package.json`, in priority order): `OpenCode`, `OpenCode mini`
  (`<fix:opencode>` entries), `Baio`, `Claude`, `Codex`, `Agy`, `Aider`, `Goose`, `Pi`, `Freehand`,
  `Gemini`, `Hermes`, `OpenClaw`, `Mini SWE Agent` (`mini -y -t {prompt}`) and `Kimi` (2-command
  chain). Non-OpenCode entries default to `<exe> -v` detection.

`setup all` includes the `opencode` report; see the `setup` section.

### Merged identity and `type`

The merged `<base>.EXMOD` header starts `name`, `author`, `version`, then `type`, followed by the rest
(`week`, `fileName`, `id`, …). `type` is the **effective merged mode** the repack actually produced
(`none`, `minimal`, `exmod`, `mixed` or `patch`) - the resolved mode, not the flag spelling (`false`
writes `none`, auto writes its choice). It is written in every repack mode, including `none`, so a
consumer can tell what the merged spec describes. `imc pack --type patch` writes the same `type` in its
info-only spec; the pack `exmod` spec and every `imc convert` spec stay type-less.

`id` is an owner-qualified `<owner>/<name>` value written to both the merged spec and `mod.info`. The
name is derived per output: a single-mod repack uses the source `id` (or its `fileName`), a merge uses
the output base. `--id` / `IMC_MOD_ID_OWNER` / `mod_id_owner` supply the owner (see the flag row); an
id the source already carries with an owner is kept verbatim unless `--id` overrides it.

`imageURL` and `readmeURL` are optional display header fields. When the single source spec carries a
non-empty value, the generated spec (`imc pack` info-only/delta `.EXMOD` and `imc convert` output)
copies it into the header immediately after `description` and before `Level2`; absent or empty values
omit the key entirely. Merged identities (2+ mods) do not carry them.

### EXMOD dependencies

An EXMOD may list the mods it builds on:

```json
{
  "name": "SalJam_SuperTeslaCoil_fix",
  "dependencies": ["SalJam_SuperTeslaCoil"]
}
```

- A dependency string is a mod **ID** or **name**, with the same grammar as a `<mod>` positional
  (`owner/repo/Name`, `Name`, `Name.EXMODZ` all match; case, spaces, `_`, `-` and archive suffixes
  are ignored).
- The key is `dependencies` (any case). The one-letter typo `dependecies` is tolerated, and a
  single string works as well as an array.
- Merge order is the input order, so a required mod must be listed **before** the mod that needs
  it. A dependency that is missing, listed later, or part of a cycle stops the pack with exit `3`
  and a `Dependency error (need reorder)` line.
- `--force-reorder` reorders the inputs automatically (dependencies first, otherwise the given
  order); config `auto_reorder_dependencies=true` makes that the default. Missing dependencies and
  cycles are **never** fixable by reordering - they stay errors unless `--force` is given.
- `--force` keeps the given order and builds anyway (the later mod still wins on conflicts).

### Merged recipe (`.modpack.json`)

A merge (2+ inputs) writes exactly one fixed-name `Icarus/Content/.modpack.json` **inside** the pak;
it is build metadata, never payload or a sidecar next to the pak. It records each constituent's rank,
`modName`, `displayName`, `fileName`, `modid`, `patched`, pin state, version/week and channels, so a
later `imc <merged.pak>` repack resolves the same mods in the same order without guessing from
`Mods[]`. A single-mod output writes none.
- **`pack`** is `{base, version, week}`: `base` is the build/identity base and `version` the **real**
  merged spec version (`packIdentity.version`, e.g. `1.0+2` after a pack bump; `1.0` for a plain
  repack) - never a hardcoded `1.0`. `createdAt` is the manifest ISO stamp.

- **`constituents[]`** is the recipe key (not `mods[]`): `Mods[]` inside the merged EXMOD is IMM's
  order list, a different `{ModName, Rank}` shape.
- **`channels[]`** names the merge channels a constituent used: `EXMOD` (table deltas), `LaanpScript`
  (`*_Script.txt`), `CrystalFerraiPatch` (`.patch`/`mod.info`), `Payload` (files copied). It is
  provenance only — a repack does not consume it.
- **`payloadOnly`** means "no rebuildable spec and no CrystalFerrai metadata" (a synthesized metadata
  spec does not count), not "the constituent only ships payload". A spec with zero deltas is
  `payloadOnly:true` with `channels:["Payload"]`; a shipped spec with real rows is `payloadOnly:false`.
- **`game`** is a creation stamp: `buildId`, `week`, `engine` and (when detected) `pak`.
  `engine` is `{generation, version, source}` — `generation` from the asset header (`UE4`/`UE5`/
  `unknown`), `version` the exact engine build from the game exe's PE version resource (e.g.
  `4.27.2`, `source: "game-exe"`); `version`/`source` are `null` when no exe could be read.
  `pak` is `{generation, version, iostore}` — legacy pak version (`V11`), its version-major name
  (`Fnv64BugFix`), and whether the install ships `.utoc`/`.ucas`; omitted when nothing was
  detected. Same cached fingerprint `imc status` reports; a repack carries the stamp forward
  untouched.
- **`artifacts`** (`exmod`/`mixed` only) points at the constituent's `_imc/` rebuild inputs: `spec`
  (the shipped `*.EXMOD`), `scripts[]`, `patches[]`, and `payload[]` (mixed: the copied payload
  files). It is the `_imc/` copy, not the rank-prefixed payload files (`1 Readme.txt`, …) that ship
  at the content root. `patch` writes no `artifacts`; its documents sit flat at the content root and
  are named per table/asset in the ledger.
- **`tables[]`** is a status ledger over the output, not row data: `{table, producedBy[],
  status: exact|baked|new|unrecoverable, artifact?, reason}`. `exact` = rebuilt from a channel (in
  patch mode `artifact` names the emitted `.patch`), `baked` = frozen payload/asset with no channel,
  `new` = a table the game dump has no base for (patch mode: ships as a full dump, not a loss). The
  actual deltas/rows live in the EXMOD/spec/scripts/patches.

### Merged output modes

`--recoverable [mode]` picks the output shape of a merge; config `force_recoverable` (default
`"minimal"`, `null` = enforce nothing) is the fallback when no input recipe exists. A repack adopts
the input pak's mode and ignores the config unless a flag overrides it. `exmod`, `mixed`, `patch` and
`none` are mutually exclusive with each other; auto mode logs which one it chose and why (it never
picks `patch`).

| mode | recipe | merged EXMOD `Rows` | `_imc/` | rebuild source |
| --- | --- | --- | --- | --- |
| `none`/`false` | no | `[]` | none | the mod store (IMM-identical build) |
| `minimal` (default) | yes | `[]` | none | recipe + mod store |
| `exmod` | yes | merged rows | `<rank> <mod>/<mod>.EXMOD` (real rows, shipped specs only) | store preferred, per-mod rows fallback |
| `mixed` | yes | `[]` | full `<rank> <mod>/` folders (spec/script/patch/payload) | the folders only, fully offline |
| `patch` | yes | `[]` (info-only spec) | none | recipe + mod store; the flat `.patch` set is the artifact |

- **`minimal`** stores the recipe only: every constituent is re-resolved from the mod store at
  repack time, so a repack is not offline and a now-unavailable mod is a hard failure.
- **`exmod`** additionally writes the merged rows into the root `<base>.EXMOD` and copies each
  constituent's own `*.EXMOD` to `_imc/<rank> <mod>/<mod>.EXMOD`. A constituent whose changes need
  the laanp-script or CrystalFerrai-patch channel is ineligible: the pack aborts with exit `3` and
  names the offenders (`--recoverable mixed` is the fix). A constituent without a shipped spec
  (payload-only, or a synthesized metadata spec) replays from the store only. A repack prefers the
  store and falls back per mod to the shipped rows with a warning; `--recover-data-only` forces that
  rows-only replay.
- **`mixed`** writes the recipe plus one fully self-contained folder per constituent under
  `Icarus/Content/_imc/<rank> <mod>/`: the shipped spec as `<mod>.EXMOD` (real rows), every
  `*_Script.txt`, `patch/*.patch`, and the payload files (delta-covered data dumps, archives,
  readmes and build metadata stay out; listed under `artifacts.payload`). No synthesized EXMOD, no
  `mod.info`, no neutral sidecars: identity lives in the recipe. A repack re-merges those folders with
  **no** mod store and no original payload.
- **`patch`** keeps the working merged pak (merged dumps, merged EXMOD with an info-only `Rows:
  [{"CurrentFile":"EndOfMod"}]`, recipe `packMode:"patch"`) and adds a flat CrystalFerrai patch set at
  the content root: one `*.patch` per changed table (`Character__D_CharacterGrowth.patch`) and per
  changed cooked asset (`BP__Player__BP_X.uasset.patch`, the same D8 naming `imc convert` uses), a
  `mod.info` identity for the merged pack, and no `_imc/`. Each document is diffed against the game
  base (the unpacked dump, or the resolved game asset the run merged onto), self-checked with the real
  CF parser/replayer, and recorded as `tables[].artifact`; a table with no game base is recorded
  `new` and ships as a full dump instead. CF reads `.patch` documents from a folder/zip input, never
  from a mounted pak, so the set is inert in-game (no double-apply) - it is the recoverable artifact,
  and a repack of the pak re-resolves like `minimal`. `patch` is explicit-only: auto never picks it,
  and it cannot be combined with `--recover-data-only` (a rows-only replay contradicts the info-only
  spec; that pair is a usage error, exit `1`).
- **`none`** writes no recipe and no `_imc/`: the IMM-identical build. It can only be rebuilt from
  the original mods.
- Tables that only exist as baked payload are logged `baked` (with an `imc convert <mod>` hint) and
  carried into the recipe so a repack warns instead of dropping them silently (no auto-convert). The
  consequence is mode-aware: `mixed` also ships the payload copy in `_imc/`, so an offline repack
  carries the same file as-is (it is simply not re-derived from the game dump - `imc convert` is only
  needed if you want merge semantics); `exmod` stages no payload folder, so a repack without the mod
  store cannot reproduce that table and says so. `minimal` records no per-table ledger (its rebuild
  re-resolves the mods from the store) and `none` writes no recipe. `_imc/` is inert rebuild metadata,
  not a duplicate of the pak payload: the game/IMM ignore
  it and `copyModPayload` skips it, while the rank-prefixed payload files (including each mod's own
  readme) remain ordinary pak content.

Repacking never auto-converts and never carries a stale manifest: `.modpack.json` and `_imc/` are
excluded from payload and regenerated from the current build. The root merged spec is never replayed
during a repack. Repack of a pak that lacks its recipe (an older merge) falls back to a manifest-less
discovery: a merged-shaped root spec (`Level2` + `Mods[]`) plus ranked `_imc/<n> <mod>/` folders
expands to those folders in numeric order (same-depth hits sort by name for determinism); without
ranked folders it falls back to `Mods[]` with a warning and points at `imc convert` when a table
cannot be reconstructed. A legacy `packMode:"recoverable"` recipe (≤ 0.1.158 flat `_imc/` staging)
stays readable and is normalized to `mixed`.

## deploy (upload / copy without repacking)

```powershell
imc deploy [<mod> ...] [--target [<target>] ...] [--preset <pak|7z|zip|pak7z|pakz|exmodz>] [--compress [7z|zip]] [--with-path] [--verbatim] [--with-ue4ss [<version>]] [--name <base>] [--readme [<template>]] [--readme-detailed] [--json]
```

Upload or copy **already-built** `.pak` artifacts and/or their carried **UE4SS component
folders** (`ue4ss/Mods/<Name>/`, old `ue4ss/<Name>/` accepted on read; a pure-UE4SS mod with no
`.pak` is valid). Deploy never repacks and
never runs the game-data merge path; it only resolves the deployable paks + component folders
(plus the readme) and copies/uploads them to one or more targets. **`--verbatim`** instead uploads
one already packed file (e.g. `<name>.MODPACKZ`, `.MODPAK7z`, `.patch.7z`, `.7z`, `.zip`)
byte-for-byte - see [`--verbatim`](#deploy-verbatim).

- **No `<mod>`**: deploy the newest `.pak` in `pak_output_dir` (the "last repacked mod"), with the
  side `ue4ss/Mods/` components that build carried (`<app_temp>/repack_build/<build>/ue4ss/`).
- **Resolution order** per `<mod>`: a typed path (`.pak`/folder containing paks + components) → the
  repacked folder → the extracted folder (paks and/or `ue4ss/Mods/<Name>/` components) → the downloads
  folder (a `.pak` first, otherwise a downloaded container is unpacked to a temp folder to find its
  paks + components) → an online `mods download`. Ambiguous local matches are listed and never
  silently picked.
- **UE4SS components**: each component deploys to `<Win64>/ue4ss/Mods/<Name>/` on the configured
  game target (or the `ModsFolderPath` read from `<Win64>/ue4ss/UE4SS-settings.ini`, relative to
  `<Win64>`, D-G2); a non-game local folder target uses `<target>/ue4ss/Mods/<Name>/` (or
  `<target>/Icarus/Binaries/Win64/ue4ss/Mods/<Name>/` with `--with-path`). The author's
  `enabled.txt`, `config.lua`, `config.default.lua`, assets and README are copied; on update an
  existing player `config.lua` is **kept** while `config.default.lua` is refreshed. Local component
  deploys **mirror** the source folder: files and empty subfolders the source no longer ships are
  removed (logged; `ue4ss[].removed` in JSON), while a destination `config.lua` is never pruned.
  Loader/framework files are never copied, `mods.txt` is never edited (if the component has no
  `enabled.txt`, deploy prints the line to add: `<Name> : 1` in `<modsDir>/mods.txt`), and a
  component shipping C++ `dlls/*.dll` prints `restart the game`. Remote uploads have no prune.
  A folder that is itself a component (directly contains `Scripts/*.lua` and/or `dlls/*.dll` with
  no wrapper folder) or an archive whose extracted root is one deploys as a single component named
  by the folder basename / archive stem without IMM `_P`/version/week suffixes (e.g.
  `DllPkgMod_P.zip` → `ue4ss/Mods/DllPkgMod/`); excluded basenames (`data`, `_imc`, `ue4ss`,
  `ue4ss mods`, `_ue4ss_install`, `UE4SS_SDK_Backends`, framework mods) and loader files never deploy.
- **Core auto-install (D-G/D-G3)**: when components are carried (or a container records a core
  version, or `--with-ue4ss` is given) and a **local game/gameserver target** is deployed, deploy
  installs/updates the UE4SS core before copying components. Required version precedence:
  `--with-ue4ss <ver>` → the container's recorded `core.version` (`.modpack.json` / `.bundle.json`)
  → the configured pin `ue4ss_core_version` → `latest` GitHub release. A matching managed install
  prints `UE4SS enabled (<ver>)` and does nothing; a missing/mismatched install is installed,
  upgraded, downgraded or repaired from the verified `<app_temp>/downloads/<asset>` cache or a
  download (`installUe4ssCore`, trigger `deploy-auto`). An unmanaged or partial install is refused
  (components for that target are skipped; the run reports partial success, exit `2`) until
  `imc setup ue4ss latest --force` replaces it. `--json` reports `core.{state, action, version,
  previousVersion, command, targets[]}` and `coreAuto[]` actions.
- **Remote / server targets**: components upload to `<target>/ue4ss/Mods/<Name>/...` without
  `--compress`/`--with-path`, or to `<target>/Icarus/Binaries/Win64/ue4ss/Mods/<Name>/...` with
  `--with-path` (inside a `--compress` archive too). Without `--with-path` the core cannot be
  installed remotely, so deploy prints a reminder: remote UE4SS core is not installed by deploy -
  run `imc setup ue4ss` on the server host; Lua/C++ add-ons (e.g. mod 367) need UE4SS on the server
  and on players. With `--with-path` the verified core files are uploaded to the remote game-root
  paths (`Icarus/Binaries/Win64/dwmapi.dll` + `.../ue4ss/**`, or the install zip with `--compress
  --with-ue4ss`).
- **Skipped inner archives**: when deploying a container/`.bundle.zip`, inner archives that yield
  no deployable `.pak` or UE4SS component (e.g. spec/data-only `.EXMODZ`/`.patch.zip`) are
  skipped; deploy never repacks. One human warning names them on stderr and JSON
  `mods[].skippedArchives` lists them (field present only when non-empty). Exit/ok semantics are
  unchanged; root paks/components still deploy.
- **`--verbatim`**<a id="deploy-verbatim"></a>: upload **one already packed mod file**
  byte-for-byte (e.g. `Icarus server modpack - w264.MODPACKZ`, `...w264.MODPAK7z`, `.patch.7z`,
  `.7z`, `.zip`) with no
  unpacking, extraction, repacking or compression. It requires exactly one direct regular-file
  operand (a relative/absolute path; a folder or multiple operands are refused, and a missing
  operand never falls back to the last repacked pak or online download). `--preset`, `--compress`,
  `--with-path`/`--withpath`, `--with-ue4ss` and `--readme-detailed` are refused with
  `--verbatim`; `--target` (repeatable), `--name <base>`, `--readme [<template>]`, `--secure` and
  `--json` work as usual. Without `--name` the uploaded name is the file's own basename;
  `--name <base>` renames it to `<base>` plus the packed file's own extension (e.g. `.MODPACKZ`),
  and a default paired readme follows as `<uploaded name>.md`. The JSON row/summary origin is
  `verbatim` (`summary.verbatim: true`). A readme beside the file (`<file>.md`, `<file>.readme.md`,
  then `<file base>.readme.md`/`<file base>.md`/`<file base>.txt` and the folder `readme.md`
  fallback) uploads as `<uploaded name>.md` by default; `--readme` never generates one, it only
  names the paired readme - e.g. `--readme "<name>.md"` yields `Icarus server modpack -
  w264.MODPACKZ.md` - and a missing readme with `--readme` is reported as an error. Deploy-only;
  refused on every other surface.
- **Readmes**: a paired readme is uploaded as `<pak file name>.readme.md` next to the pak.
- **`--readme-detailed`**: generate a detailed readme instead of pairing the file as-is. When the
  artifact is a merged pack with its `<pak base>.md` merge-order list, reuse its title/intro and
  emit the numbered list as `[<mod>](#<slug>)` GitHub-style `#`-anchor links (heading slugs count
  the title and every content heading in document order; duplicates get `-1`, `-2`, ...), then each
  mod's own readme under `## <mod>` with ATX headings demoted +2 levels (cap 6, fenced code blocks
  untouched). Mod readmes are resolved locally/deterministically from `downloads_dir`
  (`<mod>.readme.md`, then a suffix/`%20`-normalized `*.readme.md` match) and `extracted_dir/<mod>/`
  recursively (root-level readme preferred); a missing/blank readme keeps the section with
  `_No readme found for this mod._` (logged, not fatal). An artifact without a numbered list
  (single mod / pure UE4SS / custom readme) synthesizes a one-entry list from its pak/UE4SS name and
  uses the paired readme (fallback), else the placeholder. The generated readme carries the bold
  `**⚠️ UE4SS is required — current UE4SS core version: <v>.**` notice right below the title
  (version: `--with-ue4ss` → container `core.version` → config pin → installed managed core →
  `latest`; D-I). For 2+ mods the generated file ends with the raw `<modpack ... />` tag after three
  newlines: the merge-order sidecar's tag wins (it carries `id`), else the artifact's
  `.modpack.json` recipe is used with `id` omitted; single-mod readmes stay untagged. Config
  `add_modpack_tag: false` omits the tag (the notice and recipe stay). The generated
  file replaces the readme
  source, so upload/naming rules stay identical: separate `<pak>.readme.md` (or `--readme <template>`)
  uncompressed; embedded in a `--compress` archive as `<pak>.readme.md`, plus a separate sidecar
  only with `--readme`. Deploy-only; refused on other commands.
- **Default target**: no `--target`, or a bare `--target`, uses the configured game mods dir
  (`icarus_content_path` + `icarus_content_mod_path`). An unconfigured game path is a hard error.
- **`--target` is repeatable**. Put `<mod>` operands before the targets: the token right after a
  `--target` is its value when it does not start with `-`. `--target=<value>` also works.

| target | transport |
| --- | --- |
| local folder, `file://` | filesystem copy (created when missing) |
| `ftp://`, `ftps://`, `dav://`, `davs://` | **rclone FIRST when installed** (PATH copy first, then the cached copy in `rclone_dir`): `rclone copy` for a UE4SS component/core folder (`--transfers N --checkers N`, `--size-only`) or `rclone copyto` for a pak/readme via on-the-fly `:ftp`/`:webdav` connection strings (`--config=`, obscured password; `ftps` tries implicit TLS then explicit AUTH TLS; **Cyberduck CLI (`duck`)** is the first fallback (`duck -e overwrite --upload <dir-url>/ <folder>`, `--parallel N`), **native `curl`** the second (`dav`/`davs` become `http`/`https` PUT; `ftps` tries implicit TLS first, then explicit AUTH TLS `ftp://` + `--ssl-reqd`; folders upload one curl process per file, up to `IMC_DEPLOY_PARALLEL` at once, default 4) |
| `ssh://`, `scp://`, `sftp://` | native `ssh` (mkdir) + `scp`; `sftp -b` is the fallback when `scp` is absent |
| other mapped cloud schemes (`s3://`, `b2://`, `azure://`/`azureblob://`, `smb://`/`cifs://`, `swift://`, `gcs://`/`gs://`/`googlecloudstorage://`, `qingstor://`, `onedrive://`, `dropbox://`, `drive://`/`googledrive://`, `pcloud://`, `mega://`) | **rclone FIRST when installed** via an on-the-fly `:<backend>,...:` remote (`copy`/`copyto`, `--transfers N --checkers N`, `--size-only`): URL `user:pass@` maps to the backend credential options (`s3` `access_key_id`/`secret_access_key`, `b2`/`azureblob` `account`/`key`, `smb` `host`/`user`/`pass` (obscured), `swift` `user`/`key`, `mega` `user`/`pass` (obscured)); URL query parameters pass through as rclone backend options (`?region=...&endpoint=...&provider=...`), and `env_auth=true` is added when no credentials were given. **Cyberduck CLI (`duck`)** is the fallback. Unmapped schemes use `duck` only |

- **Remote upload policy**: rclone (`--size-only`) skips files already on the remote with the same
  size - FTP/WebDAV expose no checksums, so a same-size content change is skipped; repeated or
  retried folder uploads therefore continue with the files still missing (change the size or delete
  the remote file to force a rewrite). `duck` and `curl` always overwrite (duck `-e overwrite`; curl
  PUT/STOR - append-resume is NOT used because a retried/deferred update would corrupt an existing
  file). UE4SS component folders and the verified core upload as ONE recursive folder per
  component/core; a failed remote upload waits **10 s** and retries up to **10** times automatically
  (`Deploy: upload failed <what> -> <target>: <error> - retry <n>/<max> in 10s` on stderr; each retry
  re-runs the whole file/folder upload, and rclone skips the files that already arrived). When a
  transport fails and another one remains, stderr (after clearing the progress bar) shows why and
  where it falls back: `Deploy: <driver> upload failed <what> -> <target>: <error> - falling back
  to <next>` (rclone -> duck, duck -> curl). Missing
  upload tools or an unsupported/invalid scheme fail at once without retry. `IMC_DEPLOY_RETRIES`
  (default `10`), `IMC_DEPLOY_RETRY_DELAY_MS` (default `10000`) and `IMC_DEPLOY_PARALLEL` (default
  `4`) override retries, wait and parallel connections (rclone `--transfers`/`--checkers`, duck
  `--parallel`, curl process pool).

- **`--compress [7z|zip]`**: bundle each artifact, its UE4SS component folders and its readme
  inside one archive per artifact. The uploaded name drops both `.pak` and a trailing `_P`:
  `IMC_Merged_Mod_P.pak` → `IMC_Merged_Mod.7z` (readme inside as `<pak>.readme.md`). Bare
  `--compress` picks 7z when a 7-Zip binary is available or the embedded 7z wasm backend
  (`archive_backend: "wasm"`, default) is active, otherwise zip. Explicit `7z` without either is an error (never a silent
  format switch). With a `--preset` the explicit `--compress` overrides only the preset's
  compression format (the modpak extension stays, see `--preset`).
- **`--preset <pak|7z|zip|pak7z|pakz|exmodz>`** (deploy; case-insensitive): a preset is only a
  default, and `--compress` overrides its compression format.
  - `pak` (default) = the current deploy behaviour (`.pak` + UE4SS component folders + readme,
    loose unless `--compress` is given).
  - `7z` / `zip` = compress like `--compress 7z` / `--compress zip`, keeping the normal `.7z` /
    `.zip` extension.
  - `pak7z` = compress **7z** and name the artifact `<name>.MODPAK7z`: a small
    handler-deployable archive holding the `.pak`(s), the carried `ue4ss/` component folders
    (if any) and the readme. `pakz` = the same shape compressed **zip** as `<name>.MODPAKZ`
    (exact case kept). Both modpak presets **ignore `--with-path`** (the `.pak` + readme stay at
    the archive root and components under `ue4ss/Mods/<Name>/`; a human notice is printed when
    `--with-path` was passed). An explicit `--compress` overrides only the compression format and
    keeps the modpak suffix: `--preset pak7z --compress zip` writes zip bytes named `.MODPAK7z`;
    `--preset pakz --compress 7z` writes 7z bytes named `.MODPAKZ`.
  - `exmodz` = compress **zip** and name the artifact `<name>.EXMODZ`; unlike the modpak presets
    it **keeps `--with-path`** (nested game-root layout; the `.EXMOD` nests beside the pak/readme).
  - Every compressed deploy archive (`--compress` alone, `7z`, `zip`, `pak7z`, `pakz`, `exmodz`,
    or `--preset X --compress Y`) also carries a basic `.EXMOD` (`IMC_Merged_Mod.EXMOD`; title
    `IMC Merged Mod`, `Rows` with only `EndOfMod`, owner-qualified id; `--name <base>` overrides
    the identity base; author/version/week from the artifact sidecar when present, else
    `icarus-mod-cli`/`1.0`/`w<week>`), flat at the archive root - except `exmodz` + `--with-path`,
    where it nests beside the pak/readme (or at the root for a pure-UE4SS archive). Direct archive
    deploy (handler path) ignores `.EXMOD` entries.
  - An invalid preset exits `1` with the allowed values. `--preset` is valid only with `imc pack`
    or `imc deploy` (refused on every other command).
- **`--with-path`** (alias `--withpath`; works with or without `--compress`): use the game-root
  layout. With `--compress` it stores the pak files and readme under `Icarus\Content\Paks\mods\`
  and the UE4SS components under `Icarus\Binaries\Win64\ue4ss\Mods\<Name>\` inside the archive
  (without `--with-path`: paks + readme at the archive root, components under
  `ue4ss\Mods\<Name>\`). Without `--compress` the same paths nest under the target folder for
  remote and local non-game targets (paks + readme in `Icarus\Content\Paks\mods\`, components in
  `Icarus\Binaries\Win64\ue4ss\Mods\<Name>\`; a pure-UE4SS readme stays at the target root);
  without `--with-path` paks + readme land at the target root and components under
  `<target>\ue4ss\Mods\<Name>\`. The **local game target** ignores `--with-path`
  nesting: paks stay flat in the configured mods folder and components go to
  `<Win64>\ue4ss\Mods\<Name>\` (or the ini `ModsFolderPath`).
- **`--with-ue4ss [<version>]`**: include the verified official UE4SS core. Bare = `latest`
  GitHub release; `latest` or an x.y.z version (a leading `v` is accepted). An unknown version
  exits `1` and lists the available releases. With `--compress` the core is placed inside the
  archive: root (`dwmapi.dll` + `ue4ss\`) without `--with-path`, game-root paths
  (`Icarus\Binaries\Win64\...`) with `--with-path`. Uncompressed: a local game target
  auto-installs/updates the core into `<Win64>` (see core auto-install above); a non-game local
  folder or remote target receives the core files at its root without `--with-path` (D-E/D-F/Q8)
  or under `Icarus\Binaries\Win64\` with `--with-path`. Version precedence for placement and
  records: `--with-ue4ss` → container `core.version` → config pin → `latest`; `--json` adds
  `withUe4ss` and `coreInclude.{version, asset, source, verified, sha256, targets[]}`.
- **`--name <base>`**: rename the uploaded artifact. With `--compress` it renames the archive
  (`<base>.7z`); without it, the `.pak` (`<base>.pak`), and a paired readme follows as
  `<base>.pak.readme.md`. `--name` applies to one artifact, so it is rejected with several
  `<mod>` operands or an artifact containing more than one `.pak`.
- **Placeholders** in `--name` and `--readme`: `<week>` (current content week, cached - no
  fetch), `<version>` (the mod's version from its modinfo/EXMOD sidecar). `--name` also knows
  `<name>` (the default base: the pak stem without `.pak` and a trailing `_P`) and `<basename>`
  (the same value); the deploy and pack `--name` rules are one shared resolver. `--readme` also
  knows `<name>` (uploaded file name incl. extension), `<basename>` (without extension) and
  `<ext>` (with the dot, e.g. `.7z`, `.MODPAK7z`).
- **`--readme [<template>]`**: also upload the paired readme as a separate file. Bare
  `--readme` = `<basename>.md`; `--readme "<name>.md"` keeps the full artifact name, e.g.
  `Icarus server modpack - w261.7z.md`. Missing readmes are reported, never invented.
- **TLS trust**: `ftp://`/`ftps://` uploads trust the server certificate by default (mod servers
  commonly use self-signed or expired certs, and curl would otherwise abort). **`--secure`**
  restores normal certificate verification. Credentials still travel inside the TLS session.
  FileZilla Server 1.x requires the data-connection TLS session to resume the control session
  (`425 ... TLS session of data connection not resumed` otherwise); rclone's Go TLS client refuses
  to resume a cached session when the server certificate is expired, even with verification off,
  so an expired FileZilla certificate makes rclone fail and deploy fall back to `duck` - renew the
  server certificate to let rclone upload directly.
- **Rclone first, duck then curl fallback**: on an `ftp`/`ftps`/`dav`/`davs` target rclone is tried
  first when installed (the PATH copy is preferred, then the cached binary in `config.rclone_dir`,
  installed by `imc setup rclone now`; `rclone --config= -q [--no-check-certificate] --size-only --retries 1
  [--transfers N --checkers N] copy|copyto <local> :ftp,host='h',port=21,user='u',pass='<obscured>':<path>`
  or `:webdav,url='<origin>',vendor=other,...:<path>`; `ftps` first tries implicit TLS `tls=true`
  (default port 990), then explicit AUTH TLS `explicit_tls=true` (default port 21); the password is
  obscured with rclone's encoding, never plain on the command line, and redacted from errors).
  When rclone is missing or fails, `duck` is tried (`duck -y -e overwrite [--parallel N] --upload
  <url> <file|folder>`, folder uploads via a trailing-slash directory URL; `-y` is dropped with
  `--secure`; Cyberduck's Java TLS stack also resumes FTP data sessions that curl's Windows
  Schannel backend cannot). When duck is missing or fails, curl is tried (`ftp`/`ftps`/`dav`/`davs`,
  folder uploads with a bounded pool of parallel curl processes). A failed transport before the
  next one is tried prints its error and target: `Deploy: rclone upload failed <what> -> <target>:
  <error> - falling back to duck` (same for duck -> curl; progress cleared first). If every
  transport fails the error lists each one (`rclone: ... | duck: ... | curl: ...`). Other mapped schemes (`s3:`, `b2:`,
  `azure:`/`azureblob:`, `smb:`/`cifs:`, `swift:`, `gcs:`/`gs:`/`googlecloudstorage:`, `qingstor:`,
  `onedrive:`, `dropbox:`, `drive:`/`googledrive:`, `pcloud:`, `mega:`) try rclone first through
  the on-the-fly connection string (`:<backend>,...:`; URL `user:pass@` becomes the backend's
  credential options - e.g. s3 `access_key_id`/`secret_access_key`, b2/azure `account`/`key`, smb
  `host`/`user`/`pass` with the password obscured; URL query parameters pass through as backend
  options such as `?region=...&endpoint=...&provider=...`; `env_auth=true` is added when no
  credentials were given), then Cyberduck CLI (`duck`). Unmapped schemes use `duck` only. With no
  upload tool for a mapped scheme the error names rclone (`imc setup rclone`) and `imc setup
  duckcli` and is not retried.
- **Credentials are redacted**: `user:pass@` never appears in human target lines, errors or
  `--json`; the real URL is still used for the transfer.
- **Backend/timing**: archive extraction logs append `(backend <name>, <ms> ms)`; compressed uploads
  log `[Deploy] compressed <mod> -> <archive> (<inside layout>) (backend <name>, <ms> ms)` in
  text mode (`Deploy: compressed ...` under `--json`).
- **Finish line (text mode)**: `imc deploy` always ends with one closing stdout line, so a completed
  run is distinguishable from a killed/dropped one: `[Deploy] finished OK - all <N> upload(s)
  succeeded`, `[Deploy] finished with errors - <ok>/<N> upload(s) succeeded, <failed> failed[, <M>
  mod error(s)]`, or `[Deploy] finished with errors - nothing uploaded` (early abort). `--json` stays
  pure (no finish line; the closed document is the end marker). Upload/compress live progress rows
  are transient interactive-TTY output only: redrawn in place in one write and erased right before
  the next real output line (never after an upload step); failed uploads/components/core keep
  persistent `[Deploy] [ERROR] failed ...` stderr lines in text mode (`Deploy: failed ...` under
  `--json`).
- **JSON**: streamed `deployed` document - one row per upload attempt
  `{ok, error, name, mod, origin, artifact, readme, compressed, backend, durationMs, target}`
  (`name`/`artifact` are the artifact basename; `backend`/`durationMs` are the compression backend +
  time when `compressed` is set, else `null`; a failed upload carries
  `["error","DEPLOY_UPLOAD_FAILED","<msg>"]`); closing
  `ok`/`error` and nested summary `{withPath, preset?, withUe4ss, name, readme, readmeDetailed, week, targets[], mods[],
  ue4ss[], errors[], total, core?, coreInclude?, engine?}` (`preset` only when `--preset` was given;
  `withPath` is `false` for `pak7z`/`pakz` even when `--with-path` was passed; `total` = number of streamed `deployed` rows; with
  `--readme-detailed` the generated readme replaces the upload source, while `mods[].readme` keeps
  the original paired readme path). `mods[]`
  entries carry `ue4ss: [{name, kind}]`, extraction `backend`/`durationMs` (`null` when no source
  archive was extracted) and, only when
  non-empty, `skippedArchives: string[]` (basenames of inner archives with no deployable content);
  `ue4ss[]` is `{name, kind, target, ok, error?, removed?: string[]}` per component/target attempt
  (`removed` only when a local mirror prune deleted stale files); `core` is
  `{state, managed, action, version, previousVersion, command, targets[]}` and is present only when
  components were carried / a core version was required (`command` is the hint to run when the
  auto-install failed, e.g. `imc setup ue4ss latest --force`); `coreInclude` is present only with
  `--with-ue4ss`; early aborts also list `coreAuto[]` when a core action already ran.
  `engine` is present only when a target is the configured game mods dir (a `refuse` verdict prints
  a "may not load in this game build" warning); URL and local-folder uploads omit it. Early aborts
  (`DEPLOY_NO_TARGET`, `DEPLOY_NO_MOD`, `DEPLOY_NO_ARTIFACTS`) still emit a valid empty `deployed`
  stream with `ok:false` and the available summary metadata.
- **Exit**: `0` everything uploaded, `1` nothing deployed (or a usage error), `2` partial success.

```powershell
imc deploy
imc deploy Alpha Beta --target D:\Icarus\Content\Paks\Mods
imc deploy Alpha --target sftp://user@host/mods --compress
imc deploy Alpha --target D:\backup --compress zip --with-path   # archive extracts at the game root
imc deploy Alpha --target D:\backup --with-path                   # uncompressed game-root layout under D:\backup
imc deploy Alpha --target D:\backup                              # pak in D:\backup, component in D:\backup\ue4ss\Mods\<Name>\
imc deploy Alpha --target D:\backup --compress zip --with-ue4ss  # archive with the verified latest UE4SS core at game-root paths
imc deploy Alpha --with-ue4ss 4.0.0                              # game target: core auto-installed/updated to 4.0.0, then components
imc deploy Alpha --name "Alpha w<week>" --readme "<name>.md"     # custom names + separate readme
imc deploy Alpha --target D:\backup --readme-detailed           # merged mod list with #-links + each mod's readme + ⚠️ UE4SS notice
imc deploy MkHatersBags --target D:\Icarus\Content\Paks\Mods    # pak + UE4SS folder + core auto-install/check
imc deploy --preset pak7z --name "Icarus server modpack - w<week>" --readme "<name>.md" --target D:\web   # small handler archive .MODPAK7z (7z: .pak + ue4ss/ + readme) + .MD
imc deploy --preset pakz --name "Mod" --target D:\web            # zip variant named Mod.MODPAKZ
imc deploy Alpha --preset zip --target D:\backup                 # = --compress zip keeping .zip
imc deploy "D:\dist\Icarus server modpack - w264.MODPACKZ" --verbatim --target D:\web --readme "<name>.md"   # already packed file byte-for-byte + .MODPACKZ.md
```

## pack (container, no `.pak`)

```powershell
imc pack <mod> [<mod> ...] [--preset <jkimm|cfimm|slimm|imcmm>]
        [--type <none|minimal|exmod|mixed|patch|bundle>]
        [--container <exmodz|zip|patchzip|bundlezip|modpackz|patch7z|7z>]
        [--name <base>] [--id <id>] [--with-data] [--with-path] [--with-ue4ss [<version>]]
        [--out <dir|file>] [--json]
        [--week [<n>]] [--modlist <file>] [-f <f> ...]
        [--force] [--force-uassets] [--force-reorder] [--merge-uassets]
        [--edit [<id>] [--editid <setid>]]
        [--nexusmods-allow-open|-n]
```

Build a distributable mod **container** instead of a `.pak`. The merge is the same one `imc <mod> ...`
runs (resolve, payload, tables, laanp scripts, CrystalFerrai patches, cooked assets, the recipe and
ledger); `--type` decides the content/layout and `--container` only the envelope. `--preset <name>`
expands to a mod-manager type + container pair (see **`--preset`** below); `--type` and `--container`
stay the explicit, low-level form. No pak tool is
required, no `.pak` is written and nothing is deployed. Run plain `imc <mod> ...` when you want the
pak. UE4SS component folders detected in the inputs are carried outside the type matrix: root
`ue4ss/Mods/<Name>/...` in normal containers and at the bundle root, or
`Icarus/Binaries/Win64/ue4ss/Mods/<Name>/...` with `--with-path`. A folder that is itself a
component (directly contains `Scripts/*.lua` and/or `dlls/*.dll`, no wrapper) is detected as the
root component: the whole folder is the component, it contributes zero payload, its `.EXMOD`
synthesis is skipped (identity falls back to the folder name) and a synthesized metadata `.EXMOD`
is never written inside the source.

The inputs resolve through the same ladder as `imc <mod> ...`, including the **online fallback**:
a true local miss (or a `nexus://`/`nxm://` link operand) is downloaded from the online repos,
extracted and packed; unpinned constituents of a merged pack fall back the same way, pinned ones
never download a different version. `--nexusmods-allow-open`/`-n` only allows the visible browser
click for free-account NexusMods 403s (premium/API-key downloads work without it).

| `--type` | default container | ships | table channel |
| --- | --- | --- | --- |
| `exmod` | `<name>.EXMODZ` | payload under `<name>/` + `Extracted Mods/<name>.EXMOD` | EXMOD rows, diffed from the merged result against the game base |
| `mixed` | `<name>.MODPACKZ` | payload + `.modpack.json` + `_imc/<rank> <mod>/` rebuild sources | none (the folders are the channel; the only type that keeps `*_Script.txt`) |
| `minimal` | `<name>.MODPACKZ` | payload + `.modpack.json` | none (recipe; a repack re-resolves the mods from the store) |
| `none` (`false`) | `<name>.MODPACKZ` | payload only | none (refused when the merge touched tables unless `--with-data`) |
| `patch` | `<name>.patch.zip` | `mod.info` + one `*.patch` per changed table/asset + info-only `<name>.EXMOD` | CrystalFerrai patch set |
| `bundle` | `<name>.bundle.zip` | unmerged per-mod archives + root UE4SS folders + `.bundle.json` | each mod keeps its own channel |

- **`--preset <name>`** picks a mod-manager target instead of spelling out `--type`/`--container`:
  `jkimm` (alias `exmod`) → `exmod` + `exmodz`; `cfimm` (alias `patch`) → `patch` + `patchzip`;
  `slimm` (alias `bundle`) → `bundle` + `bundlezip`; `imcmm` (alias `modpack`) → `patch` + `modpackz`
  (a 7z `.MODPACKZ`). Names and
  aliases are case-insensitive (trimmed). The preset supplies the defaults, then an explicit `--type`
  and/or `--container` overrides **its own** field (e.g. `--preset jkimm --type mixed` = `mixed` +
  `exmodz`), and the invalid-token and `bundle` ↔ `bundlezip` pairing checks run on the resolved
  selection. `--preset` is valid only with `imc pack` or `imc deploy` (refused on every other
  command, exit `1`).
- **`--type` is required unless `--preset` is given.** There is no auto mode: a missing/invalid value
  (or `--type` on another command) is a usage error (exit `1`), because an implicit type would
  silently pick a different delta channel. `false` is the historical alias of `none`.
- **`--container` is envelope-only.** Every token is valid with every normal `--type`:
  `exmodz` → `.EXMODZ`, `zip` → `.zip`, `patchzip` → `.patch.zip`, `bundlezip` → `.bundle.zip`,
  `modpackz` → `.MODPACKZ` (written as **7z**), `patch7z` → `.patch.7z`, `7z` → `.7z`.
  Defaults stay `exmod` → `exmodz`, `patch` → `patchzip`, `none|minimal|mixed` → `modpackz`,
  `bundle` → `bundlezip`. **`bundle` and `bundlezip` pair only with each other**: `--type bundle`
  with any other container is refused (`--type bundle requires --container bundlezip`), and
  `--container bundlezip` with a normal type is refused (`--container bundlezip requires
  --type bundle`). An invalid token (or `--container` on another command) exits `1`. The content
  and layout are still `--type` (a `--type patch --container patch7z` writes a 7z envelope holding
  the `patch` set).
- **7z envelopes try installed 7-Zip first, with the embedded 7z wasm fallback.** `.MODPACKZ` /
  `.patch.7z` / `.7z` are written and read through native 7-Zip when installed (faster, multicore,
  full codec coverage) and fall back to the shipped 7z wasm backend (`config.archive_backend:
  "wasm"`, default) when 7-Zip is missing or fails. With `archive_backend: "native"` they
  use 7-Zip (`sevenzip_path` or `7z` on PATH) only; missing 7-Zip exits `3` with the message naming
  `imc setup 7zip` - it never silently falls back to zip. Extraction/listing of a 7z container
  without wasm and 7-Zip likewise errors naming `imc setup 7zip`. **Legacy zip `.MODPACKZ`** files
  (from older releases) are still read (unpacked as zip): the archive format is sniffed from the
  magic bytes, not from the extension, and a handler modpack trigger repacks + deploys them like a
  7z `.MODPACKZ`.
- **Archive suffixes** (case-insensitive detection, exact output casing, longest-suffix match):
  `.EXMODZ`, `.bundle.zip`, `.zip`, `.patch.zip`, `.MODPACKZ`, `.patch.7z`, `.7z`, plus the
  input-only handler archives `.MODPAK7z` / `.MODPAKZ`.
  `.bundle.zip` wins over `.zip` (longest suffix). The same tokens are accepted as `modinfo.json`
  `files` keys (`exmodz`, `bundlezip`, `zip`, `patchzip`, `modpackz`, `patch7z`, `7z`, plus the
  input-only `modpak7z`, `modpakz`, alongside `exmod`, `pak`, `nexus`), including `mir` inline
  payloads and `lrp` folder scanning. `modpack7z`/`.MODPACK7z` is gone (removed; refs are ignored).
  Container preference order: `exmodz > bundlezip > zip > modpackz > patchzip > patch7z > 7z >
  modpak7z > modpakz > exmod > pak > nexus > any other archive-looking key > legacy flat file`.
- **UE4SS components in normal containers**: any input's detected UE4SS folder (see `mods
  extract`; `.imc-import.json` wins over the detector) is emitted at `ue4ss/Mods/<Name>/<relative
  path>` (or `Icarus/Binaries/Win64/ue4ss/Mods/<Name>/...` with `--with-path`) - never inside
  `Paks/`, `_imc/` or the EXMOD spec - and listed as `ue4ss: [{ name, kind, ... }]` in
  `.modpack.json`. Differing same-name component folders across inputs keep the first in rank order,
  warn, and are listed in `--json` `conflicts`. Loader/framework files (`dwmapi.dll`, `UE4SS.dll`,
  `UE4SS-settings.ini`, `UE4SS.log`, `mods.txt`, `*.dmp`, `UE4SS_SDK_Backends/`) are never copied
  into components. A scanned input folder that directly contains `Scripts/*.lua`/`dlls/*.dll`
  (root component) contributes zero payload and ships as `ue4ss/Mods/<Name>/` (or under the game-root
  layout with `--with-path`; a bundle uses the same root); basenames
  `data`/`_imc`/`ue4ss`/`ue4ss mods`/`_ue4ss_install`/loader folder/framework mod names are never
  components. With no components the output is byte-identical to before (no empty `ue4ss/`, no
  recipe key). Old `ue4ss/<Name>/` trees are still accepted on read (Q7).
- **`--with-path`** (pack; alias `--withpath`; shared with deploy): place the carried UE4SS
  components under `Icarus/Binaries/Win64/ue4ss/Mods/<Name>/` instead of `ue4ss/Mods/<Name>/`
  (bundle root and normal containers alike; with `--with-ue4ss` the core goes under
  `Icarus/Binaries/Win64/` too).
- **`--with-ue4ss [<version>]`** (pack): include the verified official UE4SS core from the
  official release (never from user inputs). Bare = `latest` GitHub release; `latest` or an x.y.z
  version (leading `v` accepted); an unknown version exits `1` and lists the available releases.
  Placement per type/container (D-E/D-F/Q8): `exmod` → extracted core (`dwmapi.dll` + `ue4ss/**`)
  at the container root (or game-root paths with `--with-path`); `minimal`/`mixed`/`patch`/`bundle`
  → the release zip inside `_ue4ss_install/<asset>` (or extracted under the game-root paths with
  `--with-path`). A pack container records the core in its recipe/manifest and JSON `core`.
- **⚠️ UE4SS readme notice (D-I)**: readmes IMC generates carry the bold line `**⚠️ UE4SS is
  required — current UE4SS core version: <v>.**` right below the header (version =
  `--with-ue4ss <ver>` → container `core.version` → config pin `ue4ss_core_version` → locally
  installed managed core → `latest` only when none is known; never resolved over the network).
  Applies to `deploy --readme-detailed`, the repack merge-order `<pak base>.md` and the merged
  build's in-pak `readme.txt` - except `.modpack*` containers, which stay exempt (Q6: always handled
  by IMC), even with `--with-ue4ss`; EXMODZ containers carry no content-root `readme.txt`.
- **`<modpack ... />` readme tag**: generated readmes for 2+ mod builds end with a raw tag after
  three newlines (`\r\n` in CRLF files, `\n` otherwise, no trailing newline, no HTML comment
  wrapper): `<modpack version="..." createdAt="..." id="..." week="..." gameBuild="..." engine="..."
  packMode="..." />`. Fixed attribute order; null/empty attributes are skipped and values are
  XML-escaped. Emitted on the repack merge-order `<pak base>.md` (plain repack, every mode incl.
  `none`, `id` = owner-qualified merged mod id) and on `deploy --readme-detailed` (sidecar tag wins,
  else the container `.modpack.json` with `id` omitted); single-mod readmes and in-pak `readme.txt`
  stay untagged. Config `add_modpack_tag` (default `true`) switches the tag on/off for both generated
  readmes: `false` omits it from the repack merge-order `.md` and `deploy --readme-detailed` (the
  ⚠️ UE4SS notice and the `.modpack.json` recipe/`pack.version` are unaffected). `parseMergeList`
  skips the tag line and exposes it as `modpack`.
- **Bundle (`--type bundle`)**: no cross-mod merge. Each resolved input emits one numbered artifact
  at the zip root (`NN_<Name>.EXMODZ` for EXMOD rows, `NN_<Name>.patch.zip` for a CrystalFerrai
  patch, `NN_<Name>.MODPACKZ` for mixed/table dumps, `NN_<Name>.pak` for pak/payload-only; a
  multi-mod input container is expanded first so each archive is one mod). Archive numbers `01_`,
  `02_`, … are **contiguous over emitted archives** in rank order - pure-UE4SS records consume no
  number - while `.bundle.json` `mods[].order` stays the record order `1..N`. A payload-only mod
  whose resolved input is itself a single-mod `.pak` is copied **byte-for-byte** as `NN_<Name>.pak`
  (no rebuild); folders and containers still rebuild. Inputs with UE4SS folders put them at the
  zip root as `ue4ss/Mods/<Name>/...` (unprefixed, never inside the numbered archives; game-root
  paths with `--with-path`); a pure-UE4SS input
  has no archive, is recorded in `mods[]` with `type: "ue4ss"` plus the top-level `ue4ss[]`, and is
  **not** a merge contributor (1 data mod + 1 pure-UE4SS keeps the data mod's single-mod identity;
  2 data + 1 pure merges only the 2 data mods). `.bundle.json` is written last:
  `{schemaVersion: 1, kind: "imc-bundle", name, createdAt, mods: [{order, name, id?, version?,
  type, archive?, ue4ss?: [{name, kind}]}], ue4ss?: [{name, kind, path}]}` (readers ignore unknown
  keys, fall back to content detection without it, and trust `mods[]` order). `--name`, `--id`,
  `--out` and `--with-data` keep their container rules (a bundle with data-only inputs needs at
  least one mod archive or component, otherwise exit `3`: `bundle needs at least one mod archive
  or component`).
- **One channel per type.** No container carries another type's channel: `data/**/*.json` (merged
  table dumps) ship in **no** type by default, `*_Script.txt` exists only inside `mixed`'s `_imc/`,
  root `*.patch`/`mod.info` only in `patch`, `_imc/` only in `mixed`. Every merge still runs in full;
  a script or CF mod is packed like any other and its effect is baked into the derived rows/patches.
- **`exmod` rows are regenerated**: each merged table is diffed against the current game base and
  written as a fresh `<name>.EXMOD`; constituent EXMODs are not copied. A table the type cannot
  express (no game base, removed rows, `Defaults` change, non-round-tripping path, self-check
  failure) aborts with exit `3` and names the table, the reason and the alternatives (`--with-data`,
  `--type mixed`, `--type patch`) - never a silent drop. `patch` applies the same strict check to
  tables that cannot become a `.patch`.
- **`--with-data`**: also ship the merged `data/<category>/*.json` dumps at their content path
  (under `<name>/` for `exmod`), without replacing the type's own channel. IMM ignores payload table
  dumps while the manifest is present, so nothing applies twice. With `--with-data` an inexpressible
  table ships as its merged dump instead of aborting (warning, and `delta.payloadOnly` in `--json`).
- **`none` + `--with-data`** is the only way `none` may carry a build that touched tables; otherwise
  it exits `3` (`none` carries no table data at all).
- **`--name <base>`** renames the container **and** the inner identity: the `exmod` payload root,
  `Extracted Mods/<name>.EXMOD`, `mod.info` and the recipe's `base`. Placeholders: `<week>`,
  `<version>`, `<name>`/`<basename>` (the default base) and `<ext>` (empty); this is the same shared
  resolver as deploy's `--name`. Default base: the merged pack base (`IMC_Merged_Mod`, or the
  `--out <file>` base) for a merge, the mod's own name for a single mod; spaces become `_`.
- **`--id <id>`** sets the owner-qualified id written to the pack's `.EXMOD` header and `mod.info`
  (`owner/name`, `owner/`, or bare `name`; ladder `--id` > `IMC_MOD_ID_OWNER` > `mod_id_owner` > OS
  user > `imc-convert`). It is independent of `--name`: `--name` stays the payload-root/base name, while
  `--id` only changes the identity value. A source id that already carries an owner is preserved unless
  `--id` overrides it. `patch` containers also write `type: "patch"` into their info-only spec.
- **Version bump + `changed`**: every container bumps the spec `version` build counter
  (`<core>[-<pre>]+<n>`: `2.2` -> `2.2+1`, `2.2+1` -> `2.2+2`, author text `2.2+exp` -> `2.2+exp.1`)
  and writes a version-keyed `changed` entry right after `type` (after `version` in a type-less spec):
  `{"<new version>": {"date": "YYYY-MM-DD", "log": ["packed ..."]}}`. The counter continues from the
  spec the previous build left in the same build folder; a non-numeric version (`All`, `beta`, empty)
  is never bumped. `changed` is not written to `mod.info`; `mod.info.version` mirrors the bumped spec.
  A plain repack (`imc <mod> ...`) has no pack identity, so its bump/`changed` is prompt-only (the
  `--edit` AI prompt asks for it when it edits a spec).
- **`--out`**: a path ending in `\` or `/` is a **directory** (created if missing) and gets
  `<identity.fileName><selected-container-ext>`; anything else is a **file** kept verbatim (its own
  extension stays, or the container extension is appended only when the basename has no non-empty
  extension; trailing dots are stripped before appending). An explicit file extension that disagrees
  with `--container` is allowed but warns (text mode and `--json.warnings[]`) that extension-based
  readers may misroute it - the writer still follows `--container`. Note the behavior change: `--out
  D:\dist` (no trailing separator) now writes file `D:\dist.<ext>`; use `D:\dist\` for a directory.
  Default: `packed_dir` (relative under `app_temp_dir`, default `<app_temp_dir>\packed`). A re-run
  overwrites the container. Repacked `.pak` files keep using `pak_output_dir`.
- **Inputs and merge flags** are the repack ones: one mod or many, `--modlist`/stdin, `--week`,
  `--force`, `--force-uassets`, `--force-reorder`, `--merge-uassets`, `--edit`/`--editid`, `-f`.
  A `.MODPACKZ` input is a 7z container (a legacy zip `.MODPACKZ` is sniffed by magic bytes and
  still read as zip); the handler archives `.MODPAK7z`/`.MODPAKZ` are accepted inputs too
  (unpacked like a container holding `.pak` + `ue4ss/`).
- **Pack-only flags**: `--type` and `--container` are only valid with `imc pack`; `--preset` is
  valid with `imc pack` and `imc deploy`; on any other command they are refused (exit `1`).
- **Refused on `pack`** (usage error, exit `1`): `--recoverable`, `--recover-data-only`, `--deploy`,
  `--data <dir>` (that flag is the game-data override; `--with-data` ships dumps) and the deploy-only
  flags `--target`, `--compress`, `--readme`, `--secure`.
- **Archive shapes**: `.MODPACKZ`, `.EXMODZ`, `.zip`, `.patch.zip`, `.patch.7z`, `.7z` (plus the
  handler archives `.MODPAK7z`/`.MODPAKZ`) are read by `imc unpack`, `imc mods extract`, name
  resolution and a repack (`imc <name>.MODPACKZ`, or its unpacked tree); zip envelopes use
  Bun.Archive in wasm mode or the platform ZIP ladder in native mode, 7z envelopes (including
  `.MODPACKZ`) try native 7-Zip first with the embedded 7z wasm fallback (7-Zip only when
  `archive_backend="native"`); a legacy zip `.MODPACKZ` is sniffed by magic bytes and read as zip.
  `mixed`/`minimal` containers rebuild offline from their recipe and `_imc/`.
- **JSON**: streamed `mods` document with one object row per input mod in final merge order
  `{ok, error, name, dir, originInput, sourcePakPath?}` (same shape as repack rows); closing
  `ok`/`error` and nested summary `{type, name, container, containerType, ext, entries, bytes,
  backend, durationMs, withData, week, delta, ue4ss[], total, conflicts?, warnings[]}` for normal
  types. `backend`/`durationMs` name the archive writer backend (`7z-binary` installed 7-Zip binary,
  `7z-inbuild` embedded 7z wasm, `zip-inbuild` Bun.Archive, `zip-native-<binary>` native zip tools
  like `zip-native-tar`/`zip-native-unzip`/`zip-native-bsdtar`/`zip-native-zip`) and its elapsed
  time; the pack log line `container written: ...` ends with
  `(<backend>, <ms> ms)`. Before the write an info line names the container, entry count, total
  input size and format (`writing <kind> container (<type>, <entries> entries, <mb> MB, <zip|7z>) ->
  <path>`; bundle writes log the same `writing bundlezip container (...) -> <path>` line), and
  interactive TTY runs show the transient compression progress bar while the archive is written. `total` is
  the input count (`packMods.length`); `containerType` is the
  selected `--container` token (or its default), `ext` is the actual output extension (the
  directory container extension, or the explicit file's own extension / appended container
  extension); `delta` is `{rows, patches, dumps, payloadOnly[]}` for `exmod`/`patch` and `null`
  otherwise; `payloadOnly[]` names tables that shipped as dumps; `ue4ss` is
  `[{name, kind, folder, entries}]`; `conflicts` (`[{name, kept, skipped}]`) appears only when
  non-empty. For `bundle` the summary is `{type: "bundle", name, container, containerType:
  "bundlezip", ext, entries, bytes, backend, durationMs, withData, week, delta: null, ue4ss[],
  total, conflicts: [], bundle: {mods, file, archives}, warnings[]}` (`conflicts` is always an
  array; `bundle.file` is
  the first archive or `null`, `bundle.mods` mirrors the manifest `mods[]`). A failure closes with
  `ok:false`, `error:["abort","PACK_FAILED","<msg>"]` and the same fields with `container:null`,
  `ext:null`, `entries:0`, `bytes:0`, `backend:null`, `durationMs:null`, `delta:null`, `ue4ss:[]`,
  `total` (and `bundle:null` for a bundle). `core` is the `--with-ue4ss` summary `{version, asset,
  placement, folder, entry, verified, sha256}` or `null` (also mirrored in `.modpack.json` /
  `.bundle.json`).
- **Exit**: `0` container written, `1` usage error, `3` merge/expressibility failure (including a
  bundle with no mod archive or component), missing 7-Zip for a 7z envelope with
  `archive_backend="native"`, name collision or archive write failure.

```powershell
imc pack Alpha --type exmod                                  # Alpha.EXMODZ (IMM-native: rows + payload)
imc pack Alpha Beta --type mixed                             # IMC_Merged_Mod.MODPACKZ (offline rebuild)
imc pack Alpha --type patch --name "Alpha Patch"             # Alpha_Patch.patch.zip (CrystalFerrai set)
imc pack Alpha --type none --with-data --out D:\dist\        # D:\dist\Alpha.MODPACKZ (payload + dumps)
imc pack Alpha --type mixed                                 # Alpha.MODPACKZ (7z envelope: 7-Zip first, 7z wasm fallback)
imc pack Alpha --type patch --container 7z --out C:\out\A.7z # C:\out\A.7z
imc pack Alpha --type exmod --out D:\dist\Alpha_w<week>.EXMODZ
imc pack MkHatersBags --type bundle                          # MkHatersBags.bundle.zip (ue4ss/Mods/<Name>/ + .bundle.json)
imc pack Alpha --preset jkimm                                 # Alpha.EXMODZ (JimiK Mod Manager: exmod + exmodz)
imc pack Alpha Beta --preset cfimm                            # IMC_Merged_Mod.patch.zip (CrystalFerrai Mod Manager: patch + patchzip)
imc pack MkHatersBags --preset slimm                          # MkHatersBags.bundle.zip (Starlink Mod Manager: bundle + bundlezip)
imc pack Alpha --preset imcmm                                 # Alpha.MODPACKZ (IMC Mod Manager: patch + modpackz, 7z; 7-Zip first, embedded 7z wasm fallback)
imc pack Alpha --preset jkimm --type mixed                    # override only the type: mixed + exmodz
imc pack Alpha --preset imcmm --container zip                 # override only the container: patch + zip
imc pack Alpha --type exmod --with-ue4ss 4.0.0                # exmod + verified UE4SS 4.0.0 core (dwmapi.dll + ue4ss/) at the root
imc pack Alpha --type mixed --with-ue4ss                      # mixed + latest core zip under _ue4ss_install/
imc pack Alpha --type mixed --with-path                       # components under Icarus/Binaries/Win64/ue4ss/Mods/<Name>/
```

## setup

```powershell
imc setup <target> [--force] [--json]
imc setup repak [--check] [--force] [--json]
imc setup imc-handler [--unregister] [--dry-run] [--json]
imc setup nxm-handler [<token>] [--unregister] [--dry-run] [--json]
imc setup ue4ss [latest|<version>] [--pin|--unpin] [--force] [--uninstall] [--json]
imc setup uassetapi [--json]
imc setup opencode [now] [--force] [--latest] [--json]
imc setup rclone [now] [--json]
imc setup wiki [--force] [--json]
imc setup autocomplete [<shell>|all] [--show] [--json]
```

Each step is standalone; `setup all` runs them in dependency order: imc-handler → 7zip → uassetapi
(informational) → pak tool → ue4ss → data → specs → `registry.json` → repos → mods → migrate → mergeoptions,
then ends with the five informational helpers `rclone`, `opencode`, `wiki`, `autocomplete` and `nxm-handler`.
Direct `setup rclone` and `setup duckcli` always print the full instructions, even when the tool is
installed; direct `setup opencode` always prints the availability/local-install status block and
then the instructions (even when installed).
`setup opencode now` is the explicit installer for the internal OpenCode instance (never run by
`setup all`); `--latest` (only with `now`) ignores the pin and installs the newest stable release.
`setup rclone now` is the explicit installer for the cached rclone upload helper (never run by
`setup all`): it downloads the pinned release into `config.rclone_dir` and is then picked up by
`imc deploy` automatically (PATH copy first, cached copy second). Inside `setup all`, `setup rclone` and `setup opencode` print a short status when rclone / OpenCode
(or another configured AI harness, or a local internal OpenCode install) is present, and the full
instructions only when it is missing; `setup duckcli` is **not run by `setup all`** (direct target
only). `setup wiki` is info-only inside `setup all`: it reports the local wiki state and
prints `imc setup wiki [--force]` without touching the network. `setup autocomplete` is info-only
inside `setup all` too: it prints the `imc setup autocomplete <shell>|all` install hint and shell
list without editing any rc/profile file. `setup all` ends by
naming the only
target it did **not** trigger: the unselected pak tool (`unrealpak`, or `repak` when
`pak_tool="unrealpak"`). `setup nxm-handler` is **never run by `setup all`** (registering it
replaces Vortex/Mod Organizer as the current user's `nxm://` handler): the final report only prints
whether it is registered, what it is good for, and the `imc setup nxm-handler` install hint
(remove it with `imc setup nxm-handler --unregister`). `uassetapi` is informational: the backend is a build property, not an
installation, so a build without the bundle still leaves `setup all` successful (the step names the
`--ue5` rebuild). `setup 7zip` installs the external 7-Zip tried first for 7z archives in the
default `archive_backend: "wasm"` (embedded 7z wasm is the fallback) and required by
`archive_backend: "native"`; the fallback handles 7z envelopes without it.

- **Positionals**: `<target>` — `7zip`, `repak`, `unrealpak`, `ue4ss`, `uassetapi`, `data`, `specs`,
  `registry.json`, `repos`, `mods`, `migrate`, `mergeoptions`, `imc-handler`, `nxm-handler`,
  `opencode`, `rclone`, `duckcli`, `wiki`, `autocomplete`, `all`.
- **JSON**: stdout is **one valid JSON document** streamed as `{"steps": [` with one compact row
  `{"ok":<bool>,"error":<null|["abort","<KEY>","<msg>"]>,"name":"<step>","details":["..."]}` per
  finished step (`details` is the string list of human lines logged while that step ran, same text
  as stderr, in order), `,` lines between rows, then the closing tail:
  `], "ok": <bool>, "error": <null|["abort","<KEY>","<msg>"]>, "summary":` followed by the compact
  summary object `{"...targetExtras","target":"<target>","total":<steps>,"warnings":[...]}` alone
  on its line.
  The `steps` list contains only steps that actually ran (skipped
  steps are absent; a `mergeoptions` row whose work is gated still appears with `ok:false`).
  Lines logged after the step loop (the `setup all` footer, engine fingerprint, missing pak-tool
  failure) are not attached to the last step's `details`.
  `setup all`'s steps include the information-only `uassetapi` step and the trailing
  `rclone`/`opencode`/`wiki`/`autocomplete`/`nxm-handler` reports (`duckcli` is never part of
  `setup all`); the not-triggered list is printed in text mode only. `setup all`'s summary additionally carries `engine` (the same cached engine/pak
  fingerprint `imc status` reports) and prints its four text lines when a game is configured.
  - The summary `error` is `null` on success and `["abort", "SETUP_<STEP_UPPER_SNAKE>_FAILED",
    "<msg>"]` (or `SETUP_FAILED` / `COMMAND_ABORTED` for a top-level throw) when the step aborts;
    the failing step row carries `"error":["abort","<its-own-key>","<msg>"]` and `ok:false`.
  - Rich target fields live in the nested summary: `setup repak --check` adds `check, installed,
    pinned, matches`; direct `setup ue4ss` keeps the status fields or the install/uninstall report
    fields (below; install includes the ZIP extraction `backend`/`durationMs`); direct failures add
    `action, code`. Human/progress lines (and warnings) stay on
    stderr; setup extraction lines append `(backend <name>, <ms> ms)`; warnings are collected into
    `summary.warnings`.
- **Exit**: `0` usable, `3` setup failure, `1` on a thrown error. `setup ue4ss` keeps its own codes:
  `0` success/status/already absent, `1` usage/download/hash/layout/IO error, unsupported version
  or no game folder on a write, `3` unmanaged/partial safety refusal (`unmanaged-conflict` on
  install, `not-managed` on uninstall).

`setup data` prepares the versioned cache for the installed build. An explicit `setup data` leaves
real tables on disk: a fingerprint-current FULL dump is reused, and a missing, stale or marker-only
cache is unpacked in full (a direct-mode marker alone does not count as data). Without `--force`
this is the only path that dumps: `setup all`, pack auto-preparation and `imc convert --fresh` keep
the cheap direct-mode marker and extract tables from `data.pak` per merge/convert. `--force` is the
recovery path: it **always** unpacks the complete game data, even in direct mode - the folder is
purged first (stale tables and a corrupt or partial dump cannot survive) and every table `data.pak`
ships is written. The result is a full dump (`meta.direct=false`), which later runs keep and use. A
missing `data.pak` fails every mode (`Data pak not found ... set icarus_content_path`).

`setup data --week <n>` / `--depot <num|dir>` caches a **stored depot's tables only** (the same target
rules as `convert`: a listing number or a folder). `data.pak` is unpacked in full with `repak` into
`<game_data_dir>/depot_w<n>[-k]` and stamped with `.cache.json` (`source:"depot"`, week, manifest id;
the raw depot stays in `depots_dir` and is not copied). `--week` and `--depot` are mutually exclusive;
an existing same-week cache is reused unless `--force` replaces it with a different manifest. A depot
holds tables only for this path - asset work needs `convert --depot <dir>` on the depot root (D18).
`imc data` lists those caches in its `Depots` section (they never enter the steamcmd update
comparison).

`setup repak --check` is **read-only**: it reports the installed `repak --version` against the pinned
release and exits `0` on a match, `3` when repak is missing or the version differs. `--json` streams
the step row inside the `steps` document and closes with
`{ok, error, check:true, installed, pinned, matches, target:"repak", warnings}` (error triplet
`["abort", "SETUP_REPAK_CHECK_FAILED", "…"]` on a missing/mismatched repak, exit `3`). `--force`
removes the existing binary and re-downloads the pinned release (the normal way to recover a broken
or outdated `repak`). `--check` and `--force` are contradictory, so combining them is refused
(exit `1`); run the read-only check first, then `--force` only if it reports a mismatch.

`setup ue4ss` manages the **UE4SS v4 core** in the documented v4 layout only:
`<Win64>/dwmapi.dll` (the proxy) plus `<Win64>/ue4ss/` (`UE4SS.dll`, `UE4SS-settings.ini`,
`Mods/mods.txt`, built-in mods). `<Win64>` is derived from `icarus_content_path`
(`<Icarus>/Binaries/Win64`) or overridden by `ue4ss_win64_dir`. The release catalog is **dynamic**:
`latest` resolves the GitHub latest release (`/releases/latest`), a version resolves
`/releases/tags/v<version>` (leading `v` accepted), and the built-in verified **4.0.0** release is
the offline fallback for `latest` only (built-in releases are size + SHA-256 verified; dynamic
releases are layout-validated and their observed SHA-256 recorded). An unknown version exits `1`
and lists the available versions. Downloads reuse `<app_temp_dir>/downloads/<asset>`. The old flat
layout (`<Win64>/UE4SS.dll`, `<Win64>/Mods/`) is **never managed, migrated or deleted**: it is
detected, reported and backed up unchanged when present during an install.

- **No flag**: read-only status block (Win64 dir, installed/managed/matches-pin, `dwmapi.dll` and
  `ue4ss/UE4SS.dll` presence, user mods under `ue4ss/Mods`, log, managed-install record, external
  `ModsFolderPath`/`ModsFolderPaths`/`ControllingModsTxt`/`UE4SS_MODS_PATHS` overrides, legacy
  notice, backups) plus the manual install/uninstall help (with a blank line above
  `How to install UE4SS:`); writes nothing and exits `0` (even when the game folder is unresolved,
  with `resolved:false`).
- **Version pin** (`ue4ss_core_version`): `null`/empty = unpinned (`latest`). A pinned version
  (e.g. `"4.0.0"`) is what `setup ue4ss` without an operand, `setup all` and deploy auto-install
  install/require. The read-only status shows `pin`, `pinned` (`pin` or `latest`) and `matches`
  (true when unpinned, or the installed core matches the pin).
- **`latest|<version>`**: explicit install mode (trigger `cli-install`, `force:false`): downloads
  (or reuses the cache), verifies and stages that release with the same backup/atomic/additive
  rules as below. A fresh install or a reinstall/repair of an IMC-managed core proceeds; the
  version operand wins over the configured pin. An unmanaged/partial v4 install is refused with
  exit `3` (`unmanaged-conflict`, hint `imc setup ue4ss latest --force`).
- **`--force`** (bare): install mode with `force:true` (trigger `cli-force`): installs/reinstalls
  /repairs the pinned core (or `latest`), also backs up and replaces an unmanaged/partial v4
  install. With a version operand, installs that version.
- **Installer rules**: downloads (or reuses the cache), verifies and stages the release, backs up
  any existing loader to `<app_temp_dir>/backups/ue4ss-loader/ue4ss_<stamp>/` (last 5 kept per
  label), installs with atomic writes and `dwmapi.dll` written **last**; additive only (existing
  non-framework mods under `ue4ss/Mods/`, `mods.txt`, `UE4SS.log` are kept; a player-modified
  `UE4SS-settings.ini` is kept and the release default is written beside it as
  `UE4SS-settings.default.ini`). A marker `ue4ss/UE4SS.imc-build.json` is written, the core record
  `<app_temp_dir>/installs/icarus/ue4ss-core.json` (with `version`, `asset`, `sha256`, `source`)
  and `<app_temp_dir>/installs/history.jsonl` are updated. A write failure after the backup rolls
  the loader back. An unmanaged/partial v4 install (proxy or core without the IMC marker/record) is
  refused with exit `3` (`unmanaged-conflict`) unless `--force` is given, which backs it up first.
  Changing from a record of another core version with C++ (`dlls/*.dll`) user mods present adds an
  ABI warning. `--json`: step row then closing summary whose nested `summary` carries
  `{action:"install", version, pinned, pin, source, filesWritten, backupDir, preserved[],
  legacyLeft, recordPath, marker, backend, durationMs}` plus `target:"ue4ss"` and `warnings[]`
  (no top-level `extras`).
- **`--pin` / `--unpin`**: `--pin` installs the currently installed core version (or `latest` when
  none is installed) and persists the resolved version in `ue4ss_core_version`; `<version> --pin`
  installs that version and pins it. `--unpin` clears the pin (`ue4ss_core_version = null`) and
  installs `latest` (or the given version operand) - the old pin never influences the install. The
  pin is written only after a successful install.
- **`--uninstall`**: backs up the loader to `<app_temp_dir>/backups/ue4ss-loader/uninstall_<stamp>/`,
  removes `dwmapi.dll` **first**, then deletes only unchanged IMC-owned core files under `ue4ss/`
  (hash-checked against the record) plus the marker and record; keeps non-framework user mods,
  player-modified settings/default files (with a warning), `UE4SS.log`, `.dmp` files and unknown
  files; legacy flat files stay untouched; appends a `uninstall` history entry; exits `0` also when
  nothing is installed (`wasInstalled:false`, no backup). `--unpin` combined with `--uninstall` also
  clears the pin. An unmanaged/partial v4 install is refused with exit `3` (`not-managed`, hint
  `imc setup ue4ss --force --uninstall`); adding `--force` removes the v4 core paths (still keeping
  non-framework user mods). `--json`: step row then closing summary whose nested `summary` carries
  `{action:"uninstall", removed[], kept[], backupDir, legacyLeft, wasInstalled, pin}` plus
  `target:"ue4ss"` and `warnings[]`.
- Direct failures (and the read-only status when it throws) emit the failed step row then the
  closing summary with `ok:false`, `error:["abort","<key>","<msg>"]` and nested summary
  `{action, code, target:"ue4ss", ...}`, where `code` is one of `unmanaged-conflict`, `not-managed`,
  `unsupported-version`, `hash-mismatch`, `download-failed`, `layout-invalid`, `io-failed`,
  `no-game-dir`.
- Inside `setup all`, the `ue4ss` step installs the pinned (or latest) core (trigger `setup-all`)
  when the game folder resolves and nothing is installed; a matching IMC-managed install is
  skipped (re-run is a no-op); an unresolved game folder prints an info line and does not fail the
  chain; unmanaged, partial or legacy-only layouts are reported only unless `--force` is given.
  `setup all` uses the streamed `steps` document above (step rows + closing summary) and collects
  the step's warnings.
- Flags/operands: `--force`, `--uninstall`, `--pin` and `--unpin` are valid only on `setup ue4ss`
  (elsewhere exit `1`); at most one version operand (`latest` or `x.y.z`, leading `v` accepted);
  `--pin` cannot be combined with `--unpin` or `--uninstall`; a version operand cannot be combined
  with `--uninstall` (all exit `1`). `now` is **not valid for `ue4ss`** any more (still for
  `setup opencode`). Config keys: `ue4ss_core_version` (normalized version pin, `null`/empty =
  unpinned/latest; any non-version value exits `1` and writes nothing), `ue4ss_win64_dir` (optional
  Win64 override).

`setup uassetapi` reports the **cooked-asset backend this build can use** (`uasset-wasm2`, from
`ref/uasset-wasm2`, transpiled to a WASI component and compiled into `imc`). It is information only:
no download, no sidecar, no build step. The UE5-capable bundle is compiled in by the maintainer's
`builder/build_bun.mjs --ue5` (source runs include it); a compiled build made without `--ue5`
reports `no UE5 backend available` with the `build:bun -- --ue5` rebuild hint and exits `3`. Inside
`setup all` the step is informational: a build without the bundle does not fail the run. Enable
the backend per run with an `-c` overlay `{"asset_backend":"uassetapi"}` or persist it in the config
store; `imc status` shows the selected backend and what it can write.

A **native sidecar** is still recognized when present (`UASSET_WASM2_BIN`, a binary under
`<app temp>/uasset-wasm2/`, a dev checkout's `ref/uasset-wasm2/dist/`, or a PATH hit) and overrides
the embedded bundle for development; `setup uassetapi` reports it but never builds or deploys one.

`setup imc-handler` registers `imc://` as a **per-user** protocol handler so a link such as
`imc://download/Some_Mod` (or `imc://Some_Mod`) runs `imc mods download "<uri>"`. Windows writes
`HKCU\Software\Classes\imc` (no admin); Linux writes `~/.local/share/applications/imc-handler.desktop`
and sets `xdg-mime`; macOS prints the `.app`-bundle instructions (a bare binary cannot own a URL
scheme). `--unregister` removes only imc's own key/file, `--dry-run` prints the exact plan without
changing anything, and `setup all` includes the step on supported systems. `imc://docs/*` stays the
MCP resource namespace and is never downloaded.

`setup nxm-handler` registers `nxm://` (NexusMods' "Mod manager download" links) in the same
per-user, reversible way: Windows writes `HKCU\Software\Classes\nxm`, Linux writes
`~/.local/share/applications/nxm-handler.desktop` + `xdg-mime default nxm-handler.desktop
x-scheme-handler/nxm`, macOS prints the `.app`-bundle instructions. **⚠️ It is opt-in and never
installed by `setup all`** - registering it makes `imc` the handler instead of Vortex or Mod
Organizer, so every `nxm://` click for the current user opens `imc mods download "<uri>"` (the
download accepts the link as-is: no new grammar; an exact-file link works on a free account once a
NexusMods API key is configured, see `mods download`).
Inside `setup all` the step is information-only: it reports whether `nxm://` is registered, what it
is good for, and prints the install hint. Run `imc setup nxm-handler` yourself to register it,
`imc setup nxm-handler --dry-run` to print the exact plan first, and `imc setup nxm-handler
--unregister` to remove imc's own key/file and restore a previously saved foreign handler
registration from `<app_temp_dir>/nxm_handler_restore.json` when one was backed up. Registered
commands point at the running executable (a source checkout registers the absolute `bun` +
`imc.ts` paths): re-run the step after moving it.

- **Optional token** (`imc setup nxm-handler <token>`): saves the trimmed NexusMods API key to
  `config.json` as `nexusmods_apikey` (the same key `mods download` uses; get one at
  `https://www.nexusmods.com/settings/api-keys`). The API key itself is **never** backed up. The
  token is never echoed in output or errors; empty/whitespace/control-character tokens and extra
  operands are refused. It cannot be combined with `--unregister`. Without a token, registration
  leaves `nexusmods_apikey` unchanged.
- **Previous-handler snapshot / restore**: before imc replaces a foreign `nxm://` handler
  (Windows/Linux), its registration is saved once to `<app_temp_dir>/nxm_handler_restore.json`
  (`{"version":1,"kind":"nxm-handler-restore",…}`): Windows stores the raw `reg.exe export` of
  `HKCU\Software\Classes\nxm` (base64), Linux stores the previous `xdg-mime` default desktop id.
  Repeated registrations keep the original restore file; nothing is written when no handler or
  imc's own handler was registered, and a capture error aborts registration. `--unregister` clears
  `nexusmods_apikey` (`null`), restores the saved handler, then removes the restore file; with no
  restore file it just removes imc's handler and clears the key. A corrupt restore file makes
  `--unregister` warn and leave handler/config/restore file unchanged (a registration replaces it
  when a foreign handler was captured, and removes it when there is none/imc's own); a failed
  restore keeps it for a retry.
- **Vortex previous handler** (Windows): when the cached previous handler's `shell\open\command`
  executable is `Vortex.exe` (case-insensitive basename; the path comes from
  `nxm_handler_restore.json`, never hardcoded), registration also turns Vortex's own NXM handling
  off (`Vortex.exe --get settings.downloads`, then `Vortex.exe --set settings.nexus.associateNXM=false`;
  builds exposing `settings.downloads.handleProtocol` get that key instead) so Vortex does not
  re-register itself as the `nxm://` handler on its next start. `--unregister` sets the same key to
  `true` again after the handler is restored. A failed toggle or a missing `Vortex.exe` only warns
  (the handler registration/restore itself still succeeds); `--dry-run` prints the plan without
  launching Vortex; non-Vortex previous handlers (e.g. Mod Organizer) are never touched.
- **Non-Icarus links**: the saved restore file is also read by `mods download` to forward a valid
  `nxm://` link that is not an Icarus link (any domain other than `icarus` - another NexusMods game
  domain or a foreign host) to that previous handler (see `mods download`);
  missing/corrupt caches fail such a link with `NXM_FORWARD_NO_HANDLER` /
  `NXM_FORWARD_INVALID_CACHE` (never forwarded to a guessed app).
- **Dry-run / safety**: `--dry-run` prints the planned handler, restore-file and key actions and
  changes nothing (no capture, no config write, no restore file); `setup all` never touches config
  or the restore file. Config and restore-file writes happen only when the handler step itself
  succeeds. Output never prints key values.

Besides a mod name, the handler also accepts **one http(s) URL operand**, so a download page can link
straight to a file: `imc://https://host/file.zip` as provided, or the form a browser serializes it to
(`imc://https//host/file.zip` - host `https`, empty port dropped). It is then downloaded exactly like
`imc mods download "https://host/file.zip"` (no repo resolution), and a file whose name contains
`modpack` still gets the post-download deploy offer (see **Handler triggers** under
[`mods download`](#mods-download)). Only `http`/`https` are accepted
and both are downloaded (each redirect hop picks its own transport, so an `http` link that upgrades to
`https` still works); `file:`, `javascript:` and every other scheme stay grammar errors. When the run
was started from an `imc://` or `nxm://` operand, the console is held open with
`Press any key to close this window...` so the download output stays readable (never in `--json` or a
piped run), and the run ends with one blank line then a single colored result line - green
`Downloaded mods: <operands>` on success, red `Failed to download: <failed>` (partial:
`Downloaded mods: a | Failed to download: b`; a confirmed deploy failure appends ` | Deploy failed`;
`No mods downloaded` when nothing was written). A forwarded-only non-Icarus `nxm://` run instead prints
only the one green `Forwarded to previous nxm:// handler: <operand>` line (no duplicate result line),
then the countdown `Closing in 00:04...` (updated in place each second) from config
`nxm_forward_timeout` (`"mm:ss"`, default `"00:04"` = 4 seconds; invalid values warn and fall back to
the default) and closes its own window without a keypress. Top-level errors print the same blank line +
red line (`Main error: <message>` for unexpected errors, without a stack). `--json` output is
unchanged.

`setup opencode` is **information only** by default. It prints a status block naming each
OpenCode install found - the external CLI (desktop bundle / `opencode-cli` / legacy `opencode`,
with version when `-v` reports one: `OpenCode is installed at <path> (version <x>).`) and the local
internal copy in `config.opencode_dir` (`Local internal OpenCode is installed at <exe>
(version <x>).` or `Local internal OpenCode is not installed (expected at <exe>).`). Each install
is listed once; the one `imc` uses (the internal copy wins over an external CLI) carries
` - in use.`. When neither install exists it prints `OpenCode is not installed.` (or the other
configured AI harnesses that are available), followed by the full `OpenCode (free AI harness):`
instructions: the exact line `to install now locally, use imc setup opencode now`, the `managed`
pinned-install and `latest` hints (`imc setup opencode now --latest`), the npm/bun install
commands, the docs URL, free-model guidance and the `Then set it up:` steps (1. choose a free
model with `/models`, 2. select your own provider with `/connect`, 3. use it with IMC via
`imc help` and `e`). When either install is found that block is hidden and only the status block
plus those `Then set it up:` steps are printed. It never runs an installer, never edits config
and always exits `0`. External OpenCode detection is the resolved CLI path - Windows desktop CLI,
`opencode-cli` on PATH, or legacy `opencode` verified with `-v` + semver (see [AI agents and
OpenCode](#ai-agents-and-opencode)); the desktop GUI shim is never probed. External resolution
skips the internal rung so an internal install never hides a working external CLI. Versions come
from the binary's `-v` output (unknown when it does not run/report). `setup all` runs it after
`rclone` (before the info-only `wiki` report): a short status (both installs when present,
` - in use.` on the one `imc` uses) is printed when OpenCode, another harness or a local internal
install is present, and the full instructions otherwise.

`setup opencode now` **installs** the internal OpenCode instance into `config.opencode_dir`
(default `<app_temp_dir>\opencode`; relative values under `app_temp_dir`, absolute as-is). It
downloads the pinned OpenCode `v2.5.1` release asset for the current OS/arch from GitHub
(`opencode-windows-x64.zip` / `opencode-windows-arm64.zip` / `opencode-linux-x64.tar.gz` /
`opencode-linux-arm64.tar.gz` / `opencode-darwin-x64.zip` / `opencode-darwin-arm64.zip`; 32-bit and
`linux-arm` are unsupported and fail with exit `3`), unpacks it to `<opencode_dir>/opencode.exe`
(Windows) or `<opencode_dir>/opencode`, and writes `<opencode_dir>/config/opencode.jsonc` with
`"model": "opencode/deepseek-v4.1-flash-free"`, `"update": "disable"`, and read-deny permissions
for `.env*` and `*.key`. It verifies `-v`, proves config discovery
(`debug config --standalone` must list the internal config document with model
`opencode/deepseek-v4.1-flash-free` under `OPENCODE_CONFIG_DIR`), then runs a headless functional
check (`run --standalone "answer in short, if you are ready for prompt input"`, no `--model`
override) with `OPENCODE_CONFIG_DIR` pointing at the internal config folder and stdin ignored; a
config-discovery mismatch fails without running the functional check. The internal binary is
launched with `--standalone` too (forced unless the template already has `--standalone` or
`--server`), so the local config never depends on a global OpenCode config. An existing usable binary is reused (and reconfigured/checked); an unusable one is
re-downloaded; `--force` removes and re-downloads it. `--latest` ignores the pin: it resolves the
newest stable OpenCode release from GitHub (`/repos/anomalyco/opencode/releases/latest`) using the
same OS/arch asset map. With `--latest`, an existing internal binary is reused only when its `-v`
version matches the latest tag (otherwise it is updated); a lookup failure exits `3` without
downloading. `--force --latest` re-downloads the latest release. Exit `0` on success, `3` when
lookup, download, unpack, config, config-discovery check, version verification or the functional
check fails. `--json` uses the streamed `steps` document above. `now` is accepted only by `setup
opencode`; `--latest` only with `setup opencode now`; other operands and `--force`/`--latest`
without `now` are refused (exit `1`).

`setup rclone` is **information only** by default (never installs): it reports whether `rclone` is
installed (on `PATH` or in `config.rclone_dir`) and prints why to install it - much faster `imc deploy` uploads for `ftp(s)`/`dav(s)`, whole-folder
parallel uploads (`copy` with `--transfers`/`--checkers`), skips files already equal (`--size-only`,
so retried uploads continue where they stopped) and works without FTP data-session TLS quirks -
plus install commands (`imc setup rclone now` plus Windows `winget install Rclone.Rclone`, `choco
install rclone`, `scoop install rclone`, macOS `brew install rclone`, Linux
`https://rclone.org/install/`), the docs URL, and `rclone version` to verify. `imc setup rclone now`
**installs** the pinned rclone `v1.76.1` release into `config.rclone_dir` (`<rclone_dir>\rclone.exe`
on Windows, `<rclone_dir>/rclone` elsewhere; default `<app_temp_dir>\rclone`): it downloads the
OS/arch zip (`https://downloads.rclone.org/v1.76.1/`), unpacks it, moves the binary into
`rclone_dir`, verifies `rclone version` matches the pin, and reuses a cached binary that already
matches (a stale or unusable cached binary is re-downloaded); exit `3` on failure. There is no
`--force`/`--latest` for rclone. `imc deploy` tries rclone first for `ftp(s)`/`dav(s)` (a PATH copy
first, then the cached copy in `rclone_dir`), then `duck`, then `curl`; for other mapped cloud
schemes (`s3`, `b2`, `azure`, `smb`, `swift`, `gcs`, `qingstor`, `onedrive`, `dropbox`, `drive`,
`pcloud`, `mega`) it tries rclone first, then `duck`. `setup all` runs it (before `opencode`, info
only - never downloads): the short status when `rclone` is installed, the full why/install
instructions when it is missing.

`setup duckcli` is **information only** too: it reports whether Cyberduck CLI (`duck`) is on
`PATH` and prints install instructions for Windows/macOS/Linux. `duck` is the fallback for
`imc deploy` `ftp(s)`/`dav(s)` targets when rclone is missing or fails (recursive folder uploads +
TLS session resumption), the fallback for the other mapped cloud schemes (`s3`, `b2`, `azure`, `smb`,
...), and the only transport for unmapped schemes. It is **not run by `setup all`** (direct target
only); use `imc setup duckcli` to print it. Never installs.

`setup wiki` downloads the repository's `wiki/` tree from GitHub
(`BananaAcid/icarus-mod-cli`, branch `main`) into `<app_temp_dir>\wiki` (hardcoded folder, the same
placement rule as `<app_temp_dir>\repak`; no config key). GitHub's recursive tree API lists the
`wiki/` blobs, each file is downloaded from `raw.githubusercontent.com` and the repo `wiki/` prefix is
stripped, so the local folder mirrors the published tree (`index.md` + `pages/*.md`). A direct call
reuses an existing `index.md` unless `--force` (which refreshes it). Files download into a staging
folder and replace the local wiki only after every file and `index.md` arrived - a failed download
or tree request exits `3` and leaves the existing copy untouched. `--json` uses the streamed
`steps` document above. Inside `setup all` the step is info-only: it reports
whether the local wiki exists and prints `imc setup wiki [--force]`, never downloading.

`setup autocomplete [<shell>|all] [--show]` installs per-user shell completions for `imc` (bash,
zsh, fish, PowerShell 7+ `pwsh`, Windows PowerShell 5.1 `powershell`). The completion data lives
once in the packaged spec (`app/autocomplete/spec.json`: commands, subcommands, flags, value enums
and positional choices) and is rendered into the per-shell templates (embedded text assets in the
binary, so `--show` works offline and the compiled AOT build ships the same scripts); there is no
AI prompt template for completions - `imc help` is the AI help surface. Without an operand the OS
default shell is used (Windows: `powershell`; elsewhere the `$SHELL` basename when it is
bash/zsh/fish/pwsh, else `bash`); `all` installs every shell supported on this OS (Windows:
powershell, pwsh, bash, zsh, fish; elsewhere: bash, zsh, fish, pwsh). Each install writes the
rendered script into `%LOCALAPPDATA%\imc\autocomplete` (Windows) or
`${XDG_DATA_HOME:-~/.local/share}/imc/autocomplete` (elsewhere) and adds ONE managed block
(`# >>> imc autocomplete >>>` ... `# <<< imc autocomplete <<<`) to `~/.bashrc`, `~/.zshrc` or the
PowerShell profile (`Documents\WindowsPowerShell` / `Documents\PowerShell` on Windows;
`$XDG_CONFIG_HOME/powershell` or `~/.config/powershell` elsewhere); fish is a drop-in at
`${XDG_CONFIG_HOME:-~/.config}/fish/completions/imc.fish` with no profile edit. Re-running is
idempotent (an identical script is not rewritten; the managed block is replaced in place and all
content outside the markers is preserved byte-for-byte). An installed script embeds a snapshot of
the completion spec, so re-run `imc setup autocomplete [<shell>|all]` after an imc update to refresh
its commands/flags (a changed script is rewritten and logs `wrote <path>`). `--show` prints ONLY the rendered script
to stdout for redirection (`imc setup autocomplete --show > imc.bash`): it needs a single shell
(not `all`), cannot be combined with `--json`, works for `powershell` on any OS, and installs
nothing. Installing `powershell` (Windows PowerShell 5.1) is refused off Windows. Exit `0` success,
`1` validation errors (unknown shell, extra operand, `--show` misuse, `--force` is refused), `3`
I/O failure. Inside `setup all` the step is info-only: it prints the
`imc setup autocomplete <shell>|all` hint and shell list and never edits rc/profile files.

| flag | values | meaning |
| --- | --- | --- |
| `--force` | - | `setup data`/`all`: ALWAYS re-extract the complete game data (direct mode bypassed; the cache folder is purged first, so the result is exactly what `data.pak` ships); with `setup data --week/--depot` it replaces an existing same-week depot table cache; `setup repak`: remove and re-download the pinned binary; `setup wiki`: refresh the downloaded local wiki; `setup opencode now`: remove and re-download the internal OpenCode binary; `setup ue4ss [<version>|latest]`: install/reinstall/repair the requested (or pinned, else latest) UE4SS core; replaces an unmanaged/partial v4 install (backed up first; without `--force` an unmanaged/partial install is refused with exit `3`); with `--uninstall`, `--force` also removes an unmanaged/partial v4 install). Every other `setup` target has no `--force` switch and rejects it (exit `1`), including `setup opencode` without `now` |
| `--week` | integer | `setup data` only: unpack the stored `depot_w<n>[-k]` depot's tables for release week n into `game_data_dir` (mutually exclusive with `--depot`; a miss is an error) |
| `--depot` | num or dir | `setup data` only: same target rules as `convert --depot <num\|dir>` (a listing number or a folder); unpack that depot's tables into `game_data_dir` |
| `--check` | — | `setup repak` only: report the installed version against the pin (exit `0` match, `3` missing/mismatch); changes nothing and cannot be combined with `--force` |
| `--latest` | — | `setup opencode now` only: ignore the pinned release and download/install the latest stable OpenCode release from GitHub; reuses an existing binary only when its version matches the latest tag; refused on every other target or without `now` (exit `1`) |
| `--unregister` | - | `setup imc-handler` / `setup nxm-handler` only: remove the per-user scheme registration (only imc's own key/file); on `nxm-handler` it also clears `nexusmods_apikey`, restores any saved previous handler registration from `<app_temp_dir>/nxm_handler_restore.json` (removing that file), and when that previous handler was `Vortex.exe` re-enables Vortex's own nxm:// handling (`Vortex.exe --set settings.nexus.associateNXM=true`) |
| `--dry-run` | - | `setup imc-handler` / `setup nxm-handler` only: print the plan (handler, restore file, key and Vortex-toggle actions), change nothing |
| `--uninstall` | - | `setup ue4ss` only: remove the IMC-managed UE4SS v4 core (`dwmapi.dll` first, backup first, user mods and modified settings kept; unmanaged/partial needs `--force --uninstall`); refused on every other target (exit `1`) |
| `--pin` / `--unpin` | - | `setup ue4ss` only: `--pin` installs the installed version (latest when none) and pins it in `ue4ss_core_version`; `--unpin` clears the pin (and installs latest unless a version operand is given; with `--uninstall` it also clears the pin); refused elsewhere and mutually exclusive with each other / `--pin` with `--uninstall` (exit `1`) |
| `--show` | - | `setup autocomplete` only: print the rendered completion script to stdout and exit (installs nothing; one shell, not `all`; cannot be combined with `--json`; redirect with `imc setup autocomplete --show > imc.bash`) |

## config

```powershell
imc config ["<search term>"] [--descriptions] [--initial] [--json]
imc config set <exact_config_key> <json-compatible value> [--json]
imc config reset <exact_config_key> [--json]
```

Print every effective config key, value and description (defaults + `config.json` store), followed
by the two resolved runtime keys `gameMods` and `permissiblePath`; optionally search keys/values, or
edit the user store with `set` / `reset`.

- **Default**: text report. On an interactive TTY the report is colorized through the shared color
  gate (`NO_COLOR` wins, `FORCE_COLOR` forces, `TERM=dumb`/pipes stay plain); plain text is
  byte-identical to the colored output with ANSI stripped, and `--json` is always plain.
- **`["<search term>"]`**: optional single search term (quote it). Searches **keys and values only**
  (descriptions are never matched): a term without glob characters is a case-insensitive substring;
  a term containing `*` or `?` is an anchored, case-insensitive glob over the whole key or value
  (`imc config "*path*"`, `imc config "?cp_http_*"`). Searched values are the displayed/masked values,
  so a real secret value never matches. With `--initial` only bundled keys are searched; resolved
  keys (`gameMods`, `permissiblePath`) match only in the effective view. No match still exits `0`:
  `--json` prints `{}` on stdout and the hint on stderr; text prints the normal header then
  `No config keys or values match "<term>".` plus a hint with a simple glob example
  (`imc config "*path*"`).
- **`--json`**: the effective config object plus `gameMods` and `permissiblePath` as **top-level**
  string keys (there is no `paths` block). `gameMods` is the resolved deploy folder;
  `permissiblePath` is the selected Config-Location base (where `config.json` / `prompts.json` /
  `registry.json` live). With a search term the object contains only matching keys.
- **`--descriptions`**: `{ "<key>": "<description>" }` instead of values (text: one
  `key: description` line). Includes `gameMods` and `permissiblePath`; combines with a search term.
- **`--initial`**: the bundled `package.json` `config` values (the original shipped defaults), with
  no store merge and no resolved runtime keys.
- **`--initial --descriptions`**: `{ "<key>": { "description": "...", "initial": <value> } }` for
  the bundled keys.
- **`set <exact_config_key> <json-compatible value>`**: sets/replaces the key in the user config
  store (`config.json`). The key must exist in the bundled `package.json` `config` (PJC); an unknown
  key exits `1` with `... does not exist ...`. The value is parsed with `JSON.parse`, so strings
  need double quotes (`imc config set mod_id_owner "\"alice\""`), while booleans, numbers, `null`,
  arrays and objects are JSON literals (`imc config set debug true`,
  `imc config set mcp_http_port 9000`, `imc config set registries '[]'`); invalid JSON exits `1`.
  The key is **always written explicitly** to `config.json`, even when the value equals the PJC
  default - the user may want the default pinned/visible in the store (it then shows `[store]` in
  `imc config`); only `reset` removes it. Unknown store-only keys already in `config.json` are
  preserved. Text prints `config set: <key> = <value>   [store]`; `--json` prints
  `{ "action": "set", "key": "...", "value": <value>, "changed": true|false }`
  (secret-like values masked as `***`). `--descriptions`/`--initial` are refused with `set`.
- **`reset <exact_config_key>`**: removes the key from `config.json` (whether it holds an override
  or an explicitly set default value), so the package default applies again. An unknown key (not in
  the PJC) exits `1` with `does not exist`; resetting a key that is not in `config.json` exits `0`,
  prints `config reset: <key> is already at the package default (<value>)`, and writes nothing.
  Text for a removed key prints `config reset: <key> = <default>   [default - removed from store]`;
  `--json` prints
  `{ "action": "reset", "key": "...", "value": <default>, "alreadyDefault": true|false, "changed": true|false }`
  (masked when secret). Resetting `pak_tool` also clears the legacy `force_unrealpak` boolean.
  `--descriptions`/`--initial` are refused with `reset`.
- **Exit codes**: `0` success (including search with no match and reset of a key not in the store);
  `1` usage/validation errors (bad arity, unknown flag, unknown PJC key, invalid JSON value, store
  write failure). A failed `--json` run still emits one parseable JSON failure document on stdout.
- **User store only**: `set`/`reset` edit the live user store (`store:` path); a `-c/--config`
  overlay is never persisted, and `--config` values stay in-memory for that run. Bootstrap-only keys
  such as `permissible_path_overwrite` apply from the next run.

`gameMods` / `permissiblePath` are computed per run and never written to the config store.

- **Secrets are masked**: config values whose key name looks like a credential (`apikey`, `api_key`,
  `token`, `secret`, `password` - including unknown store-only keys such as
  `nexusmods_apikey_project_*`) print as `***` in text and in `--json` when set; `null`/unset stays
  `null`. `--descriptions` prints no values, and `--initial` shows the shipped default (`null` for
  `nexusmods_apikey`).
- **`nexusmods_apikey`**: the NexusMods API key used by every Nexus download (config store or
  `-c` overlay); `imc setup nxm-handler <token>` writes it and `--unregister` clears it (see
  the `setup` section). Get a free key at `https://www.nexusmods.com/settings/api-keys`; precedence is env
  `IMC_NEXUSMODS_APIKEY` > this key > legacy env `IMC_NEXUS_API_KEY` > `<app dir>/credentials.json`
  (`{"nexus":{"apiKey":"…"}}` or flat `nexus_api_key`). Discovery/search stays anonymous.

## start (MCP server)

```powershell
imc start [mcp|mcp-stdio] [-c <overlay>] [--host <ip>] [--port <n>]
```

Host the long-running services. Bare `imc start` starts every **default** service; `mcp` is the only
default, so `imc start` and `imc start mcp` are the same server. `mcp-stdio` is **opt-in** (never
started by the bare form) - use it when a client only speaks the stdio transport.

| service | transport | endpoint |
| --- | --- | --- |
| `mcp` (default) | **Streamable HTTP** (MCP 2025-03-26 / 2025-06-18) | `POST http://<mcp_http_host>:<mcp_http_port>/mcp` |
| `mcp-stdio` | newline-delimited JSON-RPC 2.0 on stdin/stdout | none (a client launches the process) |

Streamable HTTP details (the `mcp` default):

- One endpoint, POST only. A JSON-RPC request returns `Content-Type: application/json` (the spec
  allows JSON or SSE; every client must accept JSON). A notification - or a batch with no request -
  returns `202 Accepted` with no body. `GET`/`DELETE` return `405` (`Allow: POST`): this server has no
  server-initiated streams and no sessions.
- `mcp_http_host` (default `127.0.0.1`, localhost only) and `mcp_http_port` (default `7331`, `0` =
  OS picks) in the config set the endpoint; the bound URL is logged to stderr. `0.0.0.0` exposes it
  with **no authentication**.
- `--host <ip>` and `--port <n>` override those keys for this run only (the config/default still
  applies when a flag is absent). `imc start mcp --host 0.0.0.0 --port 8100` listens on every
  interface on port `8100` (the banner still prints the loopback URL; remote clients use this
  machine's LAN IP); `--port` takes an integer `0-65535` (`0` = OS picks). Both flags are
  refused with `mcp-stdio`, which has no HTTP endpoint.
- The `Origin` header is validated against localhost (`403` otherwise, DNS-rebinding guard). A
  present but unsupported `MCP-Protocol-Version` header is a `400`; malformed JSON is `400` with
  `-32700`; a non-JSON `Content-Type` is `415`; any other path is `404`.

Both transports expose the same protocol surface:

- **Every command and flag is reachable**: typed tools cover `config`, `week`, `status`, `repos`,
  `data`, `game updates`, `mods list/download/extract/update/meta`, `unpack`, pack/merge, the
  `pack` container (`imc_pack_container`), `convert`, `setup`, `update` and the `help`/`ai` session;
  `imc_run` takes a complete argv for the long tail.
- **Real CLI, one grammar**: each tool invokes the actual `imc` child process (with `--json` by
  default) instead of reimplementing the command. The tool result carries stdout/stderr and the exit
  code; `isError` is true for a non-zero exit.
- **Resources**: `imc://docs/commands`, `imc://docs/examples`, `imc://docs/automation` and
  `imc://docs/faq` expose the local READMEs as `text/markdown`.
- **`-c/--config <file>`** is forwarded to every child, so one overlay can sandbox the whole MCP
  session (relative dirs still resolve from the server's working directory).
- **Interactive surfaces are refused**: `--edit` cannot run over MCP (no keyboard), and the
  `help`/`ai` tool always uses `--no-wait`. A human still runs `imc <mod> --edit` in a terminal.
- **Other flags are refused**: the service grammar is only the optional target plus `-c`, `--host`
  and `--port`, so a mistyped `imc start --deploy` errors instead of silently starting a server
  (house rule).

MCP client registration (source checkout; use `imc` as the command for an installed binary):

Streamable HTTP - run `imc start mcp` once yourself (or let the client spawn it) and point the
client at the URL:

```jsonc
// OpenCode (opencode.json / opencode.jsonc) - remote server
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

Stdio (the universal fallback):

```jsonc
// OpenCode (opencode.json / opencode.jsonc)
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
{
  "mcpServers": {
    "imc": {
      "command": "imc",
      "args": ["start", "mcp-stdio"]
    }
  }
}
```

Replace `<checkout>` with the path to the imc checkout (`bun` accepts forward slashes). Then:

`imc start mcp-stdio` never prints a startup banner on stdout, so a client sees a clean protocol
stream; `imc start mcp` keeps stdout empty and logs only to stderr. A non-zero child exit is a tool
result (`isError: true`), not a JSON-RPC failure.

## week

```powershell
imc week [--json]
```

Print the computed current content-update week.

- **Default**: a bare integer (ideal for shell substitution).
- **JSON**: `{"week": "260"}` (string).

## status

```powershell
imc status [--json]
```

Offline verdict for the weekly loop: is a repack/deploy needed?

- **Inputs**: current week, the cached game-update check, the newest extracted file, the newest
  built `.pak`, the newest deployed `.pak`, and the cached engine/pak fingerprint.
- **JSON**: `{week, game:{check,appid,checkedAt,online,installed,cacheHasNew}, engine, extracted,
  pak, deployed, needsRepack, needsDeploy, assetBackend}`. `engine` is
  `{checkedAt, buildId, gameVersion, changelist, lastUpdated, generation, label, minorKnown,
  source, sampleAsset, legacyFileVersion, fileVersionUE4, fileVersionUE5, customVersionCount, pak,
  verdict, reason}` — the engine/pak fingerprint for the installed build. It is cached at
  `<app temp>/engine_fingerprint.json` and keyed by the appmanifest buildid (then the game version
  when no buildid exists), so the one stock-asset header probe runs once per game build. A transient
  miss (game moved, repak missing) is reported as `unknown` but not cached.
  `generation` is `UE4`/`UE5`/`unknown`, `source` is `uasset-header`/`unknown`, and `minorKnown` is
  `false` for an unversioned cook (no minor is invented). `pak` is
  `{mountPoint, version, versionMajor, encrypted, compression, entries, iostore}`; `verdict` is
  `ok`/`recook`/`refuse`/`unknown` with a human `reason`. `assetBackend` is
  `{configured, id, name, maxEngine, installed, version, uassetApi, path, error}` — the cooked-asset
  backend selected by `config.asset_backend` (`wasm` default, `uassetapi` opt-in) and the highest
  engine it can write (`maxEngine`, e.g. `UE4.27` / `UE5.7`). `installed` is `null` when nothing was
  probed, `true` when the embedded UAssetAPI backend answered, and `false` when the selected backend
  is unavailable (a configured sidecar is missing, or the compiled build excluded the embedded UE5
  backend); `path` is `null` for the embedded backend and the sidecar path otherwise. `error`
  explains a selected-but-missing backend (for an excluded build it names the `--ue5` rebuild).
  The text report adds `Engine:`, `Game version:`, `Game paks:`, `Engine gate:`, `Asset backend:`
  and `uasset-wasm2:` lines. Missing evidence never claims "needs" and an undetected engine reports
  `unknown` instead of warning.
- **Exit**: always `0` (informational).

## repos

```powershell
imc repos [--fresh] [-s|--simple] [--json]
```

List the configured repo sources.

- **Default**: one mods-listing row per repo:
  `<url> | repoType: <parser title> | registry: <delivering registry titles>` (`registry:` names
  every list source that delivered the row, joined ` + `; the keywords/values get the same colors as
  `imc mods` when stdout is an interactive terminal).
- **`-s` / `--simple`**: print only the repo URLs, one per line (plain text, never colored).
  Works on `imc repos` and `imc mods list`; refused with `--json`.
- **JSON**: `{repos:[{url, type, typetitle, registries}], summary:{total}}` (a compact single-line
  document; no `ok`/`error`) - `registries` lists the delivering list source(s) as `[{type, name}]`
  (`type` = lowercase registry type id, `name` = the configured entry name).
- **Sources**: `config.registries` is an ORDERED array of `{type, url, name}` entries; array order is
  the setup/display order and the same type may appear several times. `type` is the registry kind
  (`rj`, `gist`, `lrf`, `cfr`, `nmr`), `url` that source's URL/file/domain, `name` its unique identity
  and display label. A store value REPLACES the bundled default list wholesale; `[]` = no registries.
  An entry missing `type`/`url`/`name`, or naming an unknown type, warns and is skipped; a duplicate
  identity warns and the later entry is skipped. An explicit `url: ""` disables that source (`rj`
  still serves its cached raw document).
- **Entry identity**: an entry whose `name` equals the built-in title keeps the historical snapshot
  name `repos_<type>.json`; any other name uses `repos_<type>__<slug(name)>.json`, so several `lrf`
  instances never share a snapshot. `registry:` matches the type id or the entry name.
- **Flags**: `--fresh` refetches the merged repo list; `-s` / `--simple` prints only the URLs
  (text only, not with `--json`).
- **`imc setup repos`**: walks every active entry in config order (one `<entry name> (<count)>
  <source> -> <snapshot>` line each), then rebuilds the merged list. One unavailable registry is
  tolerated while another entry still provides repos; the step fails (exit `3`) only when the
  configured registries yield an EMPTY merged list. No registries configured (`[]`) exits `0`. The
  snapshots of entries no longer configured are pruned; a source that returns 0 refs never
  overwrites its previous snapshot.
- **Local folders**: a `registry.json` cell `{"url":"<imc:converted>","type":"lrp"}` indexes a plain
  folder (`Local Repository Path`). Every `<mod>/` dir with an `*.EXMOD`, a `mod.info` and/or a
  container, plus every loose `.EXMODZ`/`.zip`/`.patch.zip`/`.MODPACKZ`/`.patch.7z`/`.7z`/`.MODPAK7z`/`.MODPAKZ`/`.pak`/`.EXMOD` file, becomes a mod; no
  `modinfo.json` is needed. The folder is read live (no cache) and a missing folder is an empty
  source.
- **Placeholders**: cell URLs may contain `<imc:KEY>` (a config `*_dir` key without the suffix —
  `downloads_dir` → `<imc:downloads>`, plus `app_temp` for the temp root) and `<env:NAME>` (an
  environment variable). Values resolve like the key itself (relative under `app_temp_dir`, null =
  the shipped default) and may sit inside a longer URL. An unresolvable token skips that cell with a
  `Warning:` line. Relative CELL paths anchor on the folder `registry.json` lives in.
- The `lrf` entry's own relative `url` resolves against the config store folder first, then the app
  dir, `~/.config/<name>` and the per-user data dir; absolute paths and `file://` URLs are used as-is.
- Local cells always print as `file:///…` URLs (the same form the `lrp` parser reads).

## data

```powershell
imc data [--fresh] [--json]
```

List cached game-data builds, their content weeks and build ids.

- **JSON**: `{week, update:{check, appid, checkedAt, online, installed, cacheHasNew, cacheBuildIds},
  data:[…], depots:[…]}`; the installed build is marked. Each `depots[]` row is one depot store
  entry: `{name, dir, week, suffix, manifestId, files, cachedAt, hasTables, dataPakSize}`
  (`hasTables:false` = a stored depot that still needs `setup data --depot`; `files`/`cachedAt`/
  `dataPakSize`/`manifestId` can be null). Depot caches stay out of `data[]` and out of the steamcmd
  `cacheBuildIds` comparison.
- **IoStore**: the listing still works, but a top-level `warnings` array (present only when
  `.utoc`/`.ucas` containers exist) says repak cannot extract game data; `setup data` / pack / merge
  refuse to extract from them. `imc status` reports it in the engine gate.
- **Text**: the same entries end the report in a `Depots` section (`depot_w<week>[-<k>]`, week,
  tables yes/no, file count); they are never mixed into the buildid rows.
- **Flags**: `--fresh` also refetches the steamcmd game-update check.

## game updates

```powershell
imc game updates [--fresh] [--json]
```

Detailed client/server update status (installed vs available build, week, action).

- **JSON**: `{week, cacheDir, cacheBuildIds, engine, apps:[…]}`. `engine` is the same cached
  engine/pak fingerprint `imc status` reports; the text report ends with its `Engine:` /
  `Game version:` / `Game paks:` / `Engine gate:` lines. A missing game is `unknown`, never an
  error.

## update (self-update)

```powershell
imc update [<latest|version>] [--pre-release] [--json]
```

- **Default**: list published releases and mark the running one.
- **Positional**: `latest` (newest stable) or a dotted version such as `0.1.100`.
- **JSON**: `{current, platform, arch, checkedAt, releases:[…]}`. An install run returns the
  `InstallResult` document (`{current, selected, title, prerelease, installed, action, target,
  asset, tag, releaseUrl, platform, arch, installedAt, backend, durationMs}`); `backend`/`durationMs`
  name the ZIP release extraction backend/time (`null` for a bare executable release or no-op).
- **Flags**: `--pre-release` allows a pre-release on the `latest` channel (only valid here).
- A source run (`bun imc.ts`) refuses to replace itself but still prints the report.

## mods (list / search)

```powershell
imc mods [<term>] [-d] [-r] [--fresh] [-f <f> ...] [-s] [--files] [--image|-i] [--json]
```

List every mod in the merged repos, or fuzzy-search.

- **Positional**: `<term>` — fuzzy text, `field:value`, or `/regex/`; omit it to list everything.
- **`field:value`**: `name`, `author`, `version`, `week`/`compatibility`, `imageURL`, `readmeURL`,
  `description`, `files` (whole file URL), `filetype` (files key), `id`, `modinfo` (resolved modinfo
  URL), `repo` (serving repo URL), `registry`/`source` (the repo LIST source that delivered it),
  `repositoryType` / `repositoryTypeName` (`repotype` matches either), and `any`/`all`/`*`. Comma =
  OR inside one filter; filters are ANDed.
- **`*` globs every filter**: by default a value is a case-insensitive substring; with `*` it becomes
  an anchored glob over the whole field value — `modinfo:*272*`, `files:*CaveMap.zip`, `name:Cave*`,
  `filetype:p*`. Only `*` is special (everything else literal); `field:/re/i` is still the full-regex
  form and wins over a glob.
- **`id:` is EXACT** (case-insensitive), not fuzzy: `id:olympus` misses a mod whose id is
  `olympus_ore_overhaul`. A slashless operand matches the last id segment; a trailing archive
  extension is stripped. An entry's display NAME is also an id spelling (last resort), so
  `id:OLYMPUS*` can hit a mod by name — the listing's `id:` column is the machine id. `*` in the
  operand is a glob over the whole id (`id:olympus*`, `id:*olympus*`, `id:owner/*`); use `id:/re/`
  for a full regex.
- **JSON**: streamed `mods` document with informational rows (no row `ok`/`error`) and closing
  `{ok:true, error:null, summary:{search, filters?, total}}` (`search` is `""` for bare listing or
  the term; `filters` appears when display filters were used); every record carries `repo` and
  `registries` (`[{type, name}]` of the list source(s) that delivered the repo — `type` is the
  lowercase registry id, `name` its title). No `repositoryType` field: the parser stays a
  filter/text concern (`repotype:`, `repoType:`). A zero-match search is a successful listing
  (`ok:true`, `total:0`, exit `0`).
- **Text**: the tail is `| repoType: <parser title> | registry: <registry title(s), joined " + ">`
  (e.g. `repoType: Local Repository Path | registry: Local Registry File`).
- **Flags**: `--description`, `--readme`, `--files`, `--image`/`-i`, `-f`, `--fresh`, `-s`/`--simple`.
- **`-s`, `--simple`**: hide the path/URL columns (`file:`, `modinfo:`, `repo:`) from the text rows;
  `id:`, week, registry and pin state stay. Text only — with `--json` the document keeps every
  field, so the pair is refused.
- **`--readme` source**: a `mij` entry's own `readmeURL` is preferred. A shared author
  document is narrowed to that mod's `#`/`##`/`###` section; a dedicated readme is shown whole.
  The repo-level README is only the fallback: no `readmeURL`, or one that cannot be resolved/read.
  `nmr` rows use that mod's full Nexus description (fetched lazily per mod, with its BBCode/HTML-ish
  text normalized to Markdown); `cfr`/`mir` serve their section/inline readme.
- **`--image`, `-i`** (text output only): valid only on `imc mods "<search term>"`; refused with `--json`,
  on bare `imc mods`, on `mods update` and on every other command. Prints an inline image under each
  matched row whose entry has an `imageURL` (fallback `image`), using the Kitty graphics protocol
  (PNG passed through; JPEG decoded and re-encoded as PNG) or Sixel (6x6x6 palette, resized to fit).
  Detection uses environment variables plus a TTY stdout only (no terminal queries, no stdin):
  `TERM`/`TERM_PROGRAM` hints (including Windows Terminal via `WT_SESSION` -> Sixel), disabled under
  `tmux`/`screen`/Zellij and `TERM=dumb`. `IMC_IMAGE_PROTOCOL=kitty|sixel|off` forces a protocol
  (bypasses TTY/multiplexer detection) or disables images. An unsupported terminal is a silent no-op
  — byte-identical output, same exit code, zero image fetches; fetch/decode/render failures are
  swallowed. PNG, JPEG and WebP are supported (WebP is common from the Nexus CDN; everything else
  skipped); images are cached as raw bytes under
  `<app_temp_dir>\image_cache\<sha256(url)[0..31]>.bin`, honoring `info_cache_timeout` (`--fresh`
  refetches), and failures are never cached. The MCP typed tool `imc_mods_list` always passes
  `--json`, so `--image` is not exposed there.

## mods download

```powershell
imc mods download <mod> [<mod> ...] [--out <dir>] [-f <f> ...] [--nexusmods-allow-open|-n] [--json]
imc mods download [-d] [-r] [-f <f> ...] [-s] [--json]
```

Download mods by name, stable id, per-file id or URL. With **no names** it lists what is already
downloaded (local only, no network).

- **Nexus links**: `<mod>` may be our marker `nexus://<domain>/<id>` or the site's
  `nxm://<domain>/mods/<id>/files/<fid>?key=…&expires=…`. Every Nexus download requires a NexusMods
  API key (free accounts included): set `nexusmods_apikey` in the config or env
  `IMC_NEXUSMODS_APIKEY` (legacy `IMC_NEXUS_API_KEY` / `credentials.json` still work); get a free
  key from `https://www.nexusmods.com/settings/api-keys`. Without a key the command stops before any
  request - even for a full link - and prints the free-key URL. A full link pins the exact file and
  authorizes one `download_link` call with the pair on a free account, but the pair never replaces
  API authentication (`apikey` header). The pair is never stored or echoed; collections are
  rejected. Quote the link in the shell.
- **NexusMods free-account browser-assisted downloads**: when the API refuses a download for a free
  account (HTTP 403), pass `--nexusmods-allow-open` (`-n`) to let imc open a visible Chrome/Edge
  (CDP) or Firefox (BiDi) window on the mod page - never headless and never the user's normal
  profile: a dedicated persistent profile under `<app_temp_dir>/nexus_browser/<browser>/profile`
  keeps the login and Turnstile/Cloudflare clearance once solved. Log in and click Vortex /
  **Mod manager download**; imc captures the nxm link in-process (no `nxm://` handler is launched),
  closes the browser and downloads through the normal API path with the captured pair. Page URL:
  the mod page, `?tab=files&file_id=<fid>&nmm=1` when a file is known/pinned, `?tab=files&nmm=1` for
  a multi-file mod without a selector. Without the flag that item fails with an error naming
  `--nexusmods-allow-open` (no browser opens), the other names still download, the item counts as
  failed and the exit code is `1` (all failed) / `2` (partial). Requires a NexusMods API key
  (checked before any browser opens); Windows and Linux only (macOS gets an unsupported-platform
  error). Browser choice: config `nexusmods_browser` = `auto` (default, silent: first installed of
  Chrome, Edge, Firefox) or explicit `chrome`/`edge`/`firefox`; an unknown value warns once per
  value and falls back to `auto`. The visible window is interactive: closing it without clicking,
  or a capture failure, fails that item and the run continues.
- **NexusMods selectors**: append one trailing selector to a Nexus operand/name. `@file:<fid>` pins
  that exact Nexus file id (archived rows allowed; an unknown id errors before any browser opens).
  `@file:<glob>` picks the first CURRENT (`category` not `ARCHIVED`/`OLD_VERSION`) file whose name
  matches the case-insensitive `*` glob in API order (multiple matches take the first; no match
  errors listing the current files). `@type:<value>` requires a UNIQUE exact case-insensitive
  match and never globs: on Nexus it matches the current file extension (`detectedFileExtension`,
  else the name suffix; two current `zip` files are an ambiguity error listing both), on ordinary
  entries the modinfo `type`, a `files` key (except `nexus`) or a single-file URL extension; GitHub
  release assets are never selected by `@type:`. Values cannot contain spaces, `/` or `#` (use `*`
  to bridge filename parts); only one trailing `@` qualifier is parsed per token (a `#` tail is the
  branch); an empty `@file:`/`@type:` falls back to the generic `@<version>` qualifier; `@file:` is
  Nexus-only (on other entries/local surfaces it errors). A Nexus link operand takes the same
  trailing selectors/qualifiers (`nexus://icarus/294@file:1987`, short `nxm://...`); a selector
  cannot be combined with a full `nxm://.../files/<fid>` link that already names a file. The sidecar records `nexusFileId` /
  `nexusFileName` (plus `nexusFileGlob` / `nexusFileType` for a glob/type selection) so `mods update
  all` re-resolves the glob/type against the new file list instead of reusing a stale file id.
- **`nxm://` links**: with `setup nxm-handler` installed (opt-in, never part of `setup all`; see
  the `setup` section), clicking a page's **Mod manager download** link runs this command with the
  `nxm://…` URL. That replaces Vortex/Mod Organizer as the current user's `nxm://` handler;
  `imc setup nxm-handler --unregister` removes only imc's registration. When the previous handler
  was `Vortex.exe`, `setup nxm-handler` also turns Vortex's own NXM handling off so a Vortex start
  does not overwrite the imc handler (`--unregister` re-enables it). The same `nxm://` link
  works manually as a quoted operand.
- **Non-Icarus `nxm://` links**: a valid `nxm://` operand that is not an Icarus link (any domain
  other than `icarus` - another NexusMods game domain even when an `nmr` registry matches it, or a
  foreign host) is not resolved or failed as a mod - it is forwarded raw to the previous `nxm://`
  handler that `setup nxm-handler` saved in
  `<app_temp_dir>/nxm_handler_restore.json` (Windows: the saved `.reg` `shell\open\command` with
  `%1`/`%L`; Linux: the saved `*.desktop` `Exec=` found via XDG dirs), spawned detached as an
  argument array (never a shell). The raw URI including `?key=&expires=` reaches the handler but is
  never logged or echoed; all text uses the credential-free display. A forwarded item counts as
  **success** (`forwarded: true`, `archive: null`, not a download). Missing cache fails with
  `NXM_FORWARD_NO_HANDLER`; corrupt/mismatched-platform/unusable cache with
  `NXM_FORWARD_INVALID_CACHE`; missing Linux desktop entry or spawn failure with
  `NXM_FORWARD_FAILED`. Malformed `nxm://` links (e.g. a `www.nexusmods.com` host) and collections
  keep their existing resolver errors.
- **`imc://` links**: with `setup imc-handler` installed, clicking `imc://download/<mod>` (or the
  short `imc://<mod>`) runs this command. The same forms work manually. Besides a mod name the operand
  may be one http(s) URL - `imc://https://host/file.zip`, or the browser's
  `imc://https//host/file.zip` - which downloads exactly like a plain `"https://host/file.zip"`
  argument. `imc://docs/*` is reserved for the MCP resources and never downloads; other schemes
  (`file:`, `javascript:`, `ftp:`), flags, path separators and query junk (mod names) are rejected.
  When an `imc://` operand was passed, the console stays open after the run
  (`Press any key to close this window...`), except in `--json` mode or a non-TTY run, and the run
  ends with one blank line then a green `Downloaded mods: <operand>` or red error line (see the
  handler section above). A forwarded-only non-Icarus `nxm://` run skips the duplicate result line
  (keeping only `Forwarded to previous nxm:// handler: <operand>`) and auto-closes after
  `nxm_forward_timeout` (`"mm:ss"`, default `"00:04"`) with a live `Closing in mm:ss...` countdown.
- **Merged packs / handler triggers**: a file whose filename contains `modpack`/`merged_mod`, whose
  archive contains `Icarus/Content/Paks/mods/*Merged_Mod_P.pak`, or that carries a handler trigger
  gets the post-download deploy offer. **Handler trigger classification** (priority order; the
  trigger is stripped before the operand is resolved):
  1. an URI-end suffix `?modpack` or `#modpack` (case-insensitive) -> `modpack` trigger;
  2. an URI-end suffix `?modpak` or `#modpak` (case-insensitive) -> `modpak` trigger;
  3. `modpack` anywhere in the remaining operand (case-insensitive) -> `modpack` trigger;
  4. extension `/\.modpak7?z/i` (`.MODPAK7z` / `.MODPAKZ`, also `.modpak7z`/`.modpakz`) ->
     `modpak` trigger.
  Query/fragment values on a direct URL are allowed; a recognized suffix is stripped before the
  download (so the file name and URL stay clean). A `modpack` trigger on a `.MODPACKZ` routes
  through **repack + deploy** (`imc pack "<archive>" --deploy`; rebuilds the merged `.pak` from
  the container's recipe and deploys it to the target) - both new 7z and legacy zip `.MODPACKZ`,
  which differ only in the initial unpack (magic-byte sniffed). A `.modpak*` trigger and every
  other merged-looking archive deploy **directly** (`imc deploy "<archive>"`). No triggers + a
  ready-made merged pack (the archive already holds `IMC_Merged_Mod_P.pak`) needs no merge: the
  offer unpacks and deploys it as-is.
  **Prompt** (interactive terminal only; non-TTY/JSON never prompts and prints the exact
  `imc pack "<archive>" --deploy` (repack route) or `imc deploy "<archive>"` (direct route) hint):
  - one target found (game or gameserver): `Deploy it now to <game|gameserver> or download
    [Y/d]` - Enter/Y/G/S deploys to that target, `d`/`N`/anything else only downloads.
  - both targets found (game + gameserver): `Deploy it now to Game/Server or download only
    [G/s/d]` - Enter or `g` deploys to the game target, `s` to the gameserver target, `d`/`N`/
    anything else only downloads. No/`d` = download only. A confirmed deploy failure exits `3`.
- **Compatibility week**: when the downloaded archive **name** carries a `w<n>` token
  (`Icarus server modpack - w262.7z`, `Name_w260_P.pak`, `Name(w249).zip`; `.7z`/`.zip`/`.pak` only),
  the week is reported as `week/compat <n>`, the deploy notice adds `compat week: w<n>` (with
  `(current)` when it matches the game build) and a mismatch adds a
  `caution: built for w<n>, the current content week is w<m>` line. It is informational - the name,
  the version and the deploy offer are unchanged.
- **Direct URLs**: an `http(s)` archive URL whose path ends in `.pak`/`.exmodz`/`.zip`/`.exmod` (or
  `.modpackz`/`.modpak7z`/`.modpakz`, query/fragment allowed) is
  the file. A path without an extension is accepted when a sibling `modinfo.json` names the mod
  **or** the response advertises the archive name in `Content-Disposition` - which is what a
  browser-copied Nexus/CDN download link does. Always quote the URL so the shell does not split on
  `&`; signed values (`key`, `expires`, `user_id`, `h`, `signature`, `x-amz-*`) are redacted in
  every printed line and JSON record. Both `http://` and `https://` URLs are downloaded; each redirect
  hop uses its own scheme's transport, so an `http` link that upgrades to `https` still completes.
- **Default target**: `downloads_dir` (relative under `app_temp_dir`).
- **NexusMods**: the API download link always needs an API key — anonymous discovery/search still
  works without one. Without a key (or with an invalid one, or on a rejected/expired nxm pair) the
  command prints the reason, the mod page and a `Manual download:` line naming the configured
  `downloads_dir` where the browser archive belongs. On a free account, a full `nxm://` link's pair
  authorizes the download on top of the API key; premium accounts can download in-app. Nexus
  downloads are saved under a meaningful filename with the archive's canonical extension
  (`.7z`/`.zip`/`.pak`/`.EXMOD`): an opaque CDN URL path (UUID) is not used as the name - the saved
  name comes from the response `Content-Disposition` filename, then the Nexus file metadata
  (`modFiles.name` + `detectedFileExtension`), then the entry display name, and the extension is
  sniffed from the archive bytes as a last resort. Verification, extraction routing and the
  `.modinfo.json`/`.readme.md` sidecars use that same final name/base.
- **JSON (names)**: streamed `mods` document - per-name row `{ok, error, name, archive, version,
  author, week, repo, mergedPack, deploySignals, deploySuggested}`, plus (only for a handler
  trigger) `handlerTrigger` (`"modpack"` | `"modpak"`), `triggerReason` and `deployRoute`
  (`"repack"` for every modpack trigger - 7z or legacy zip `.MODPACKZ` - else `"deploy"`); a triggered row sets
  `deploySuggested: true` even when `mergedPack` is false. A failed name carries
  `{ok:false, error:["error","<KEY>","<msg>"], name, archive:null}`; a forwarded foreign `nxm://`
  success carries `{ok:true, error:null, name, archive:null, forwarded:true}` and is not counted as
  downloaded/failed; closing `ok`/`error` with `summary:{downloaded, failed, total, deployFailed}`
  (`total` = requested operands) plus
  optional `forwarded` only when > 0 (`error` is `["abort","DEPLOY_FAILED","…"]` only
  when a requested deploy failed). A forwarded-only run exits `0` (`ok:true`); forward failures
  use keys `NXM_FORWARD_NO_HANDLER`, `NXM_FORWARD_INVALID_CACHE` or `NXM_FORWARD_FAILED` and follow
  the normal failed-count exit codes (`1` all failed, `2` partial). For a URL download `week` falls
  back to the `w<n>` token in the archive name (`"262"`) when the source entry carries none. A
  browser-assisted success may add `browserOpened: true` and `fileId`; a needs-flag failure uses
  key `NEXUS_NEEDS_FLAG` with a message naming `--nexusmods-allow-open` (there is no `skipped`
  key). See [`JSONOUTPUT.README.md`](JSONOUTPUT.README.md) for the row error keys and a full
  example.
- **JSON (listing)**: streamed `mods` document with local rows and closing
  `{ok:true, error:null, summary:{dir, filters, total}}` (`filters` always an array of raw filter
  strings).
- **Flags**: `--out <dir>` root override; `-f` selects/picks files; `-s`/`--simple` (empty listing)
  hides the `file:`/`modinfo:`/`repo:` columns; `-n`/`--nexusmods-allow-open` (online downloads
  only) allows the visible NexusMods browser click.
- **Download pins**: a trailing `@release:<tag>` or `@asset:<id>` picks the exact GitHub release /
  release-asset to download instead of the entry's rolling file URL (e.g.
  `imc mods download "SalJam_Workshop_Deployables@asset:123456"`). `@release` selects that release's
  asset by the picked file name, then the only archive asset, then the only asset; ambiguity errors
  and names `@asset:<id>`. Pins are download-only: matching ignores them, and local surfaces
  (`mods extract`, `pack`, …) reject them. `@release`/`@asset` on `mods update <name>` override a
  persistent `mods pin` for that one download.
- **Version qualifier**: a trailing `@<version>` (must come last) filters by version. Exact by
  default, so `@2.2` matches only `2.2` (not a locally rebuilt `2.2+1`); `*` is a glob
  (`@2.*`, `@2*`, `@2.2*`, `@2.2+*`, `@2.*.2`); `@^2.2` means `2.2` **and above** (numeric
  compare, so a rebuilt `2.2+1` matches too). A caret whose remainder is a glob or not a version
  (`@^2.*`, `@^beta`) falls back to literal text.

## mods extract

```powershell
imc mods extract <mod> [<mod> ...] [--out <dir>] [--unpacker repak|unrealpak] [-f <f> ...] [--json]
imc mods extract [-d] [-r] [-f <f> ...] [-s] [--out <dir>] [--json]
```

Unpack downloaded mods the mod-manager way (`.EXMODZ`, `.MODPACKZ`, `.bundle.zip`, `.pak`,
bundles). `.bundle.zip` is routed as an archive. With **no names** it lists the extracted mods and
marks locally patched ones (`+<n>` build counter, e.g. `v2.2+1`).

- **UE4SS components**: folders detected as UE4SS mods (`UE4SS Mods/<Name>/`,
  `<...>/ue4ss/Mods/<Name>/`, legacy `<...>/ue4ss/<Name>/`, bundle-root `ue4ss/Mods/<Name>/`) are
  normalized to the canonical `<extracted>/ue4ss/Mods/<Name>/` layout (identical files dedupe,
  differing files warn and keep the first by rank order). The `.imc-import.json` sidecar records
  `{schemaVersion: 1, source, ue4ss: [{name, kind, path}], conflicts?: [{name, file, kept, skipped}]}`.
  Human output adds `ue4ss: N mod(s)`. Loader/framework files (`dwmapi.dll`, `UE4SS.dll`,
  `UE4SS-settings.ini`, `UE4SS.log`, `mods.txt`, `*.dmp`, `UE4SS_SDK_Backends/`) are dropped from
  every extracted tree except under `data/` and `_imc/`. Bundle child folders lose the `NN_` prefix
  only when the stripped name is unique among bundle children and does not collide with another
  top-level entry; duplicate names stay separate (`01_Teleporter/`, `02_Teleporter/`) and are never
  merged. A scanned folder root that directly contains `Scripts/*.lua` and/or `dlls/*.dll` is itself
  a component (root-as-component): extraction relocates that tree to `ue4ss/Mods/<Name>/` (top-level
  `ue4ss/`, `.imc-import.json`, `.bundle.json`, `.modbundle.json` stay at the root; a synthesized
  metadata `.EXMOD` stays at the container root, never inside the source), named from the archive
  stem or target folder basename; `data`/`_imc`/`ue4ss`/`ue4ss mods`/`_ue4ss_install`/loader
  folder/framework mod names are never root components.
- **Default target**: `extracted_dir` (relative under `app_temp_dir`).
- **Text**: each success prints `Extracted: <name> to <dir> (backend <name>, <ms> ms)`; failures
  print `Extract failed for <name>: <error> (backend <name>, <ms> ms)`.
- **JSON (names)**: streamed `mods` document - per-name row `{ok, error, name, dir, ue4ss, backend,
  durationMs}` (a failure row keeps `dir:null`, `ue4ss:[]`, `backend`/`durationMs` when extraction
  was attempted or `null` before it, and an `["error","<KEY>","<msg>"]` triplet); closing
  `ok`/`error` with `summary:{extracted, failed, total, durationMs}` (`error` always `null`;
  per-item failures are in rows; `durationMs` is the total run time).
- **JSON (listing)**: streamed `mods` document with local rows and closing
  `{ok:true, error:null, summary:{dir, filters, total}}`.
- **Flags**: `--out`, `--unpacker`, `--force` (overwrite a locally patched extracted mod), `-f`,
  `-s`/`--simple` (empty listing: hide the `file:`/`modinfo:` columns).
- **Exit**: `0` all names extracted, `1` all failed (or a usage error), `2` partial.

## mods meta

```powershell
imc mods meta ["*"|"all"|<mod> ...] [--force] [--fresh] [-f <f> ...] [--json]
```

Back-fill `.modinfo.json` / `.readme.md` sidecars from cached repo modinfos. With **no names** it
lists the downloads store and sidecar status.

- **JSON**: pretty single-document summary `{archives:[...], summary:{total, withModinfo,
  withReadme, missing}}` (list mode) and `{records:[...], summary:{written, present, failed,
  total}}` (write mode).
- **Readme source**: the same per-mod `readmeURL` rule as `imc mods --readme` (shared document
  narrowed to the mod's section; the repo-level README is the fallback when there is none or it
  cannot be read).
- **Windows last resort**: when no repo entry matches, read the archive's NTFS `Zone.Identifier` ADS
  (`HostUrl`) and resolve the GitHub repo-root `modinfo.json` from it; if that is unreadable, write
  a synthesized entry whose `files.<ext>` is the download URL (no readme). `imc`'s own downloads
  carry no ADS, so this mainly helps browser-downloaded archives.
- **Flags**: `--force` overwrites existing sidecars; `--fresh` bypasses caches; `-f` selects.

## mods update

```powershell
imc mods update [--fresh] [--names] [-s|--simple] [-f <f> ...] [--json]     # compare installed vs repos
imc mods update ["*"|"all"|<mod> ...] [--fresh] [-f <f> ...] [--nexusmods-allow-open|-n] [--json] # re-download updates
imc mods update <mod> [<mod> ...] [-f <f> ...] [--nexusmods-allow-open|-n] [--json]  # named update
```

- **Bare**: compare every installed mod against the repos (flat downloads **and** the `_pinned`
  vault). `--simple`/`-s` keeps only updates/warnings. `--names` switches the block header from the
  repo id to the human mod name; it is bare-update only (refused with `all`/`*` and named updates,
  which print no compare header).
- **Layout**: each block is streamed line by line — header row, then per-compare rows with the
  local version right-aligned in 13 columns starting at column 60, `  →  `, and the online version
  left-aligned right after the arrow (not padded). Versions print raw (no `v` prefix). On an
  interactive TTY an update colors the online version from the first differing part onward
  (patch green, minor teal, major red); equal/pinned versions are dim. The local version comes from
  the `.modinfo.json` sidecar, falling back to the extracted `*.EXMOD` when the sidecar omits it.
  The stderr progress block is erased before every block and after the pass, so it never bleeds into
  the report, and a blank line separates the last block from the final `Compared …` summary.
- **Pins**: a pinned mod's block adds a `- pinned` / `- pinned (permanently)` version row, and when
  the store has any pin the report ends with `- pinned: <names|(none)>` and
  `- pinned (permanently): <names|(none)>` (both tiers, taken from the store — a permanent pin has no
  flat sidecar to compare, so it is also scanned from `_pinned`).
- **JSON (bare)**: streamed `mods` document. Each row is a compare record (no `ok`/`error`):
  `{name, id, downloadedVersion, onlineVersion, extractedVersion, compares:[{source,kind,text}]}`,
  where `name` and `id` are the primary repo id (or the name when none). A pinned record carries
  `pinned:"update"|"permanent"` (+`pinnedVersion`) and a
  `{source:"pinned",kind:"pinned",text}` entry in `compares`. Closing tail has top-level
  `"checkedAt"` (ISO 8601), `ok: true`, `error: null` and nested
  `summary:{upToDate, updates, warnings, total, shown}` (`total` = checked mods, `shown` = emitted
  rows after `--simple`). An empty store closes with `ok:true`, `error:null`, zero counts, exit `0`;
  a `-f` filter selecting nothing closes with `ok:false`,
  `error:["error","UPDATE_FILTER_NO_MATCH","…"]`, zero summary and exit `1`.
- **JSON (`all`/`*`)**: the same streamed document; the stream opens before any download so
  compare rows stream as they finish and human download/progress lines stay on stderr; closing `ok`
  is `failedMods.length === 0`, `error:null`, and `summary` flattens the update-all counts after
  `upToDate/updates/warnings/total/shown`: `targets, candidates, downloaded, failed, pinned,
  pinnedMods, updatedMods, failedMods` (`total` is the number of expanded targets);
  when at least one update used the browser it also adds `browserOpened:<n>` and
  `browserOpenedMods:[<names>]` (omitted otherwise). There is no top-level `updateAll`.
- **Names**: streamed `mods` document — per-name row `{ok, error, name, installed, repo}` (failure
  row has `installed:null, repo:null` and an `["error","<KEY>","<msg>"]` triplet); closing `ok`/
  `error` with nested summary `{updated, failed, total}` (`error` always `null`). A browser-assisted
  success record may add `browserOpened: true` and `fileId`; a needs-flag failure uses key
  `NEXUS_NEEDS_FLAG` with a message naming `--nexusmods-allow-open`.
- **NexusMods browser-assisted updates**: free-account NexusMods downloads behave exactly as in
  `mods download`: without `--nexusmods-allow-open`/`-n` the item fails with an error naming the
  flag (no browser opens), the other items continue and the exit code is `1` (all failed) / `2`
  (partial); with the flag a visible Chrome/Edge/Firefox window opens on the file page (never
  headless; dedicated profile under `<app_temp_dir>/nexus_browser/<browser>/profile`), captures the
  user's Vortex / "Mod manager download" click, closes and downloads through the API. Needs a
  NexusMods API key (checked before any browser opens); Windows and Linux only (macOS unsupported).
  Browser choice: config `nexusmods_browser` = `auto` (default) or `chrome`/`edge`/`firefox`.
  `@file:<fid-or-glob>` / `@type:<value>` selectors work on named updates; `mods update all`
  re-resolves the sidecar's remembered `nexusFileGlob` first, else `nexusFileType`, against the
  current file list of the new version (never a stale `nexusFileId`; an ambiguous remembered type
  errors). Bare `mods update` (compare) and `-s` reject the flag.
- `mods update all` only downloads; follow with `mods extract` before repacking. It runs the
  compare pass **without printing the comparison list**: text output is only the download lines and
  the final `[Update]` summary (warnings are counted there; run bare `mods update` for the full
  compare report). Its text summary also prints the two pin-tier lines (store-wide), including
  permanent pins excluded from the installed scan. `--json` keeps the complete compare document
  (`mods` compare rows, `checkedAt`, `ok`/`error`, `summary` with the compare counts and the
  flattened update-all counts; no `updateAll` key).
- **Pins**: a mod pinned with `imc mods pin <name>` is skipped by `mods update all` and by a
  plain named update (reported under `pinned` / `pinnedMods`); an explicit `@release:`/`@asset:`
  operand overrides the pin for that one download. Bare `mods update` still compares pinned mods but
  labels them, so an available update is visibly blocked rather than hidden.

## mods pin / mods unpin

```powershell
imc mods pin [<mod> ...] [--permanent|-p] [--json]   # protect mod(s) from mods update; no names = list pins
imc mods unpin [<mod> ...] [--json]                   # remove protection; no names = list pins
```

- The pin store is `<downloads_dir>\.imc-pins.json`, so it travels with a copied downloads folder.
- Bare `mods pin` / `mods unpin` list the current pins and their tier (`update-only` or
  `permanent vX -> _pinned\<file>`); `--json` returns `{pins, summary:{total, file}}` (list) or
  `{pins, summary:{total, action:"pin", file, added, alreadyPinned, permanent}}` / unpin
  `{pins, removed, restored, notPinned, summary:{total, action:"unpin", file}}` (mutation; no
  `ok`/`error`; each `removed` entry is the full former pin object `{name, pinnedAt, permanent?,
  version?, file?, base?}`, same shape as a `pins[]` row; each `restored` entry is that former
  permanent pin object plus `files` = the files moved back from `_pinned/`; `notPinned` lists the
  operands that were not pinned).
- A plain `mods pin <name>` does not require the mod to be downloaded: an unknown name is recorded
  verbatim (no warning, exit `0`), which is useful to pre-pin a name before its first download.
  `--permanent` requires a downloaded mod with a `.modinfo.json` sidecar and archive (otherwise
  exit `1`).
- `--permanent` / `-p` also **moves** the archive plus its `.modinfo.json` / `.readme.md` sidecars
  into `<downloads_dir>\_pinned\` and renames them `<name>_v<version>.<ext>` (collision-safe
  `_2` suffix). The flat downloads dir stays clean; the pin row records `permanent, version, file,
  base`. `mods unpin` moves the triplet back; it refuses (and keeps the pin) when the flat
  destination already exists.
- Names match case-insensitively and resolve to the installed `.modinfo.json` spelling when known.
  An id-shaped operand (`owner/Mod`, `id:owner/Mod`, an archive path) resolves through its last
  segment, so the `mods update ... pinned - not updated` hint can be pasted into `mods unpin`.
- `mods download` and `mods search` mark pinned rows: JSON adds `pinned: "update"|"permanent"` (plus
  `pinnedVersion` for permanent), text appends `| pinned` / `| pinned permanently (vX)`. Permanent
  rows are read from `_pinned`, so they appear in the local listing without a flat file.
- A corrupt store is a hard error (never silently treated as "no pins").

## unpack

```powershell
imc unpack <mod> [--out <dir>] [--unpacker repak|unrealpak] [-f <f> ...] [--json]
```

Raw extraction for **inspecting the original content**: one file (`<mod>` name, path or URL), written
as-is into a folder you choose. It is not the mod-manager import path — use `imc mods extract` when
the result must be a mod `imc` can pack/repack from (`extracted_dir` layout, local-patch
protection). Always writes a folder; a `.pak` target is a usage error. A
`.EXMODZ`/`.zip`/`.patch.zip`/`.MODPACKZ`/`.patch.7z`/`.7z`/`.MODPAK7z`/`.MODPAKZ` target is extracted to its
payload tree first (7z containers try native 7-Zip first with the embedded 7z wasm fallback; `archive_backend="native"` needs 7-Zip and errors naming `imc setup 7zip` when missing).

- **Default target**: `extracted_raw_dir` named after the bare mod. `imc mods extract` and packing keep
  using `extracted_dir`.
- **Text**: stdout is only the output folder path; stderr prints `Unpack: backend <name>, <ms> ms`
  on success or `Unpack failed: <error> (backend <name>, <ms> ms)` on failure.
- **JSON**: single-document summary `{ok, error, summary:{outDir, target, backend, durationMs}}` (no
  top-level `outDir`/`target`; `backend`/`durationMs` are `null` before extraction). Failure
  triplets: `UNPACK_REQUIRES_MOD`, `UNPACK_URL_FETCH_FAILED`,
  `UNPACK_AMBIGUOUS_OPERAND`, `UNPACK_NOT_FOUND`, `UNPACK_FAILED`.

## convert

```powershell
imc convert <mod> [--week [<n>]] [--depot <num|dir>] [--manifest <id>]
            [--steam-user <name>] [--fresh] [--format patch|exmod|auto]
            [--diff auto|forward|2way] [--out <dir>] [--id <id>]
            [--verify <dir>] [--edit [<id>] [--editid <setid>]] [--force] [--json]
```

Convert a whole-table-dump or changed cooked-asset mod into an EXMOD-compatible mod (the default,
`--format auto`) or a CrystalFerrai `.patch` folder, diffed against a game-data base. The output is a
working **mod**, not only a delta: every source file the delta does not replace (`UI/`, cooked assets,
config JSON, readmes, …) is copied verbatim at its content-relative path. `auto` decides the table
channel once: when every table is EXMOD-expressible it writes a real EXMOD mod; otherwise the whole
table half is the flat CF folder (`mod.info` + `*.patch` + an info-only `<mod>.EXMOD`). `--format
patch` always writes that folder; `--format exmod` always writes EXMOD. Assets are payload in both.

- **Positional**: exactly one `<mod>`.
- **Default output**: `<converted_dir>\<modname>` plus `convert-report.md` (`converted_dir` is a config
  key, relative under `app_temp_dir`, default `<app_temp_dir>\converted`).
- **Payload**: the converted folder is self-contained. Every scanned file that is not a table dump
  and is not replaced by an `Actor` patch is copied verbatim at its content-relative path (the same
  `Icarus/Content/`/`Content/` strip as the scan). A table dump is never copied (the delta replaces
  it - a stale dump would apply twice), source identity files (`*.EXMOD`, `mod.info`,
  `.modinfo.json`/`.modbundle.json`/`.modpack.json`) are re-emitted instead, and writer-owned names
  (report, spec, patch, `mod.info`) always win. Two sources that would fill the same payload path
  with different bytes are a hard refusal (exit 1, nothing written); identical bytes are copied
  once. The report marks each carried target `copied: true`.
- **JSON**: streamed `targets` document (`{ok, error, name, kind, status, ops, reason, forced,
  suppressions, copied?, channel?}` per target; failure triplets `CONVERT_TARGET_INCOMPLETE` /
  `CONVERT_TARGET_SKIPPED` / `CONVERT_TARGET_REFUSED` / `CONVERT_TARGET_FAILED`), closing `ok`/
  `error:null` and nested summary `{base, mod, format, diff, engine?, total, converted, unchanged,
  incomplete, skipped, refused}`. The `convert-report.json` file keeps the report document shape
  (`serializeConvertReportJson`), including `engine` (the cached engine/pak fingerprint) so the gate
  verdict is visible even when no asset target needed the backend. Early usage/abort exits emit the
  single-document `{ok:false, error:["abort", KEY, msg], summary:{}}` (`CONVERT_USAGE`,
  `CONVERT_ABORTED`).
- **`--verify --json`**: streamed `targets` document (`{ok, error, name, kind, detail, channel?}`
  per target; mismatch key `CONVERT_VERIFY_MISMATCH`), closing `ok`/`error:null` and nested summary
  `{base, mod, diff, outDir, verified, failed, total}`. Early exits use `CONVERT_VERIFY_USAGE` /
  `CONVERT_VERIFY_NOTHING`.
- **Base selection**: `--depot <num|dir>` wins over everything (trusted as given); else `--week <n>`
  (the cached `depot_w<n>[-k]` entry first, then a `<buildid>` cache of that week); else the installed
  build (auto-prepared). With no flag the installed build is the base. Only a **proven** base - an
  explicit `--depot`/`--manifest`, or a base whose week matches the mod's declared week - allows
  two-way row removals; see `--diff`. A week mismatch is said out loud once and never marks anything
  `incomplete`. `--week` and `--depot` are mutually exclusive.
- **`--depot <num|dir>`**: a 1-based number picks a row from the printed depot listing (store entries
  under `depots_dir`, then `<game_data_dir>/depot_w*` table caches); a path is `path.resolve`d and
  accepted as a `data.pak`, a depot root, a game install, a `dedicated_server/` folder, an unpacked
  table tree, or a folder containing `data\`. It is never downloaded and is diffed as given (its week
  is only a label; a mismatch warns).
- **`--week <n>`**: selects cached game data for release week n: `depot_w<n>[-k]` first (highest
  numeric suffix wins; every match is listed), then a `<buildid>` cache whose build maps to that week.
  A miss prints a loud warning and falls back to the installed build; a stored depot without tables
  says to run `imc setup data --week n` first.
- **`--manifest <id>`**: downloads the exact depot build with steamcmd
  (`+download_depot 1149460 1149461 <id> +quit`; interactive terminal required, `--steam-user` adds
  `+login`), moves it into `depots_dir` as `depot_w<n>[-k]` with `.depotinfo.json` and **keeps** it for
  reuse. The run then prints an OS-specific delete command for that folder and a SteamDB hint (the
  upload date has no offline source). A future run finds it in the depot listing.
- **Data base**: the versioned cache under `<game_data_dir>`. In the default direct mode it is a
  marker plus only the tables already needed (extracted from `data.pak` on demand). `--fresh`
  prepares/refreshes the installed cache before the run (ignored when `--depot` supplies the base); it
  never turns a direct-mode cache into a full dump. A full dump is `use_data_directly=false` +
  `imc setup data`, a plain `imc setup data` in direct mode (a marker is not data, so the explicit
  command unpacks the dump), `imc setup data --force` (always re-dumps), or a depot table cache from
  `imc setup data --week/--depot`. `--depot` extraction is selective and cached under the run's temp
  folder.
- **Assets**: a `--depot` base also supplies the cooked pairs: `Icarus\Content\Paks` of the SAME
  depot is tried first, then `game_assets_dir`, then the installed game paks. With a table-only base
  (installed build, `--week`, a table tree) the run warns once that assets fall back to the installed
  game paks - pass a depot root with `data.pak` to match the same build. The identity line names both
  halves: `convert base: <dir> (...)` + `assets from <source>`.
- **Depot store**: `depots_dir` (config, default `.\depots` under `app_temp_dir`) holds the raw
  downloads; steamcmd runs in `<depots_dir>\steamcmd_temp` so the move is a rename on one volume.
  `.depotinfo.json` is written last, so a folder without it is a half-move. `uploadedAt` stays null
  (that date is SteamDB-only).
- **Flags**: `--format patch|exmod|auto`, `--diff auto|forward|2way`, `--out`, `--id`, `--verify <dir>`,
  `--force`, `--fresh`, `--edit`, `--editid`.
- **`mod.info` / EXMOD identity**: a CrystalFerrai patch folder (`patch`, or the `auto` fallback)
  always gets a `mod.info` (an existing one in a reused output folder is left untouched and noted)
  plus an info-only `<mod>.EXMOD` when the source has a table (`Rows: [{"CurrentFile":
  "EndOfMod"}]`, the patches carry the delta). A pure EXMOD output (`exmod`, or an EXMOD-compatible
  `auto`) is a table-rows document and never has a `mod.info`; it is written for every expanded
  source even when the source has no table, so a pure-payload mod still gets a loadable identity
  stub. Identity is carried from the source, best tier first: `.EXMOD` spec → `mod.info` (including
  its `id`) → `.modinfo.json` sidecar → resolved name. A source with no metadata keeps the
  synthesized author (`unknown (synthesized by imc convert)`) and description. Both the spec header
  and `mod.info` carry `id` when known; the spec `fileName` (the payload-root key) always comes from
  an explicit source `fileName` or the source's own name, never a display name. Convert never writes
  the spec `type` field.
- **`--id <id>`**: override the owner-qualified `id` written to the spec header and `mod.info`
  (`owner/name`, `owner/`, or bare `name`; ladder `--id` > `IMC_MOD_ID_OWNER` > `mod_id_owner` > OS
  user > `imc-convert`). The name part defaults to the derived id; a source id that already carries an
  owner is kept unless `--id` overrides it.
- **Version bump + `changed`**: a source that produced a `converted` target gets its spec `version`
  build counter bumped (`2.2` -> `2.2+1`, `2.2+1` -> `2.2+2`, `2.2+exp` -> `2.2+exp.1`) and a
  version-keyed `changed` entry (`{"<new version>": {"date": "YYYY-MM-DD", "log": ["<table>: +N rows",
  ...]}}`) written right after `version`. The counter continues from the spec the previous run left in
  the same `--out` folder. An all-`unchanged`/payload-only source keeps the author's version and
  history; a non-numeric version (`All`, `beta`, empty) is never bumped. `changed` is not written to
  `mod.info`; `mod.info.version` mirrors the bumped spec.
- **`--format`**: `auto` (the default) decides ONCE for the whole mod's TABLES. When every table is
  EXMOD-expressible (`converted`/`unchanged`) it writes exactly the `exmod` document set - one
  `<mod>.EXMOD` per expanded source, no `.patch`, no `mod.info`; assets and other files are payload.
  A row removal (`--diff 2way`), a `Defaults`/top-level change or an unprovable table switches the
  WHOLE table half to the `patch` folder; the two table shapes never mix. `auto` prints one summary
  line naming the pure EXMOD result or the fallback reason (plus `+ N payload file(s)`); the
  report/JSON keeps `format: "auto"` and carries a per-target `channel` (`exmod`/`patch`). `patch`
  always writes one `.patch` per table and diffs assets into an `Actor` patch; an asset it cannot
  express faithfully is copied verbatim and reported `unchanged` with the reason, never refused.
  `exmod` writes a `<mod>.EXMOD` per source and carries every asset as payload; only a table it
  cannot express (a row/field removal in `--diff 2way`, `Defaults` or top-level changes) is
  refused, unless `--force` writes the expressible part and warns.
- **`--diff`**: `auto` (default) uses `2way` only for a **proven** base - an explicit
  `--depot`/`--manifest`, or a base week matching the mod's declared week - and `forward` otherwise.
  `forward` is author intent: a base-only row or field is KEPT and named (never removed), a changed
  object is emitted as nested leaf ops, and a differing row the shipped EXMOD does not name is dropped
  as stale. `2way` is the historical diff (whole-field ops, row removals, field-removal refusals). The
  report and `--json` record the resolved policy as `diff` (`forward` or `2way`). `--verify` accepts
  `--diff` and replays with the matching expected table.
- **Patch names**: `AI__D_AIGrowth.patch` - the leading `data/` and the table `.json` are dropped and
  `/` becomes `__`; asset patches keep `.uasset.patch`. CF reads the document's `target`, so the name
  is cosmetic.
- **Drift warning / spec filter**: when the source ships its own `<mod>.EXMOD`, its `File_Items` row
  names are the author's declared delta. In `--diff 2way` a mismatch only warns (rows that differ but
  are absent from the spec, or spec rows that no longer differ) and the diff is unchanged. In
  `forward` the spec is binding: unnamed differing rows are dropped and kept at the base value, named
  rows that need no change are noted, and the emitted patch/EXMOD carries only the declared rows. A
  spec with no table entries stays quiet.
- **`--edit [<id>]`**: convert pauses **after** the output and `convert-report.md` are written. The
  prompt carries the mod folder, the output folder, the report path and the per-target table so the AI
  can check that only this mod's related rows/fields are in the converted mod. Edits made during the
  pause do not re-convert (the files exist already): fix the output and prove it with
  `--verify <outDir>`, or fix the source and run again. `cancel` keeps the output and exits with the
  conversion's own code (`0` for a clean run).
- **`--verify <dir>`**: replays the emitted output against the selected base and compares it with the
  expected table for the selected `--diff` policy (the mod's shipped files in `2way`, base + declared
  values in `forward`) - catches a wrong base and corrupt/hand-edited output. It also rebuilds the
  payload plan from the source and checks every expected payload file is present and byte-identical
  (an asset pair whose `Actor` patch is in the output is skipped). Works for `patch`, `exmod` and
  `auto` (the default); the EXMOD replay is diff-aware because its rows are partial. Writes nothing.
- **Exit**: `0` converted (or all verified), `1` usage, `2` written with a degraded target / verify
  mismatch, `3` nothing written / nothing to verify.

## License and third-party notices

`imc` is MIT-licensed. Third-party code and code ported or derived from a third-party source -
including the Apache-2.0 **CrystalFerrai/IcarusModManager** `cfp` patch channel - are listed with
their copyright notices and full license texts in
[THIRD-PARTY-NOTICES.md](https://github.com/BananaAcid/icarus-mod-cli/blob/main/THIRD-PARTY-NOTICES.md).
`LICENSE` and `THIRD-PARTY-NOTICES.md` ship with every release.
