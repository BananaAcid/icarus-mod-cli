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
`--json`. `imc mods update all` uses `0/1/2` for the downloads it performed.

**Streams:** human results go to stdout; warnings/conflicts/errors go to stderr (and so does the
interactive activity line). A non-empty stderr is not a failure signal; use the exit code. Expected
user errors are one line on stderr with no stack; unexpected errors print `Main error:` plus a stack.

**JSON:** every command accepts `--json`; stdout stays machine-only (warnings/progress on stderr).
Multi-item commands (`mods download/extract/update <names>`) stream **NDJSON** — one object per
finished item, then a final summary — so a consumer can act on each line as it arrives. `mods`
list/search keep their streamed single array. `imc config --json` now includes the resolved
`gameMods` and `permissiblePath` as top-level keys (the other directories stay relative config
values), and pack/merge returns `{ok, pak, deployed, week, mods[], warnings[]}`, so the recipes no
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
imc help --json --editid 0123456789ab   # fixed id for watchers/tests
```

- Exit `0`; nothing pauses, no signal files are created and no AI is launched.
- The prompt references the local docs (absolute paths) when present, otherwise their GitHub
  URLs; `docs.*.source` in the document says which.
- `imc setup opencode` prints the harness instructions. `imc` never installs an AI harness.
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
$data = & $IMC data --json | ConvertFrom-Json
if ($data.update.check -eq 'available') {
    & $IMC setup data --force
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

# 1. game update -> refresh cached game data
if [[ $(jq -r '.update.check' <<<"$("$IMC" data --json)") == available ]]; then
  "$IMC" setup data --force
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
  `--data` / `--base` on convert).
- `mods update all` downloads; `mods extract` applies; the packer reads the extracted tree.
- Named `mods download/extract/update <names> --json` stream **NDJSON**: each line is a complete
  object, the last line is the summary. `mods update all`, `mods meta`, `convert` and `--verify`
  stay a single document, so `ConvertFrom-Json` / `jq` on the whole stdout still works.
- If `mods update` reports warnings (`not found in online repos`, locally patched), they are not
  failures; the mod stays in the pack as-is.
- `imc deploy` is the no-repack path: it uploads/copies a pak that is already built (or the newest
  one in `pak_output_dir`) to the game folder or to repeatable `--target` folders/URLs. Use it when
  the build is done and only the copy step failed or the target changed:
  `imc deploy <mod> --target <folder|url> [--compress] [--json]` (`0` all, `1` none, `2` partial).
  Non-native schemes need Cyberduck CLI; `imc setup duckcli` prints the install steps.

## 5. MCP clients (AI agents)

`imc start mcp` serves the CLI as an MCP server over **Streamable HTTP** (`POST
http://127.0.0.1:7331/mcp` by default); `imc start mcp-stdio` is the same protocol surface over
stdio (opt-in, for clients that cannot speak HTTP). Both expose typed tools for every command
surface plus `imc_run` for an arbitrary argv. Register the server once with the client; the client
then calls tools instead of composing shell lines.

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
  (default `7331`, `0` = OS picks) select the Streamable HTTP bind; the bound URL is logged to
  stderr. `0.0.0.0` exposes it with **no authentication**. The endpoint path is always `/mcp`.
- **HTTP shape**: a JSON-RPC request returns `application/json`; a notification returns `202` with
  no body; `GET`/`DELETE` return `405` (`Allow: POST`). A foreign `Origin` is `403`, a non-JSON
  body `415`, malformed JSON `400 -32700`, and an unsupported `MCP-Protocol-Version` `400`.
- **Sandbox the session**: pass `-c <overlay.json>` after `start mcp` / `start mcp-stdio` (it is
  forwarded to every tool call). Relative dirs resolve from the client's working directory, so an
  absolute overlay is the reliable choice.
- **Every result is the real CLI**: `structuredContent` carries `{ok, exitCode, command, data}` when
  stdout is JSON; `isError` mirrors a non-zero exit. NDJSON commands come back as a parsed array.
- **No interactive tools**: `--edit` is refused and `help`/`ai` always run with `--no-wait`. Use the
  normal terminal for a human edit pause.
- Resources `imc://docs/commands`, `imc://docs/examples`, `imc://docs/automation` and
  `imc://docs/faq` expose the local READMEs to the client.
