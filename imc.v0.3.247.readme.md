```
 _                                                    _            _ _
(_) ___ __ _ _ __ _   _ ___       _ __ ___   ___   __| |       ___| (_)
| |/ __/ _` | '__| | | / __|_____| '_ ` _ \ / _ \ / _` |_____ / __| | |
| | (_| (_| | |  | |_| \__ \_____| | | | | | (_) | (_| |_____| (__| | |
|_|\___\__,_|_|   \__,_|___/     |_| |_| |_|\___/ \__,_|      \___|_|_|

```

# Icarus Mod CLI (IMC) - v0.3.247

IMC is a terminal-only mod manager and repacker for the game Icarus (First Cohort).
It downloads, extracts and merges mods into one game-ready pak (or container), converts
whole-file mods into update-safe mods, and keeps them working across the weekly content
updates - on the local game and on dedicated servers.

IMC builds merged mods that are compatible with Jimk72's Icarus Mod Manager (IMM), but it
is command line only, scriptable and supports more mod formats than IMM does.


> [!IMPORTANT]
> **Pre-release.** v0.3.247 is a pre-release (version < 1.0.0). Everything listed in
> `imc --help` is expected to work and repacking/merging is stable, but it is still beta
> software. Windows x64 and Linux (x64 and arm64) binaries are published.

## Highlights

- terminal only, one single binary, no installer
- mods are re-merged against the current game data on every weekly update
- works for the local game and for dedicated servers
- JSON output on every command (`--json` / `-j`), including all setup commands, so weekly
  updates can be automated
- human-readable `[<Tag>]` output markers on the approved commands, with `[WARNING]` and
  info markers while `--json` stays raw and machine-readable
- merged mods are compatible with IMM; mod-manager presets via
  `imc pack --preset jkimm|cfimm|slimm|imcmm`
- UE4SS core setup (`imc setup ue4ss`) and UE4SS mods alongside paks, plus
  Starlink-compatible mod bundles
- deploy built paks and already packed mod files (`imc deploy`, `imc deploy --verbatim`)
  locally or remotely (rclone first, then duck, then curl)
- shell completions for bash, zsh, fish, PowerShell 7 and Windows PowerShell
  (`imc setup autocomplete`)
- faster packing with native 7-Zip first and the embedded 7z wasm fallback
  (`imc setup 7zip`)
- MCP server (`imc start mcp`) so AI agents and scripts can drive IMC
- built-in self-update (`imc update`), plus desktop first-run setup zips for
  Windows and Linux

## Supported mod types

- `.EXMOD`, `.EXMODZ`, `.MODPACKZ`, `.patch.zip`, `.patch.7z` and `.7z` mod containers
- `.pak` files (including Vortex/NexusMods downloads)
- UE4SS mods (Lua/C++ component folders, carried through pack, extract, repack and deploy)
- laanp `*_Script.txt` scripts (applied natively at merge time)
- CrystalFerrai patch mods (`.patch` + `mod.info`, natively - IMM does not)
- CrystalFerrai source mods and readme repositories
- mixed mods (EXMOD + CrystalFerrai patches + pak inside one zip or EXMODZ)
- mod packs (a pak with several mods merged, plus its `.EXMOD`)
- mod bundles (a zip that contains several mods, handled as one input)
- Starlink-compatible mod bundles (`imc pack ... --type bundle`, `.bundle.zip`)
- IMM Merge Options (shipped as ordinary EXMODs, still IMM-compatible)
- mods from your own local/network registry (`registry.json`)

## What is new since v0.3.242 (up to v0.3.247)

- **desktop first-run setup zips** - Windows and Linux releases also ship
  `imc-windows-x64_setup.zip`, `imc-linux-x64_setup.zip` and
  `imc-linux-arm64_setup.zip` (no macOS variant). They contain the same files as the
  normal release zip plus a `DO_SETUP` marker next to the binary (default content:
  `autocomplete` then `7zip`). Running bare `imc` once on a first start shows the version
  info, runs `setup all` plus those extra steps and records the version in
  `<app_temp_dir>/run.json`; a later start of an already-set-up version offers an
  available update and runs `setup repos` + `setup mods`. Normal release zips never
  contain `DO_SETUP` (bare `imc` prints usage and exits `0`), and `imc update` skips
  `*_setup.zip` assets.
- **release archive layout** - the dashed release zips (`imc-windows-x64.zip`,
  `imc-linux-x64.zip`, `imc-linux-arm64.zip`) now contain the plain binary name
  (`imc.exe` on Windows, `imc` on Linux) alongside `LICENSE`, `THIRD-PARTY-NOTICES.md`
  and this version readme. `imc update` installs both the new plain payload and legacy
  dashed-name archives.
- **human output markers** - approved commands prefix lines with `[<Tag>]` markers
  (`[Pack]`, `[Deploy]`, `[Setup] [<step>]`, ...); warnings render as
  `[Tag] [WARNING] ...` in bold yellow and setup info-only blocks start with an info
  marker in bold cyan. `--json` output, warnings and setup step details stay raw.
- **`imc config` improvements** - interactive-TTY colors, glob search (`*` and `?`) over
  keys and displayed values, and `imc config set` / `imc config reset` to edit the user
  config store with JSON-compatible values.
- **wider Icarus install discovery** - Linux, Wine/Proton, Bottles, SteamCMD, Lutris,
  Heroic Games Launcher and UMU launcher installs are discovered for config defaults,
  alongside the existing Windows Steam registry/library discovery.
- **bare `imc` usage** - running `imc` without arguments (without a `DO_SETUP` trigger)
  now prints the full usage screen and exits `0`; invalid `--help <topic>` and missing
  `setup` targets still exit `1`.

> [!WARNING]
> Deploying remotely and packing UE4SS containing mods is barely tested.

## Installation

Windows:

1. Download `imc-windows-x64.zip` from the releases page and unzip it into a folder of
   your choice. The archive contains the executable (`imc.exe`), `LICENSE`,
   `THIRD-PARTY-NOTICES.md` and this readme - keep the license files with the executable.
2. Open a terminal in that folder.
3. Run `imc setup all` once. It creates the config, downloads the helper tools
   (repak, UnrealPak, 7-Zip) and prepares the game data cache. See `imc --help` for the
   individual `setup` steps.

Windows first-run variant: download `imc-windows-x64_setup.zip` instead, unzip it and
run `imc.exe` once with no arguments. The bundled `DO_SETUP` marker runs the same first
start as above, plus `setup autocomplete` and `setup 7zip`. Delete `DO_SETUP` afterwards
if you want bare `imc` to show usage.

Linux:

1. Download `imc-linux-x64.zip` (or `imc-linux-arm64.zip`) and unzip it into a folder of
   your choice. The archive contains the executable (`imc`), `LICENSE`,
   `THIRD-PARTY-NOTICES.md` and this readme.
2. Make it executable (`chmod +x imc`) and open a terminal in that folder.
3. Run `./imc setup all` once to create the config, download the helper tools and prepare
   the game data cache.

Linux first-run variant: download `imc-linux-x64_setup.zip` (or
`imc-linux-arm64_setup.zip`), unzip it, run `chmod +x imc` and start it once with no
arguments. The bundled `DO_SETUP` marker triggers the same first-run setup plus
`setup autocomplete` and `setup 7zip`; delete `DO_SETUP` afterwards to get the normal
bare-`imc` usage screen.

`imc config` prints every setting together with its description. Your own overrides live
in `config.json` next to the binary (or in the user config store); the packaged
`package.json` only holds the defaults.

## Usage

Run the one-time setup first:

```bash
imc setup all
```

Optionally install shell completions for your shell and the cached rclone upload helper:

```bash
imc setup autocomplete
imc setup rclone now
```

Repack one or more mods and copy the result into the game:

```bash
imc TrueProgression_LevelCap313 laanp-RealLevels --deploy
```

`--week [number]` targets a specific content week (bare `--week` uses the current one).
`--out FOLDER` or `--out FILE.pak` chooses the output, `--modlist FILE` (or `-` for stdin)
adds mod names from a list, and `--edit` pauses before the merge so mods can be adjusted.

Find, download and update mods:

```bash
imc mods "teleport"
imc mods "teleport" --image
imc mods download Jimk72/Teleporter
imc mods download "https://www.nexusmods.com/icarus/mods/123@file:PAK" -n
imc mods update all
```

Convert a whole-file mod and build a distributable container:

```bash
imc convert MyPakMod
imc pack MyMod --preset jkimm
imc pack MyMod OtherMod --type mixed --container modpack7z
imc pack MyMod --type bundle
```

Deploy built paks or an already packed mod file to multiple targets (local folder or
remote server):

```bash
imc deploy --compress 7z --with-path --name "Icarus server modpack - w<week>" \
  --readme --target "D:\icarus server mod paks" \
  --target "ftps://<user>:<pass>@upload.example.com/web/"

imc deploy "Icarus server modpack - w264.MODPACK7z" --verbatim --readme "<name>.md" \
  --target "ftps://<user>:<pass>@upload.example.com/web/"
```

Other useful commands:

- `imc data` - cached game data builds and their content weeks
- `imc week` - the current content update week (a bare number)
- `imc game updates` - installed versus available build for the game and the dedicated server
- `imc status` - offline repack/deploy verdict and engine fingerprint
- `imc setup ue4ss [latest|<version>]` - UE4SS core status/install/update (`--pin`, `--unpin`)
- `imc setup 7zip` - 7-Zip helper (tried first for 7z archives, with embedded wasm fallback)
- `imc setup autocomplete [<shell>|all] [--show]` - install or print shell completions
- `imc setup rclone [now]` - rclone upload helper info / download the pinned binary
- `imc setup wiki` - download the repository wiki for local AI help
- `imc setup nxm-handler` - opt-in `nxm://` link handler for NexusMods downloads
- `imc update` - list and install IMC releases
- `imc help` - AI help session; `imc --help [<command|--option>]` - the complete command
  reference (or just one entry)

## Automation and MCP

Most commands accept `--json` (or `-j`), and multi-item commands stream NDJSON records:

```powershell
$updates = ((.\imc mods update --json) -join "" | ConvertFrom-Json).summary.updates
if ($updates) { Write-Host "Mod updates available: $updates" }
else { Write-Host "Mod updates available: NONE" }
```

Start the MCP server to let an agent call the same commands as typed tools:

```bash
imc start mcp
```

See `APIENDPOINTS.README.md`, `AUTOMATION.README.md`, `EXAMPLES.README.md`,
`COMMANDS.README.md`, `JSONOUTPUT.README.md` and `FAQ.README.md` in the repository for
the full documentation.

## Third-party notices

IMC itself is MIT-licensed. It bundles third-party code (the `uasset-wasm` Rust backend,
`uasset-wasm2`/UAssetAPI, the embedded `zesven` 7z wasm backend, `rfc6902`, and the Bun
runtime) and contains code ported or derived from **IcarusModManager** by Crystal Ferrai
(Apache-2.0, Copyright 2025) - the `cfp` patch channel: `crystalferrai_parser.ts` and the
`uasset-wasm2` `ActorIntegrator`/`AssetCopy` C# integrators.

Copyright notices and the full license texts (MIT, BSD-3-Clause, Apache-2.0) are in
[THIRD-PARTY-NOTICES.md](https://github.com/BananaAcid/icarus-mod-cli/blob/main/THIRD-PARTY-NOTICES.md);
`LICENSE` and `THIRD-PARTY-NOTICES.md` are both included in the release archive.

## Links

- Repository and full README: https://github.com/BananaAcid/icarus-mod-cli
- Releases: https://github.com/BananaAcid/icarus-mod-cli/releases
- Open mod repo list (gist): https://gist.github.com/BananaAcid/5dc703c5cf73a41291bdcee400a8ca38
