# imc — command reference

Every command, its positionals, its flags and its defaults. For worked end-to-end examples see
[`EXAMPLES.README.md`](EXAMPLES.README.md); for scheduled runs and shell recipes see
[`AUTOMATION.README.md`](AUTOMATION.README.md); for workflows, mod formats and troubleshooting see
[`FAQ.README.md`](FAQ.README.md). `imc --help` prints the same surface in one screen.

`imc` below means the installed executable (`imc.exe`). From a source checkout use
`bun imc.ts` with the same arguments. Always quote arguments that contain `&` (signed URLs);
signed values are redacted in output.

## JSON, streaming and progress

- `--json` / `-j` is accepted on **every** command. stdout is machine-only; human progress,
  warnings and errors go to **stderr**.
- **NDJSON streaming**: multi-item commands (`mods download <names>`, `mods extract <names>`,
  `mods update <names>`) print one complete JSON object per finished item, then one final summary
  document.
- **Single streamed array** (documented exception): `mods` list/search and the local
  `mods download` / `mods extract` listings print `{"…": [`, one record per item, then `]`.
- **One final document**: `config`, `week`, `status`, `repos`, `data`, `game updates`, `update`,
  `deploy`, `mods meta`, bare `mods update`, `mods update all`, `unpack`, `setup`, `convert`,
  pack/merge.
- **AI help session**: `imc help --json` / `imc ai --json` prints one session document. `--json`
  implies `--no-wait` here: no pause, no signal files, no AI launch (see below).
- A failed `--json` run still leaves a parseable `{"ok": false, "error": "…"}` on stdout (unless a
  streamed document already started; trust the exit code then).
- On an interactive TTY a throttled activity line is written to **stderr** only. Disable it with
  `--no-progress` or `IMC_NO_PROGRESS=1`. It never affects JSON or redirected output.

Exit codes: `0` success, `1` total failure/usage error, `2` partial batch, `3` setup/pack failure.

## AI help session (`imc help` / `imc ai`)

```powershell
imc help|ai [--no-wait] [--json] [--editid <setid>]
```

`imc help` and `imc ai` are the **AI help session**. They are **not** the CLI help: `imc --help`,
`-h` and `-?` print the usage screen. The session writes a path-aware prompt and pauses, like
`--edit`:

- `prompt.<id>` — the full help prompt;
- `prompt_data.json.<id>` — machine-readable session data;
- `continue.<id>` / `cancel.<id>` — signal files (wait mode only);

all under `edits_dir`. Press `e` to launch a configured AI agent with the prompt (working
directory = your current directory); any other key continues, ESC/Ctrl+C cancels.

| input | meaning |
| --- | --- |
| (none) | write the prompt and pause (`e` = launch AI, `s` = show a hidden prompt, ESC/Ctrl+C = cancel) |
| `--no-wait` | write the files, print their paths, exit `0`; no pause, no signals, no AI launch |
| `-j`, `--json` | implies `--no-wait`; one session document on stdout, no editing or launching |
| `--editid <12hex>` | enforce the session id (tests/watchers); valid without `--edit` for this command |
| `-c`, `--config <file>` | config overlay for this run (tests/sandboxes) |
| `--no-progress` | accepted, no effect |

- **Rejected, not ignored**: pack/convert/setup/mods flags (`--deploy`, `--week`, `--out`,
  `--force`, `--edit`, ...) and extra operands (`imc help foo`).
- **Exit codes**: continue `0`; cancel `1`; choosing `3` in the no-AI menu `0`; `--no-wait` /
  `--json` success `0`; validation errors `1`.
- **No AI harness**: a TTY prints the OpenCode install/setup instructions and a menu (`1` opens
  the docs/install page, `2` repeats the instructions, `3` exits); a non-TTY prints them once and
  still uses the signal files. `imc` **never installs** OpenCode or any other harness.
- **Docs are referenced, never inlined**: local absolute paths when the READMEs exist next to the
  app, otherwise their GitHub URLs. The prompt tells the AI to read the FAQ first and to get the
  command surface from `imc --help`.

`--json` document: `{ok, kind:"help", command, mode, waited, editId, promptFile, promptDataFile,
imc, docs, week, paths, pakTools, aiAgents}`. `docs` carries each document's `source`
(`local`/`url`), resolved `path` (local only) and always its `url`.

## Global options

| flag | values | meaning |
| --- | --- | --- |
| `-h`, `--help`, `-?` | — | print the CLI help (the command reference); `imc help` is the AI help session |
| `-v`, `--version` | — | print the version |
| `-j`, `--json` | — | machine output (see above) |
| `--no-progress` | — | disable the TTY activity line (`IMC_NO_PROGRESS=1` does the same) |
| `-c`, `--config <file>` | JSON file | deep-merge a config overlay for this run only (never persisted; first occurrence wins) |
| `-d`, `--description` | — | with `imc mods` listings/search: show descriptions |
| `-r`, `--readme` | — | with `imc mods` listings/search: show READMEs |
| `-f`, `--filter <f>` | `field:value` | repeatable AND-filter for `imc mods`, repack and `unpack`; `field` = `name`, `author`, `version`, `week`/`compatibility`, `imageURL`, `readmeURL`, `description`, `files`, `filetype`, `id`, `registry`/`source`, `any`/`all`/`*`; comma = OR inside one filter; `/re/` or `/re/i` = regex; an empty value (or `<field>:` with nothing after it) is a no-op |
| `--files` | — | with `imc mods` list/search: also list every downloadable container id |

## repack / merge

```powershell
imc <mod> [<mod> ...] [--out <dir|pak>] [--deploy] [--json] [-f <f> ...]
```

Pack one mod, or merge several into one pak. Inputs are resolved in order; the later mod wins on
merge conflicts.

- **Positionals**: `<mod> ...` — a bare name, a path to a `.pak`/`.exmodz`/`.zip`, a folder, or an
  `http(s)` URL.
- **Default output**: `pak_output_dir` from the config (relative values under `app_temp_dir`),
  as `<mod>_P.pak` for one mod or `IMC_Merged_Mod_P.pak` for a merge.
- **JSON**: `{ok, pak, deployed, week, mods[], warnings[]}`; `deployed` is `null` without
  `--deploy`.

| flag | values | meaning |
| --- | --- | --- |
| `-o`, `--out <dir\|pak>` | directory or `.pak` | output directory, or an exact pak path (its base name is reused for the merged EXMOD and `.md`) |
| `--deploy` | — | copy the resulting pak into the game mods dir |
| `--week [<n>]` | integer | deploy into `w<n>`; bare `--week` uses the current content week |
| `--data <folder>` | folder | use an alternative unpacked `data.pak` tree for this run |
| `--modlist <file\|->` | file or `-` | add inputs from a file/stdin (repeatable, expanded at its position; blank/`#` lines skipped) |
| `--force` | - | bypass merge safety errors (including payload conflicts and EXMOD dependency ordering) |
| `--force-uassets` | - | same, only for cooked asset binaries; the later mod wins |
| `--force-reorder` | - | reorder the inputs so every EXMOD `.dependencies[]` entry is merged first |
| `--merge-uassets` | - | merge overlapping cooked assets as Actor deltas instead of aborting |
| `--edit [<id>]` | 12-hex id | pause before the merge; write `continue.<id>`/`cancel.<id>` under `edits_dir` |
| `--editid <setid>` | 12 hex | enforce the edit session id (companion of `--edit`) |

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

## deploy (upload / copy without repacking)

```powershell
imc deploy [<mod> ...] [--target [<target>] ...] [--compress [7z|zip]] [--json]
```

Upload or copy **already-built** `.pak` artifacts. Deploy never repacks and never runs the
game-data merge path; it only resolves a deployable `.pak` (plus its readme) and copies/uploads
it to one or more targets.

- **No `<mod>`**: deploy the newest `.pak` in `pak_output_dir` (the "last repacked mod").
- **Resolution order** per `<mod>`: a typed path (`.pak`, or a folder containing paks) → the
  repacked folder → the extracted folder (only when that folder contains a `.pak`) → the
  downloads folder (a `.pak` first, otherwise a downloaded `.EXMODZ`/`.zip` is unpacked to a temp
  folder to find its `.pak`) → an online `mods download`. Ambiguous local matches are listed and
  never silently picked.
- **Readmes**: a paired readme is uploaded as `<pak file name>.readme.md` next to the pak.
- **Default target**: no `--target`, or a bare `--target`, uses the configured game mods dir
  (`icarus_content_path` + `icarus_content_mod_path`). An unconfigured game path is a hard error.
- **`--target` is repeatable**. Put `<mod>` operands before the targets: the token right after a
  `--target` is its value when it does not start with `-`. `--target=<value>` also works.

| target | transport |
| --- | --- |
| local folder, `file://` | filesystem copy (created when missing) |
| `ftp://`, `ftps://`, `dav://`, `davs://` | native `curl` (`dav`/`davs` become `http`/`https` PUT); **duck** is the fallback when curl fails or is absent |
| `ssh://`, `scp://`, `sftp://` | native `ssh` (mkdir) + `scp`; `sftp -b` is the fallback when `scp` is absent |
| any other scheme (`s3:`, `b2:`, `azure:`, `smb:`, ...) | Cyberduck CLI (`duck`) |

- **`--compress [7z|zip]`**: bundle each artifact plus its readme inside one archive per artifact,
  uploaded as `<pak>.7z` / `<pak>.zip` (readme inside as `<pak>.readme.md`). Bare `--compress`
  picks 7z when a 7-Zip binary is available, otherwise zip. Explicit `7z` without 7-Zip is an
  error (never a silent format switch).
- **JSON**: `{ok, command:"deploy", targets[], mods[], deployed[], errors[]}`.
- **Exit**: `0` everything uploaded, `1` nothing deployed (or a usage error), `2` partial success.

```powershell
imc deploy
imc deploy Alpha Beta --target D:\Icarus\Content\Paks\Mods
imc deploy Alpha --target sftp://user@host/mods --compress
```

## setup

```powershell
imc setup <target> [--force] [--json]
```

Each step is standalone; `setup all` runs them in dependency order: 7zip → pak tool → data →
specs → `registry.json` → repos → mods → migrate → mergeoptions. The informational `opencode`
step runs in `setup all` only when OpenCode is already on `PATH` (it is skipped silently when it
is not; no install is ever attempted).

- **Positionals**: `<target>` — `7zip`, `repak`, `unrealpak`, `opencode`, `duckcli`, `data`,
  `specs`, `registry.json`, `repos`, `mods`, `migrate`, `mergeoptions`, `all`.
- **JSON**: `{ok, target, steps: [{name, ok}], warnings[]}`. `steps` lists the steps that actually
  ran (skipped steps are absent).
- **Exit**: `0` usable, `3` setup failure.

`setup opencode` is **information only**: it prints whether OpenCode is detected, the npm/bun
install commands, the docs URL, free-model guidance and the `/connect` + `/models` setup steps.
It never runs an installer, never edits config and always exits `0`.

`setup duckcli` is **information only** too: it reports whether Cyberduck CLI (`duck`) is on
`PATH` and prints install instructions for Windows/macOS/Linux. `duck` is optional - `imc deploy`
prefers native `curl`/`ssh`/`scp`/`sftp` and only needs it for other URL schemes. Never installs.

| flag | values | meaning |
| --- | --- | --- |
| `--force` | — | `setup data`/`all`: force re-extract/overwrite of game data |

## config

```powershell
imc config [--json] [--descriptions] [--initial]
```

Print every effective config key, value and description (defaults + `config.json` store), followed
by the two resolved runtime keys `gameMods` and `permissiblePath`.

- **Default**: text report.
- **`--json`**: the effective config object plus `gameMods` and `permissiblePath` as **top-level**
  string keys (there is no `paths` block). `gameMods` is the resolved deploy folder;
  `permissiblePath` is the selected Config-Location base (where `config.json` / `prompts.json` /
  `registry.json` live).
- **`--descriptions`**: `{ "<key>": "<description>" }` instead of values (text: one
  `key: description` line). Includes `gameMods` and `permissiblePath`.
- **`--initial`**: the bundled `package.json` `config` values (the original shipped defaults), with
  no store merge and no resolved runtime keys.
- **`--initial --descriptions`**: `{ "<key>": { "description": "...", "initial": <value> } }` for
  the bundled keys.

`gameMods` / `permissiblePath` are computed per run and never written to the config store.

## start (MCP server)

```powershell
imc start [mcp|mcp-stdio] [-c <overlay>]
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
- The `Origin` header is validated against localhost (`403` otherwise, DNS-rebinding guard). A
  present but unsupported `MCP-Protocol-Version` header is a `400`; malformed JSON is `400` with
  `-32700`; a non-JSON `Content-Type` is `415`; any other path is `404`.

Both transports expose the same protocol surface:

- **Every command and flag is reachable**: typed tools cover `config`, `week`, `status`, `repos`,
  `data`, `game updates`, `mods list/download/extract/update/meta`, `unpack`, pack/merge, `convert`,
  `setup`, `update` and the `help`/`ai` session; `imc_run` takes a complete argv for the long tail.
- **Real CLI, one grammar**: each tool invokes the actual `imc` child process (with `--json` by
  default) instead of reimplementing the command. The tool result carries stdout/stderr and the exit
  code; `isError` is true for a non-zero exit.
- **Resources**: `imc://docs/commands`, `imc://docs/examples`, `imc://docs/automation` and
  `imc://docs/faq` expose the local READMEs as `text/markdown`.
- **`-c/--config <file>`** is forwarded to every child, so one overlay can sandbox the whole MCP
  session (relative dirs still resolve from the server's working directory).
- **Interactive surfaces are refused**: `--edit` cannot run over MCP (no keyboard), and the
  `help`/`ai` tool always uses `--no-wait`. A human still runs `imc <mod> --edit` in a terminal.
- **Other flags are refused**: the service grammar is only the optional target plus `-c`, so a
  mistyped `imc start --deploy` errors instead of silently starting a server (house rule).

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
  built `.pak` and the newest deployed `.pak`.
- **JSON**: `{week, game:{check,appid,checkedAt,online,installed,cacheHasNew}, extracted, pak,
  deployed, needsRepack, needsDeploy}`. Missing evidence never claims "needs".
- **Exit**: always `0` (informational).

## repos

```powershell
imc repos [--json]
```

List the configured repo sources.

- **Default**: one URL per line (`<url> -> <TYPE>` for non-default parsers).
- **JSON**: `{repos:[{url, type, typetitle}], total}`.
- **Flags**: `--fresh` refetches the merged repo list.

## data

```powershell
imc data [--json] [--fresh]
```

List cached game-data builds, their content weeks and build ids.

- **JSON**: `{week, update:{check,…}, data:[…]}`; the installed build is marked.
- **Flags**: `--fresh` also refetches the steamcmd game-update check.

## game updates

```powershell
imc game updates [--json] [--fresh]
```

Detailed client/server update status (installed vs available build, week, action).

- **JSON**: `{week, cacheDir, cacheBuildIds, apps:[…]}`.

## update (self-update)

```powershell
imc update [<latest|version>] [--pre-release] [--json]
```

- **Default**: list published releases and mark the running one.
- **Positional**: `latest` (newest stable) or a dotted version such as `0.1.100`.
- **JSON**: `{current, platform, arch, checkedAt, releases:[…]}`.
- **Flags**: `--pre-release` allows a pre-release on the `latest` channel (only valid here).
- A source run (`bun imc.ts`) refuses to replace itself but still prints the report.

## mods (list / search)

```powershell
imc mods [<term>] [--description] [--readme] [--json] [--fresh] [-f <f> ...] [--files]
```

List every mod in the merged repos, or fuzzy-search.

- **Positional**: `<term>` — fuzzy text, `field:value`, or `/regex/`; omit it to list everything.
- **JSON**: a streamed array `{…, mods:[…], total}`; every record carries `repo` plus `registry`
  (display name) and `registryType` (type id, e.g. `NMR`).
- **Text**: the last column is `| registry: <display name>` (e.g. `NexusMods Registry`).
- **Flags**: `--description`, `--readme`, `--files`, `-f`, `--fresh`.
- **`--readme` source**: a `mij` entry's own `readmeURL` is preferred. A shared author
  document is narrowed to that mod's `#`/`##`/`###` section; a dedicated readme is shown whole.
  The repo-level README is only the fallback: no `readmeURL`, or one that cannot be resolved/read.
  `NMR` rows use that mod's full Nexus description (fetched lazily per mod); `cfr`/`mir` serve their
  section/inline readme.

## mods download

```powershell
imc mods download <mod> [<mod> ...] [--out <dir>] [--json] [-f <f> ...]
imc mods download [--description] [--readme] [--json] [-f <f> ...]
```

Download mods by name, stable id, per-file id or URL. With **no names** it lists what is already
downloaded (local only, no network).

- **Nexus links**: `<mod>` may be our marker `nexus://<domain>/<id>` or the site's
  `nxm://<domain>/mods/<id>/files/<fid>?key=…&expires=…`. A full link pins the exact file and
  authorizes one `download_link` call with the pair (works on a free account, no API key). The pair
  is never stored or echoed; collections are rejected. Quote the link in the shell.
- **Direct URLs**: an `http(s)` archive URL whose path ends in `.pak`/`.exmodz`/`.zip`/`.exmod` is
  the file. A path without an extension is accepted when a sibling `modinfo.json` names the mod
  **or** the response advertises the archive name in `Content-Disposition` - which is what a
  browser-copied Nexus/CDN download link does. Always quote the URL so the shell does not split on
  `&`; signed values (`key`, `expires`, `user_id`, `h`, `signature`, `x-amz-*`) are redacted in
  every printed line and JSON record.
- **Default target**: `downloads_dir` (relative under `app_temp_dir`).
- **NexusMods**: the API download link needs a key. Without one (or on a free account) the command
  prints the mod page and a `Manual download:` line naming the configured `downloads_dir` where the
  browser archive belongs.
- **JSON (names)**: NDJSON — `{name, ok, archive, version, author, week, repo}` per name, then
  `{ok, downloaded, failed, mods:[…]}`.
- **JSON (listing)**: streamed array of local rows.
- **Flags**: `--out <dir>` root override; `-f` selects/picks files.

## mods extract

```powershell
imc mods extract <mod> [<mod> ...] [--out <dir>] [--unpacker repak|unrealpak] [--json] [-f <f> ...]
imc mods extract [--description] [--readme] [--json] [-f <f> ...] [--out <dir>]
```

Unpack downloaded mods the mod-manager way (`.EXMODZ`, `.pak`, bundles). With **no names** it lists
the extracted mods and marks locally patched ones (`-<n>`).

- **Default target**: `extracted_dir` (relative under `app_temp_dir`).
- **JSON (names)**: NDJSON — `{name, ok, dir, error}` per name, then
  `{ok, extracted:[{name,dir}], failed:[{name,error}], total}`.
- **JSON (listing)**: streamed array of local rows.
- **Flags**: `--out`, `--unpacker`, `--force` (overwrite a locally patched extracted mod), `-f`.

## mods meta

```powershell
imc mods meta ["*"|"all"|<mod> ...] [--force] [--fresh] [--json] [-f <f> ...]
```

Back-fill `.modinfo.json` / `.readme.md` sidecars from cached repo modinfos. With **no names** it
lists the downloads store and sidecar status.

- **JSON**: `{written, present, failed, records:[…]}`.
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
imc mods update [--json] [--fresh] [--simple] [-f <f> ...]            # compare installed vs repos
imc mods update ["*"|"all"|<mod> ...] [--json] [--fresh] [-f <f> ...] # re-download updates
imc mods update <mod> [<mod> ...] [--json] [-f <f> ...]               # named update
```

- **Bare**: compare every installed mod against the repos. `--simple` keeps only updates/warnings.
- **JSON (bare)**: `{checked, mods:[…], total, shown, summary:{upToDate,updates,warnings}}`.
- **JSON (`all`/`*`)**: the same document plus `updateAll:{targets,candidates,downloaded,failed,
  updatedMods,failedMods}`.
- **JSON (names)**: NDJSON — `{name, ok, installed, repo, error}` per name, then
  `{ok, updated:[{name,installed,repo}], failed:[{name,error}], total}`.
- `mods update all` only downloads; follow with `mods extract` before repacking.

## unpack

```powershell
imc unpack <mod> [--out <dir>] [--unpacker repak|unrealpak] [--json] [-f <f> ...]
```

Raw pak extraction (use `imc mods extract` for the mod-manager way). Always writes a folder; a
`.pak` target is a usage error.

- **Default target**: `extracted_dir` named after the bare mod.
- **JSON**: `{ok, outDir, target}` (failure: same keys plus `error`).

## convert

```powershell
imc convert <mod> [--base <dir>] [--week [<n>]] [--depot <dir>] [--manifest <id>]
            [--steam-user <name>] [--fresh] [--format patch|exmod] [--out <dir>]
            [--modinfo] [--verify <dir>] [--edit [<id>] [--editid <setid>]] [--force] [--json]
```

Convert a whole-table-dump or changed cooked-asset mod into a CrystalFerrai `.patch` (default) or a
table-only `.EXMOD`, diffed against a provable game-data base.

- **Positional**: exactly one `<mod>`.
- **Default output**: `<app_temp_dir>\convert\<modname>` plus `convert-report.md`.
- **JSON**: one report document (`serializeConvertReportJson`).
- **Base selection** (highest first): `--week` (cached build) → `--base` (trusted folder) →
  `--depot` (downloaded depot) → `--manifest` (steamcmd).
- **Flags**: `--format patch|exmod`, `--out`, `--modinfo`, `--verify <dir>`, `--force`, `--fresh`,
  `--edit`, `--editid`.
- **Exit**: `0` converted, `1`/`3` failure, `2` mismatch (`--verify`).
