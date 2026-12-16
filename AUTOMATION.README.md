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

`imc mods update` (bare) is informational and **always exits 0** — read `summary.updates` from
`--json`. `imc mods update all` uses `0/1/2` for the downloads it performed and reports skipped
pins under `updateAll.pinned` / `updateAll.pinnedMods`. `imc mods pin` / `imc mods unpin` return
`{ok, action, file, pins}` (list) or the added/removed lists (mutation).

**Streams:** human results go to stdout; warnings/conflicts/errors go to stderr (and so does the
interactive activity line - a throttled live download byte count for repo mod downloads and the
`setup` tool installers; `--no-progress` / `IMC_NO_PROGRESS=1` disables it). A non-empty stderr is not
a failure signal; use the exit code. Expected user errors are one line on stderr with no stack;
unexpected errors print `Main error:` plus a stack.

**Color:** one gate covers every colored surface (the `--help` screen, the ` | ` mod-listing rows,
the `mods update` compare table and the pack/merge log lines): `NO_COLOR` disables, `FORCE_COLOR`
(any value except `0`/`false`) forces - even into a pipe - and otherwise only the interactive
console gets ANSI. So a
captured or redirected stdout is plain, `$out = imc mods 2>&1` stays parseable without stripping
escape codes, and an explicit `FORCE_COLOR` is the supported way to keep color in a log. `--json`
never carries ANSI. The `-s`/`--simple` listing flag is a text shortcut for the same reason:
it hides the `file:`/`modinfo:`/`repo:` columns; JSON always carries every field (the pair is
refused).

**JSON:** every command accepts `--json`; stdout stays machine-only (warnings/progress on stderr).
Multi-item commands (`mods download/extract/update <names>`) stream **NDJSON** — one object per
finished item, then a final summary — so a consumer can act on each line as it arrives. `mods`
list/search keep their streamed single array. `imc config --json` now includes the resolved
`gameMods` and `permissiblePath` as top-level keys (the other directories stay relative config
values), and pack/merge returns `{ok, pak, deployed, week, mods[], warnings[], modpack?}`, so the recipes no
longer derive the output path. `imc status --json` is the offline repack/deploy verdict.

**PowerShell JSON parsing:** pipe straight into `ConvertFrom-Json` and check `$LASTEXITCODE`.
`ConvertFrom-Json` does not change it. For NDJSON, `Get-Content` the lines and parse each one.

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
- The prompt references the local docs (absolute paths, including `wiki/index.md`) when present,
  otherwise their GitHub URLs; `docs.*.source` in the document says which.
- The optional question operand is echoed as `.question`; `.logs` carries `detected`, `note` and
  `files[]` (kind, origin, path, exists, size, modified, backups) for the client and/or server
  `Icarus.log` locations. `imc` never reads the log body.
- `.aiAgents` lists the configured harness names in launch order (after `<fix:opencode>`
  resolution and any `IMC_AIAGENT_CMD` prepend). Each `config.ai_agents` entry is
  `{name?, detect?, cmd}`: `detect: true` = always installed (no probe), `false` = never detected,
  a command string = run through the shell (exit `0` = installed), absent = default
  `<first cmd token> -v`. `IMC_AIAGENT_CMD='{"name":"","detect":"","cmd":[""]}'` prepends one
  agent when it is a valid JSON object (invalid JSON warns and is ignored). `imc` never installs a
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
  exit `3` on failure, `--json` emits the standard setup document). `--latest` (only with `now`) resolves the latest stable
  GitHub release instead of the pin and reuses only when the installed version matches that tag.
  `imc help` and `setup all` never install a harness; `setup all` finishes with the informational
  `duckcli` then `opencode` reports: status when OpenCode, another harness or a local internal
  install exists, instructions otherwise.
- `imc setup imc-handler` registers the per-user `imc://` protocol handler (also part of `setup all`);
  `--dry-run` prints the plan and `--unregister` removes only imc's own key/file.
- `imc setup uassetapi` reports the cooked-asset backend this build can use (the UE5-capable
  backend); it exits `0` when the embedded bundle answers and `3` when the build has none. The
  bundle is baked in by `builder/build_bun.mjs --ue5`; `setup uassetapi` never installs or builds
  anything. `setup all` runs it as an informational step (a build without the bundle does not fail
  the run) and ends by naming the only target it did not trigger (the unselected pak tool); that
  list is text-only, so `--json` consumers should read `steps` (did run) instead.
- `imc setup repak --check` is the read-only version check: exit `0` when the installed `repak`
  matches the pin, `3` when it is missing or differs. `--json` carries
  `{ok, target, check, installed, pinned, matches}`; `--force` re-downloads the pinned binary.
  `--check` and `--force` together are refused (exit `1`) - branch on the `--check` exit code and
  run `--force` separately. `--force` is accepted by `setup data`/`all`/`repak` and `setup opencode now` only;
  `--latest` is accepted by `setup opencode now` only. For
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
if ($res.updateAll.downloaded -gt 0) {
    & $IMC mods extract @($res.updateAll.updatedMods)
    if ($LASTEXITCODE -ne 0) { throw "re-extract failed ($LASTEXITCODE)" }
}
if ($rc -eq 1) { throw 'every update download failed' }
if ($rc -eq 2) { Write-Warning 'some update downloads failed; continuing with the rest' }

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
`imc://https//host/file.zip`), which downloads exactly like a plain URL argument. A downloaded
modpack/merged mod triggers a deploy question **only on an interactive TTY**; scripted runs never hang
- they print the `imc deploy "<archive>"` hint. An `imc://` run additionally holds its console open
with `Press any key to close this window...`, but only when stdin and stdout are real TTYs and `--json`
is off - automation never waits. In `--json` the per-name record and the summary carry `mergedPack`,
`deploySignals` and `deploySuggested`; a confirmed deploy that fails exits `3`. The record's `week`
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
$pak = $pack.pak   # resolved artifact path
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
overrides it. The pack document gains `modpack: {mode, constituents[], patches?[], degraded[],
unrecoverable[]}` (`patches[]` = `{file, kind, target}` per emitted CF document, patch mode only);
script a health check on `degraded`:

```powershell
$pack = & $IMC --modlist .\mods.txt --recoverable mixed --out $pak --json | ConvertFrom-Json
if (-not $pack.ok) { throw "pack failed: $($pack.error)" }
if ($pack.modpack.degraded.Count) {
  Write-Warning "$($pack.modpack.degraded.Count) table(s)/asset(s) are baked payload copies (mixed: carried as-is on repack, not re-derived - run imc convert for merge semantics)"
}
```

A degraded build still exits `0`; `degraded[]` is the machine-readable signal, `warnings[]` the
human one.

#### 2.4.1 Build a container instead of a pak (`imc pack`)

```powershell
# one mod -> Alpha.EXMODZ (IMM-native rows + payload)
$c = & $IMC pack Alpha --type exmod --json | ConvertFrom-Json
if (-not $c.ok) { throw "pack failed: $($c.error)" }
$container = $c.container   # resolved archive path

# several mods -> offline-rebuildable .MODPACKZ in a chosen folder (trailing \ = dir)
& $IMC pack Alpha Beta --type mixed --out D:\dist\ --json | ConvertFrom-Json | ForEach-Object {
  if (-not $_.ok) { throw "pack failed: $($_.error)" }
  $_.container
}

# 7z envelope (needs 7-Zip; --container is envelope-only, --type still picks the layout)
& $IMC pack Alpha --type mixed --container modpack7z --out D:\dist\Alpha.MODPACK7z --json | ConvertFrom-Json | ForEach-Object {
  if (-not $_.ok) { throw "pack failed: $($_.error)" }
  "{0} {1} {2}" -f $_.containerType, $_.ext, $_.container
}

# a CrystalFerrai patch set, renamed; fail the script on a table the type cannot express
& $IMC pack Alpha --type patch --name "Alpha w<week>" --json | ConvertFrom-Json | ForEach-Object {
  if (-not $_.ok) { throw "pack failed: $($_.error)" }
  if ($_.delta.payloadOnly.Count) { Write-Warning "shipped as dumps: $($_.delta.payloadOnly -join ', ')" }
}
```

`imc pack` is scriptable exactly like a repack: same inputs (`--modlist`, URLs, `--week`,
`--force*`), same exit codes (`1` usage, `3` merge/expressibility/write failure or missing 7-Zip), and
a JSON document of its own — `{ok, type, name, container, containerType, ext, entries, bytes,
withData, week, mods[], delta, warnings[]}`. `containerType` is the selected `--container` token;
`ext` is the actual output extension (an explicit `--out` file keeps its own ext, or gets the
container ext appended when it has none). `delta` is `{rows, patches, dumps, payloadOnly[]}` for
`exmod`/`patch` and `null` for `mixed`/`minimal`/`none`. It never writes a `.pak` and never deploys,
so it is the artifact step for
a distribution pipeline. `--id "owner/name"` (or `owner/`, or bare `name`) pins the owner-qualified
identity written into the `.EXMOD` header and `mod.info`; the owner ladder is `--id` >
`IMC_MOD_ID_OWNER` > config `mod_id_owner` > OS user, so a CI job can set `IMC_MOD_ID_OWNER` once
instead of passing `--id` on every run. A repack's merged spec states the effective `type` in the same
header.

A bash equivalent:

```bash
# bash equivalent
container=$(imc pack Alpha Beta --type mixed --out "$OUT" --json | jq -r '.container') || exit 3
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
$deployed = $pack.deployed   # $null when --deploy was not requested

# deploy into the current content week's subfolder: Paks\mods\w<week>
imc --modlist .\mods.txt --out $pak --deploy --week
imc --modlist .\mods.txt --out $pak --deploy --week 260

# or copy an already-built pak manually
$week = [int](& $IMC week)
$targetDir = Join-Path $p.GameMods "w$week"
New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
Copy-Item -LiteralPath $pak -Destination (Join-Path $targetDir 'IMC_Merged_Mod_P.pak') -Force
```

`--deploy` copies the pak and, for a merged pack, the `<base>.md` list. It never deploys after a
failed pack (exit 3).

#### Deploy an already-built pack to a server

`imc deploy` never repacks; use it when the pack already exists. `--name` renames the upload,
`--readme` adds the readme as a separate file (bare = `<basename>.md`), and both accept `<week>`
and `<version>`; `--name` also `<name>`/`<basename>` (the pak base, the same resolver as
`imc pack --name`):

```powershell
$week = (& $IMC week --json | ConvertFrom-Json).week
$pak  = Join-Path $p.Repacked 'IMC_Merged_Mod_P.pak'
$name = "Icarus server modpack - w$week"

imc deploy $pak --compress 7z --withpath --name $name --readme "<name>.md" `
    --target 'D:\temp\icarus- server nabil-mod pak' `
    --target 'ftps://user:pass@example.com/web' --json | ConvertFrom-Json
```

Uploaded files: `Icarus server modpack - w<week>.7z` and `Icarus server modpack - w<week>.7z.md`.
The default compressed name already drops `.pak` and a trailing `_P` (`IMC_Merged_Mod_P.pak` →
`IMC_Merged_Mod.7z`). `user:pass@` is redacted from stdout/JSON/errors; only the real transfer URL
keeps it, so prefer `.env`/secret stores over literals on a command line.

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
if ($upd.updateAll.downloaded -gt 0) {
    & $IMC mods extract @($upd.updateAll.updatedMods)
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

Write-Host "imc: pak $($pack.pak)"
if ($Deploy) { Write-Host "imc: deployed $($pack.deployed)" }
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
mapfile -t updated < <(jq -r '.updateAll.updatedMods[]?' <<<"$res")
if ((${#updated[@]})); then
  "$IMC" mods extract "${updated[@]}"
fi
(( rc != 1 )) || { echo 'every update download failed' >&2; exit 1; }
(( rc != 2 )) || echo 'warning: some update downloads failed' >&2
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
echo "pak: $(jq -r '.pak' <<<"$pack")  deployed: $(jq -r '.deployed' <<<"$pack")"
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
mapfile -t updated < <(jq -r '.updateAll.updatedMods[]?' <<<"$upd")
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

echo "imc: pak $(jq -r '.pak' <<<"$pack")"
[[ $DEPLOY == 1 ]] && echo "imc: deployed $(jq -r '.deployed' <<<"$pack")"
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
- Named `mods download/extract/update <names> --json` stream **NDJSON**: each line is a complete
  object, the last line is the summary. `mods update all`, `mods meta`, `convert` and `--verify`
  stay a single document, so `ConvertFrom-Json` / `jq` on the whole stdout still works.
  `convert --json` records the resolved output (`format: "auto"` by default plus a per-table
  `channel` of `exmod`/`patch` and `copied: true` for carried payload), the resolved `diff` policy
  (`forward`/`2way`), and `--verify` accepts `patch`, `exmod` and `auto` folders (exit `2` names the
  mismatched table row or payload file).
- If `mods update` reports warnings (`not found in online repos`, locally patched), they are not
  failures; the mod stays in the pack as-is.
- `imc repos -s` (or `--simple`) prints only the repo URLs, one per line, never colored - pipe it
  straight into a script (`imc repos -s | ...`). `imc repos --json` stays the machine form
  (`{repos:[{url, type, typetitle, registries}], total}`); the two do not combine (`-s --json` exits 1).
  The source list is the ordered `config.registries` array of `{type, url, name}` entries; a store
  value replaces the bundled list wholesale (`[]` = none). `imc setup repos` exits `3` only when the
  configured registries yield an EMPTY merged repo list - one unavailable source is tolerated while
  another entry still provides repos.
- `imc deploy` is the no-repack path: it uploads/copies a pak that is already built (or the newest
  one in `pak_output_dir`) to the game folder or to repeatable `--target` folders/URLs. Use it when
  the build is done and only the copy step failed or the target changed:
  `imc deploy <mod> --target <folder|url> [--compress [7z|zip] [--withpath]] [--json]` (`0` all, `1` none,
  `2` partial). `--withpath` stores the archive payload under `Icarus\Content\Paks\mods\`.
  `ftp://`/`ftps://` uploads trust the server certificate by default (self-signed/expired mod
  servers); add `--secure` to verify it. When curl fails, `duck` is retried as the fallback (it
  resumes data-channel TLS sessions, which curl/Schannel cannot; FileZilla requires that).
  Non-native schemes need Cyberduck CLI; `imc setup duckcli` prints the install steps.
- `imc pack <mods> --type <t>` is the container path for a distribution pipeline: same merge, no
  `.pak`, no deploy. `--type` is required (`exmod`/`mixed`/`minimal`/`none`/`patch`; content and
  layout) and `--container <exmodz|zip|patchzip|modpackz|patch7z|modpack7z|7z>` picks only the
  envelope (defaults `exmod` → `.EXMODZ`, `patch` → `.patch.zip`, `mixed`/`minimal`/`none` →
  `.MODPACKZ`; 7z envelopes need 7-Zip, missing exits `3`). `--out` ending in `\` or `/` is a
  directory (`<name><container-ext>`); any other `--out` is a file kept verbatim (container ext
  appended only when the basename has none; a disagreeing ext warns). Exit `1` = usage, `3` =
  merge/expressibility/7-Zip/write failure. Its document is `{ok, type, name, container,
  containerType, ext, entries, bytes, withData, week, mods[], delta, warnings[]}` (not the repack
  `pak` document).

## 5. MCP clients (AI agents)

`imc start mcp` serves the CLI as an MCP server over **Streamable HTTP** (`POST
http://127.0.0.1:7331/mcp` by default); `imc start mcp-stdio` is the same protocol surface over
stdio (opt-in, for clients that cannot speak HTTP). Both expose typed tools for every command
surface plus `imc_run` for an arbitrary argv. Register the server once with the client; the client
then calls tools instead of composing shell lines. Repacks go through `imc_pack`; the container
command has its own `imc_pack_container` tool (`mods`, required `type`, `container`, `name`,
`withData`, `out`, the merge flags). For direct URLs, request/response payloads and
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
  stdout is JSON; `isError` mirrors a non-zero exit. NDJSON commands come back as a parsed array.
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
