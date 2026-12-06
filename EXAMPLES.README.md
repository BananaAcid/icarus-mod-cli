# imc — worked examples

Copy-paste examples for the whole command surface. [`COMMANDS.README.md`](COMMANDS.README.md) is the
per-command reference (positionals, flags, values, defaults, JSON shapes); `imc --help` is the
one-screen summary. This file is the short path from "I found a mod" to "it is in the game". For
scripted/scheduled runs and the PowerShell/Bash recipes that keep a mod set current, see
[`AUTOMATION.README.md`](AUTOMATION.README.md); for mod formats, the weekly loop and symptom-based
troubleshooting see [`FAQ.README.md`](FAQ.README.md).

`imc` below means the installed binary. From a source checkout, replace it with
`bun imc.ts` (same arguments, same output).

> **There is no `imc download`, `imc search` or `imc extract`.**
> Those actions live under `imc mods ...`: `imc mods download`, `imc mods "<term>"`,
> `imc mods extract`. `imc unpack` is the raw pak extractor, not the mod-manager extract.

Contents:

- [0. Once per install](#0-once-per-install)
- [1. Look at the install](#1-look-at-the-install)
- [2. Find, download, extract](#2-find-download-extract)
- [3. Convert a whole-file mod](#3-convert-a-whole-file-mod)
- [4. Pack, merge, deploy](#4-pack-merge-deploy)
- [5. When something goes wrong](#5-when-something-goes-wrong)

## 0. Once per install

```powershell
imc setup all
```

`setup all` runs, in dependency order: the `imc://` protocol handler, 7-Zip, the `uassetapi` backend
report (informational), the pak tool (repak, or UnrealPak when `pak_tool="unrealpak"`), game data,
specs, `registry.json`, repo sources, the modinfo cache, `migrate`, then `mergeoptions`; it finishes
with the informational `duckcli` then `opencode` reports. It exits `0` when every step is usable and
`3` otherwise — the same failure code as a failed pack. It ends by naming the only target it did not
trigger: the unselected pak tool. In the two final reports an installed `duck` / OpenCode (or another
AI harness) prints a short status, and a missing one prints the full instructions.

Each step is also callable on its own:

```powershell
imc setup imc-handler           # register imc:// links to `imc mods download` (per user)
imc setup imc-handler --dry-run # show the registry/.desktop plan without changing anything
imc setup imc-handler --unregister  # remove only imc's own registration
imc setup 7zip                  # ZIP extraction fallback (tar/bsdtar/7z are used when present)
imc setup repak                 # default pak tool
imc setup repak --check         # read-only: installed repak vs the pinned release (exit 0 match, 3 mismatch)
imc setup repak --force         # remove and re-download the pinned repak (recover a broken/outdated binary)
                                # --check and --force are separate runs (combining them is refused)
imc setup uassetapi             # report the cooked-asset backend this build has (no install; also an informational step in setup all; --ue5 builds include UE5 support)
imc setup unrealpak             # fallback pak tool (primary when pak_tool="unrealpak")
imc setup data                  # prepare the game-data cache
imc setup data --force          # re-extract/overwrite the cached game data
imc setup specs                 # write the EXMOD specification to the temp dir
imc setup registry.json         # write a demo local registry at the selected config base
imc setup repos                 # update the repo source snapshots
imc setup mods                  # reset the modinfo cache and refetch every repo's modinfo
imc setup migrate               # copy IMM's Extracted_Mods/TempDownload into the local dirs
imc setup mergeoptions          # build IMM Merge Options as ordinary EXMOD mods
imc setup opencode              # print OpenCode install/setup instructions (never installs)
imc setup duckcli               # print Cyberduck CLI (duck) instructions (never installs)
                                # both also print a short status when installed; direct calls always show the instructions
```

`setup migrate` also writes missing `.modinfo.json` sidecars. `setup mergeoptions` registers its
generated `mergeoptions_repo.json` in the local registry, so the options list like any other mod.

To cook assets for a UE5 game build, select the embedded UAssetAPI backend for one run (a JSON
overlay, never persisted). Nothing needs installing. Compiled release builds omit the embedded
bundle (the game is still UE4.27); a maintainer rebuild with `builder/build_bun.mjs --ue5` bakes it
in, otherwise point `UASSET_WASM2_BIN` at a prebuilt sidecar:

```powershell
'{ "asset_backend": "uassetapi" }' | Set-Content .\uassetapi.json
imc -c .\uassetapi.json status          # shows the backend and the highest engine it can write
imc -c .\uassetapi.json --modlist mods.txt --week --deploy
```

## 1. Look at the install

```powershell
imc config                 # every setting + its description (paths, dirs, AI agents)
imc config --json          # the same settings + resolved gameMods/permissiblePath (top-level)
imc config --descriptions  # just key -> description (add --json for a JSON map)
imc config --initial       # the original bundled package.json defaults
imc week                   # current content update week, e.g. 260 (bare integer)
imc week --json            # {"week": "260"} (string)
imc status                 # offline verdict: needs a repack? needs a deploy? + engine/pak fingerprint
imc status --json          # {week, game, engine, extracted, pak, deployed, needsRepack, needsDeploy, assetBackend}
imc repos                  # where mod info comes from
imc repos --json           # {repos:[{url,type,typetitle}], total}
imc data                   # cached game-data builds, their weeks and build ids
imc data --json            # {week, update:{check,...}, data:[...]}
imc data --fresh           # also refetch the steamcmd game-update check
imc game updates           # installed vs available build (game + dedicated server)
imc game updates --json    # {week, cacheDir, cacheBuildIds, engine, apps:[...]}
imc -v                     # version
imc -h                     # CLI help: the command surface (one screen)

# AI help session (distinct from `imc -h`): write a path-aware prompt and pause.
# Press `e` to launch a configured AI; any other key closes the session.
imc help                   # alias: imc ai
imc help --no-wait         # write prompt.<id> + prompt_data.json.<id>, then exit (no pause/AI)
imc help --json            # one session document; implies --no-wait
imc help --prompts         # prompt catalog: each prompt's purpose, placeholders, text + override files
imc help --prompts --json  # the same catalog as one machine-readable document
imc setup opencode         # print OpenCode install/setup instructions (imc never installs it)

# Debug/edit a mod with the same AI: the help prompt hands off to the repack pause.
imc MyMod --edit           # press e to launch the agent; edit the extracted folder + .EXMOD
imc MyMod --out D:\work\out --json   # verify the edited mod before deploying

# any command accepts a JSON config overlay (deep-merged, never persisted)
imc -c D:\work\config.override.json data --json
```

The AI help prompt reads **local copies of the docs when they exist** (absolute paths next to the
app, including `wiki/index.md`) and the GitHub URLs otherwise; it never inlines them, and it tells
the AI to read `FAQ.README.md` first. `imc help --json` reports the source actually used per
document under `docs.*.source` (`local` or `url`). Every prompt is a template in the packaged
`prompts.json`; a Config-Location `prompts.json` overrides it, and `imc help --prompts` documents
the placeholders.

`imc config` is the authority for paths. The defaults used below are:

| what | default |
| --- | --- |
| app temp root | `<app_temp_dir>` (shipped default: `.cache` next to `imc`; unset falls back to `.temp`) |
| downloads | `<app_temp_dir>\downloads` |
| extracted mods | `<app_temp_dir>\extracted` |
| game-data cache | `<app_temp_dir>\game_data\<buildid>` |
| `--edit` handshake files | `<app_temp_dir>\edits` |
| convert output | `<app_temp_dir>\convert\<modname>` |
| repacked paks | `<app_temp_dir>\repacked` |
| game mods dir | `<icarus_content_path>\Paks\mods` |

A relative value is resolved against the directory named in the table: temp sub-folders against
`app_temp_dir`, `icarus_content_mod_path` against `icarus_content_path`, and `app_temp_dir` itself
against the app directory (where `imc` lives). `config.json` next to `imc` may override any of
them; `imc config` shows the effective value and where it came from. `imc config --json` adds the
resolved `gameMods` (deploy folder) and `permissiblePath` (Config-Location base) as top-level keys;
the other directories stay as the relative config values above, so a script resolves the ladder
once (see the helper in [`AUTOMATION.README.md`](AUTOMATION.README.md#2-powershell)).

### Self-update

```powershell
imc update                      # list published releases, mark the installed one
imc update --json               # {current, platform, arch, checkedAt, releases:[...]}
imc update latest               # install the newest stable release
imc update latest --pre-release # allow a pre-release on the latest channel
imc update 0.1.100              # install a specific (published) version
```

Installing replaces the running binary. A source run (`bun imc.ts`) refuses to install itself but
still prints the status report. `--pre-release` is only valid on `imc update`.

## 2. Find, download, extract

```powershell
# list every mod in the merged repos (cached metadata; --fresh refetches)
imc mods
imc mods --json
imc mods --files                # also list every downloadable container of each mod

# fuzzy search by name, author, id or /regex/
imc mods "teleporter"
imc mods "laanp"
imc mods "name:/teleport/i"
imc mods -f "author:Jimk72" -f "week:260"   # ANDed filters, no search term needed
imc mods "cave" -f "name,readme:cave"       # comma = OR inside one filter
imc mods -f "registry:NMR"                  # only the NexusMods source (name/type both work)
imc mods "teleporter" -f "registry:mij"     # only GitHub ModInfo sources
imc mods "SalJam55/SalJam_SuperTeslaCoil" --readme  # the mod's own readmeURL section

# download by name, stable id, per-file id or URL
imc mods download Jimk72/Jimk_Teleporter
imc mods download laanp/laanp-RealLevels
imc mods download "https://example.com/mods/SomeMod.EXMODZ"
imc mods download Jimk_Teleporter --out D:\mods\downloads
imc mods download Jimk_Teleporter laanp-RealLevels --json  # NDJSON: one record per mod + summary
imc mods download "imc://download/Some_Mod"                  # the setup imc-handler link form

# fetch one exact GitHub release asset (instead of the rolling file URL)
imc mods download "SalJam_Workshop_Deployables@asset:123456789"
imc mods download "SomeMod@release:IcarusExmodz"

# a downloaded modpack/merged mod asks once (interactive): deploy it now? [y/N]
# non-interactive runs only print: imc deploy "<archive>"

# no names = list what is already downloaded (local only)
imc mods download
imc mods download --json
imc mods download -f "name:teleporter"

# extract downloaded mod(s) into the extracted dir
imc mods extract Jimk_Teleporter
imc mods extract laanp-RealLevels --unpacker repak
imc mods extract Jimk_Teleporter laanp-RealLevels --json  # NDJSON: one record per mod + summary
imc mods extract "D:\mods\MyOwnMod.zip" --out D:\work\extracted
imc mods extract "https://example.com/mods/SomeMod.EXMODZ"

# no names = list extracted mods (marks locally patched ones with "-<n>")
imc mods extract
imc mods extract --json

# back-fill metadata sidecars from the repo caches
imc mods meta all --fresh
imc mods meta "Jimk_Teleporter" --force
imc mods meta --json
```

`imc mods extract` unpacks the mod-manager way (`.EXMODZ`, `.pak`, bundles). Use `imc unpack <mod>`
only when you want the raw pak contents:

```powershell
imc unpack Jimk_Teleporter --out D:\work\teleporter-raw
imc unpack "D:\downloads\SomeMod_P.pak" --unpacker unrealpak
```

`unpack` always writes a folder (a `.pak` target is a usage error) and prints the folder path on
success. A bare archive name is looked up in the downloads dir; a path or URL is used as given.

### Keep mods current

```powershell
imc mods update                 # compare installed mods with the repos (header = repo id)
imc mods update --names         # same, with the human mod name as the header
imc mods update --simple        # only mods with an update/warning
imc mods update --json          # full compare document
imc mods update --json --simple # same document, filtered to updates/warnings
imc mods update all             # re-download every mod with an update
imc mods update all --names     # same, headers show the mod name
imc mods update "*" --json      # same, machine-readable
imc mods update Jimk_Teleporter # show old version, re-download, show new version
imc mods update Jimk_Teleporter laanp-RealLevels --json  # NDJSON: one record per mod + summary

# keep a mod on its current files: pin it (skipped by update / update all)
imc mods pin SalJam_Workshop_Deployables
imc mods pin --permanent SalJam_Workshop_Deployables  # also move+rename into downloads\_pinned
imc mods pin --json                        # list the pin store (update-only vs permanent)
imc mods download                          # local listing marks pinned rows
imc mods update "SalJam_Workshop_Deployables@asset:123456789"  # one-shot override of the pin
imc mods unpin SalJam_Workshop_Deployables  # restores files moved by a permanent pin
```

`mods update all` re-downloads archives into the downloads store; it does **not** re-extract them.
Follow it with `imc mods extract <updated names>` before repacking. `--simple` is only valid on the
bare `mods update`; `--names` works on bare update and on `all`/`"*"` (never on a named-only update).
Pinned mods are skipped and reported under `updateAll.pinned` / `updateAll.pinnedMods`.

## 3. Convert a whole-file mod

`imc convert` is for mods that ship **whole table dumps** or a changed cooked asset pair. It reads
the mod's own files, diffs them against a provable game-data base, and writes the smallest faithful
`.patch` (default) or table-only `.EXMOD`. Anything it cannot prove is refused with the first
difference — it never guesses.

`laanp-RealLevels` is a real example that converts cleanly (it ships a full
`D_CharacterGrowth.json` dump):

```powershell
# the mod declares no week, so name the base week explicitly
imc convert laanp-RealLevels --week 260

# same thing with a chosen output folder
imc convert laanp-RealLevels --week 260 --out D:\work\RealLevels-patch
```

With no `--out`, the result lands in `<app_temp_dir>\convert\laanp-RealLevels` together with
`convert-report.md`. The report names every target and every refusal.

### Choosing the game-data base

Highest priority first:

```powershell
# a cached content week (uses <app_temp_dir>\game_data\<buildid>)
imc convert laanp-RealLevels --week 260

# an explicit unpacked game-data folder (trusted as given)
imc convert laanp-RealLevels --base E:\game_data\26861028

# an already-downloaded Steam depot (folder or data.pak)
imc convert laanp-RealLevels --depot "C:\steamcmd\steamapps\content\app_1149460\depot_1149461" --week 260

# let imc run steamcmd for the exact build (needs an interactive terminal)
imc convert laanp-RealLevels --manifest 1234567890123456789 --steam-user yourname

# refresh/prepare the cache first, then convert
imc convert laanp-RealLevels --fresh --week 260
```

If the mod declares a week (in its `.EXMOD`/`mod.info`), omit `--week` and the matching cached
build is used. If the declared week is not cached, `imc data` shows what is available; download the
exact build with `--manifest` (or download it yourself and pass `--depot`).

`--force` is the only fallback: it uses the newest cache and marks the affected targets
**INCOMPLETE** in the report. It never invents values.

### Re-check, add mod.info, or emit an EXMOD

```powershell
# re-run the self-check on an existing converted folder; writes nothing
imc convert laanp-RealLevels --week 260 --verify D:\work\RealLevels-patch

# synthesize an opt-in mod.info next to the patch (never overwrites an existing one)
imc convert laanp-RealLevels --week 260 --modinfo

# table-only EXMOD instead of a CrystalFerrai patch (refuses removals)
imc convert laanp-RealLevels --week 260 --format exmod --out D:\work\RealLevels-exmod

# machine-readable report
imc convert laanp-RealLevels --week 260 --json
```

`--verify` exits `0` when everything verifies, `2` on a mismatch and `3` when the folder has no
convertible output. `--json` keeps stdout to the JSON document; the report files still land in the
output folder.

### Pause and fix the mod first (`--edit`)

```powershell
imc convert laanp-RealLevels --week 260 --edit
```

The command pauses **before scanning**, so edits made during the pause are picked up. It writes a
prompt and a small handshake protocol into `<app_temp_dir>\edits`:

| file | meaning |
| --- | --- |
| `prompt.<id>` | the full prompt (mod folder, base, depot guidance) |
| `prompt_data.json.<id>` | the same facts as JSON for tools |
| `continue.<id>` | write it to continue; the file's text is printed as the change summary |
| `cancel.<id>` | write it to abort; the file is kept for inspection |

With no `--editid`, `<id>` is a random 12-hex id printed by the command. Pin it when an external
watcher needs to know the name up front:

```powershell
imc convert laanp-RealLevels --week 260 --edit --editid 0123456789ab
# from the folder that contains imc (default app_temp_dir), write the continue file:
Set-Content ".\.temp\edits\continue.0123456789ab" "raised the level cap"
```

If `app_temp_dir` / `edits_dir` is overridden, use the path printed by `imc config`.

In an interactive terminal `e` launches a configured AI harness, `s` re-shows a hidden prompt, and
ESC/Ctrl+C cancels. The same pause is available for repacking (`imc <mod> --edit`). The prompt is
the `convert.prompt` template (repack: `pack.prompt`) in the packaged `prompts.json`; a user
`prompts.json` in a Config-Location overrides it. `imc help --prompts` prints every prompt key,
purpose and placeholder, and the AI help prompt explains this edit handoff.

## 4. Pack, merge, deploy

Pack one mod:

```powershell
imc Jimk_Teleporter --deploy
imc Jimk_Teleporter --deploy --json   # {ok, pak, deployed, week, mods[], warnings[]}
```

Pack the converted patch folder (a `.patch` mod is a normal mod input):

```powershell
imc D:\work\RealLevels-patch --deploy
```

Target a specific content week and/or choose the output:

```powershell
imc Jimk_Teleporter --week 260 --deploy
imc Jimk_Teleporter --out D:\work\Teleporter_P.pak
imc Jimk_Teleporter --out D:\work\out --deploy
imc Jimk_Teleporter --data E:\game_data\26861028 --deploy
```

A bare `--week` uses the release-aware current content week for the deploy subfolder (`w<week>`).
`--data` swaps the game-data folder for this run (useful when testing against another build).

Merge several mods into one pak (default name `IMC_Merged_Mod_P.pak`):

```powershell
imc Jimk_Teleporter laanp-RealLevels --out IMC_Merged_Mod_P.pak --deploy
imc Jimk_Teleporter laanp-RealLevels --out IMC_Merged_Mod_P.pak --deploy --json
```

Merge overlapping cooked assets instead of aborting (complete-or-refuse per asset):

```powershell
imc ModA ModB --merge-uassets --deploy
```

Each later mod's `.uasset`/`.uexp` pair is diffed against the game base like `imc convert` does,
then stacked on the earlier asset in the build tree. Disjoint CDO properties and SCS components
merge; the same property or component in both mods still aborts (exit 3) with the name, and
`--force-uassets` is the only fallback (the later binary wins). The per-asset delta is cached under
`<app_temp_dir>\cf_uasset_merge_cache`, so a repeat pack reuses it while the mod content is
unchanged.

Merge inputs from a list (one mod per line; `-` reads stdin; a merged `.EXMOD` uses its `Mods[]`
rank order):

```powershell
imc --modlist mods.txt --deploy
imc --modlist mods.txt --out D:\work\IMC_Merged_Mod_P.pak --deploy
Get-Content mods.txt | imc --modlist - --deploy
```

`--modlist` is **added to** the positional mods, in command-line order. Blank lines and `#`
comments are skipped. A line can be a name, a path, or a URL:

```text
# managed names (resolved in extracted first, then downloads)
Jimk_Teleporter
laanp-RealLevels
# own / manually downloaded content (paths are used verbatim)
D:\mods\MyOwnMod
D:\mods\MyOwnMod.zip
https://example.com/mods/AnotherMod.EXMODZ
```

An EXMOD can also declare what it builds on, and `imc` enforces the order:

```powershell
# SalJam_SuperTeslaCoil_fix declares "dependencies": ["SalJam_SuperTeslaCoil"]
imc SalJam_SuperTeslaCoil_fix SalJam_SuperTeslaCoil --deploy           # error (exit 3): dependency comes later
imc SalJam_SuperTeslaCoil SalJam_SuperTeslaCoil_fix --deploy           # works: dependency first
imc SalJam_SuperTeslaCoil_fix SalJam_SuperTeslaCoil --force-reorder --deploy
```

`--force-reorder` sorts the inputs so every declared dependency is merged first (otherwise the given
order is kept); set config `auto_reorder_dependencies` to `true` to do that by default. A missing
dependency or a cycle cannot be fixed by reordering and stays an error; `--force` builds anyway in
the given order. The key is `dependencies` (any case, the typo `dependecies` tolerated, a single
string works too), and each entry is a mod ID or name just like a `<mod>` positional.

`--edit` also works for repacking: `imc Jimk_Teleporter laanp-RealLevels --edit --deploy`.

Copy or upload a pak that is already built (no repack, no merge):

```powershell
imc deploy                                  # newest pak in pak_output_dir
imc deploy Alpha Beta                       # built paks for these mods
imc deploy Alpha --target D:\Icarus\Content\Paks\Mods
imc deploy Alpha --target D:\backup --target sftp://user@host/mods
imc deploy Alpha --target s3:bucket/mods --compress   # Cyberduck CLI (duck) or 7z/zip bundle
imc deploy Alpha --target D:\backup --compress zip --withpath   # archive extracts at the game root
imc deploy Alpha --target D:\backup --json  # {ok, command:"deploy", withPath, name, readme, week, targets[], mods[], deployed[], errors[]}
imc deploy --compress 7z --withpath --name "Icarus server modpack - w<week>" --readme "<name>.md"
```

`imc deploy` resolves an existing `.pak` per mod (typed path → repacked → extracted → downloads →
online), pairs `<pak>.readme.md` when present, and copies/uploads it to every target. No target
means the configured game mods folder. `--compress [7z|zip]` bundles the pak + readme; bare
`--compress` prefers 7z, and the default archive name drops `.pak` and a trailing `_P`
(`IMC_Merged_Mod_P.pak` → `IMC_Merged_Mod.7z`). `--withpath` (compress only) nests the payload
under `Icarus\Content\Paks\mods\` inside the archive. `--name <base>` renames the uploaded
pak/archive; `--readme [<template>]` also uploads the readme as a separate file (bare =
`<basename>.md`). Both accept `<week>` and `<version>`; `--readme` also accepts `<name>`,
`<basename>` and `<ext>`. Target output and JSON redact `user:pass@`. Exit codes: `0` all,
`1` none/usage, `2` partial. Non-native URL schemes (`s3:`, `b2:`, `azure:`, `smb:`, …) need
Cyberduck CLI — `imc setup duckcli` prints how to get it.

## 5. When something goes wrong

- **`MOD WEEK UNKNOWN` / base mismatch** — pass `--week <n>`, `--base <dir>`,
  `--depot <dir>` or `--manifest <id>`. `imc data` lists cached weeks; `imc week` prints
  the current one. `--force` is a last resort and marks targets incomplete.
- **`REFUSED: not found in the game paks`** — the mod ships a *new* asset, not a changed
  version of an existing one. Convert only handles deltas of assets that already exist in
  the base; a new asset stays a payload file and must be packed as-is.
- **Merge conflict** — disjoint table/asset deltas stack; two mods changing the same
  property or component abort. `--merge-uassets` merges cooked assets as Actor deltas, `--force`
  skips the clashing part, `--force-uassets` lets a later mod overwrite cooked asset binaries.
  All are merged-only escape hatches.
- **Nothing written** — convert refuses to create an output folder when it cannot prove a
  base (unless `--force`). Read `convert-report.md` for the per-target reason.
- **A scheduled run found no mods** — `mods update` only sees downloaded mods that have a
  `.modinfo.json` sidecar. Run `imc mods meta all --fresh` once, or `imc setup migrate` when
  coming from Icarus Mod Manager.
- **`--deploy` went to the wrong place** - `icarus_content_mod_path` is relative to
  `icarus_content_path`; a bare `--week` adds the `w<week>` subfolder. Check both with
  `imc config --json`, and run `imc status --json` to see whether the newest pak is actually
  deployed.

## 6. Drive imc from an AI agent (MCP)

`imc start mcp` is a Streamable HTTP MCP server on `http://127.0.0.1:7331/mcp` (config
`mcp_http_host`/`mcp_http_port`); `imc start mcp-stdio` is the same server over stdio for clients
that only speak that transport. For a network-visible server without editing the config, pass
`imc start mcp --host 0.0.0.0 --port 8100` (`--port` takes `0-65535`; both flags are refused with
`mcp-stdio`). Start it once (`imc start mcp`), register it, then ask the agent for
the action:

```jsonc
// OpenCode (opencode.json) - remote Streamable HTTP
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
// OpenCode (opencode.json) - stdio instead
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

Replace `<checkout>` with the path to the imc checkout (`bun` accepts forward slashes).

```text
"Search the imc repos for Teleporter, download and extract it, then merge it with
 laanp-RealLevels and deploy to the current week."
```

The agent picks `imc_mods_list` -> `imc_mods_download` -> `imc_mods_extract` -> `imc_pack`, or
calls `imc_run` with the equivalent argv. Results are the real CLI's JSON plus the exit code, so a
failed pack is visible as `isError` instead of a successful-looking text blob. `--edit` is refused
over MCP; run it in a terminal.

## License and third-party notices

`imc` is MIT-licensed. Third-party code and code ported or derived from a third-party source -
including the Apache-2.0 **CrystalFerrai/IcarusModManager** `cfp` patch channel - are listed with
their copyright notices and full license texts in
[THIRD-PARTY-NOTICES.md](https://github.com/BananaAcid/icarus-mod-cli/blob/main/THIRD-PARTY-NOTICES.md).
`LICENSE` and `THIRD-PARTY-NOTICES.md` ship with every release.
