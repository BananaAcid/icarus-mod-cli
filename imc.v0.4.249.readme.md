```
 _                                                    _            _ _
(_) ___ __ _ _ __ _   _ ___       _ __ ___   ___   __| |       ___| (_)
| |/ __/ _` | '__| | | / __|_____| '_ ` _ \ / _ \ / _` |_____ / __| | |
| | (_| (_| | |  | |_| \__ \_____| | | | | | (_) | (_| |_____| (__| | |
|_|\___\__,_|_|   \__,_|___/     |_| |_| |_|\___/ \__,_|      \___|_|_|

```

# Icarus Mod CLI (IMC) - v0.4.249

IMC is a terminal-only mod manager and repacker for the game Icarus (First Cohort).
It downloads, extracts and merges mods into one game-ready pak (or container), converts
whole-file mods into update-safe mods, and keeps them working across the weekly content
updates - on the local game and on dedicated servers.

IMC builds merged mods that are compatible with Jimk72's Icarus Mod Manager (IMM), but it
is command line only, scriptable and supports more mod formats than IMM does.


> [!IMPORTANT]
> **Pre-release.** v0.4.249 is a pre-release (version < 1.0.0). Everything listed in
> `imc --help` is expected to work and repacking/merging is stable, but it is still beta
> software. Windows x64 and Linux (x64 and arm64) binaries are published.

## Highlights

- **desktop modpack install** - `imc setup imc-handler` registers `imc://` links; clicking a
  modpack link downloads, repacks and deploys it straight into the game or dedicated server
  (`.MODPAK7z`/`.MODPAKZ` links deploy directly), and Windows/Linux first-run
  `imc-<os>_setup.zip` archives set IMC up with one bare start
- **`MODPACKZ` is now 7z** - one canonical rebuildable modpack container; `.MODPAK7z` (7z)
  and `.MODPAKZ` (zip) are the small handler-deployable archives (`.pak` + `ue4ss/` +
  readme)
- **deploy presets** - `imc deploy --preset pak|7z|zip|pak7z|pakz|exmodz`; every compressed
  deploy archive carries a basic `IMC_Merged_Mod.EXMOD`, and `--preset exmodz` builds a zip
  `.EXMODZ`
- terminal only, one single binary; weekly re-merge, local and dedicated servers, `--json`
  on every command, MCP server (`imc start mcp`), shell completions and self-update

## Supported mod types

- `.EXMOD`, `.EXMODZ`, `.MODPACKZ` (7z), `.MODPAK7z`, `.MODPAKZ`, `.patch.zip`,
  `.patch.7z` and `.7z` mod containers
- `.pak` files (including Vortex/NexusMods downloads)
- UE4SS mods (Lua/C++ component folders, carried through pack, extract, repack and deploy)
- laanp `*_Script.txt` scripts (applied natively at merge time)
- CrystalFerrai patch mods (`.patch` + `mod.info`, natively - IMM does not)
- CrystalFerrai source mods and readme repositories
- mixed mods (EXMOD + CrystalFerrai patches + UE4SS + pak inside one zip or EXMODZ)
- mod packs (a `.MODPACKZ` with several mods merged, plus its `.EXMOD`)
- mod bundles (a zip that contains several mods, handled as one input)
- Starlink-compatible mod bundles (`imc pack ... --type bundle`, `.bundle.zip`)
- IMM Merge Options (shipped as ordinary EXMODs, still IMM-compatible)
- mods from your own local/network registry (`registry.json`)

## What is new since v0.3.247 (up to v0.4.249)

- **imc-handler rework** - desktop `imc://` links for modpacks: a link containing
  `modpack` (or ending in `?modpack`/`#modpack`) downloads, repacks and deploys a
  `.MODPACKZ` straight into the game or dedicated server (or offers Game/Server/Download
  when both exist); `.MODPAK7z`/`.MODPAKZ` links (or `?modpak`/`#modpak`) deploy directly
- **`MODPACKZ` is now always 7z** - `.MODPACKZ` is the one rebuildable modpack container
  (`.MODPACK7z` was removed); `.MODPAK7z` (7z) and `.MODPAKZ` (zip) are the small
  handler-deployable archives (`.pak` + `ue4ss/` when needed + readme) that can also be
  extracted straight into the game folders; legacy zip `.MODPACKZ` files still unpack by
  magic bytes and follow the same repack route
- **deploy presets** - `imc deploy --preset pak|7z|zip|pak7z|pakz|exmodz`: `pak7z`/`pakz`
  build the handler archives (they ignore `--with-path`), `exmodz` builds a zip `.EXMODZ`
  and keeps `--with-path`; an explicit `--compress` overrides only the format
- **basic `.EXMOD` in deploy archives** - every compressed `imc deploy` archive carries
  `IMC_Merged_Mod.EXMOD` (`--name` overrides the identity; author/version/week come from
  the sidecar when present), flat at the archive root except `exmodz` with `--with-path`
- **polish and fixes** - more output uses the `[<Tag>]` markers, MODPACKZ fixes and more
  testing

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
run `imc.exe` once with no arguments (or double-click it). The bundled `DO_SETUP` marker
runs the same first start as above, plus `setup autocomplete` and `setup 7zip`. Delete
`DO_SETUP` afterwards if you want bare `imc` to show usage.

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

Optionally install shell completions for your shell, the cached rclone upload helper and
the `imc://` desktop link handler:

```bash
imc setup autocomplete
imc setup rclone now
imc setup imc-handler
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
imc pack MyMod OtherMod --type mixed
imc pack MyMod --type bundle
```

Deploy built paks or an already packed mod file to multiple targets (local folder or
remote server):

```bash
imc deploy --preset exmodz --with-path --name "Icarus server modpack - w<week>" \
  --readme --target "D:\icarus server mod paks" \
  --target "ftps://<user>:<pass>@upload.example.com/web/"

imc deploy "Icarus server modpack - w<week>.MODPACKZ" --verbatim --readme "<name>.md" \
  --target "ftps://<user>:<pass>@upload.example.com/web/"

imc deploy --preset pak7z --target "D:\icarus server mod paks"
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
- `imc setup imc-handler` - register the `imc://` link handler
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
