```
 _                                                    _            _ _
(_) ___ __ _ _ __ _   _ ___       _ __ ___   ___   __| |       ___| (_)
| |/ __/ _` | '__| | | / __|_____| '_ ` _ \ / _ \ / _` |_____ / __| | |
| | (_| (_| | |  | |_| \__ \_____| | | | | | (_) | (_| |_____| (__| | |
|_|\___\__,_|_|   \__,_|___/     |_| |_| |_|\___/ \__,_|      \___|_|_|

```

# Icarus Mod CLI (IMC) - v0.2.199

IMC is a terminal-only mod manager and repacker for the game Icarus (First Cohort).
It downloads, extracts and merges mods into one game-ready pak (or container), converts
whole-file mods into update-safe mods, and keeps them working across the weekly content
updates - on the local game and on dedicated servers.

IMC builds merged mods that are compatible with Jimk72's Icarus Mod Manager (IMM), but it
is command line only, scriptable and supports more mod formats than IMM does.


> [!IMPORTANT]
> **Pre-release.** v0.2.199 is a pre-release (version < 1.0.0). Everything listed in
> `imc --help` is expected to work and repacking/merging is stable, but it is still beta
> software. Windows x64 and Linux (x64 and arm64) binaries are published.

## Highlights

- terminal only, one single binary, no installer
- mods are re-merged against the current game data on every weekly update
- works for the local game and for dedicated servers
- JSON output on every command (`--json` / `-j`), so weekly updates can be automated
- merged mods are compatible with IMM
- MCP server (`imc start mcp`) so AI agents and scripts can drive IMC
- built-in self-update (`imc update`)

## Supported mod types

- `.EXMOD`, `.EXMODZ`, `.MODPACKZ`, `.patch.zip`, `.patch.7z` and `.7z` mod containers
- `.pak` files (including Vortex/NexusMods downloads)
- laanp `*_Script.txt` scripts (applied natively at merge time)
- CrystalFerrai patch mods (`.patch` + `mod.info`, natively - IMM does not)
- CrystalFerrai source mods and readme repositories
- mixed mods (EXMOD + CrystalFerrai patches + pak inside one zip or EXMODZ)
- mod packs (a pak with several mods merged, plus its `.EXMOD`)
- mod bundles (a zip that contains several mods, handled as one input)
- IMM Merge Options (shipped as ordinary EXMODs, still IMM-compatible)
- mods from your own local/network registry (`registry.json`)

## What is new since v0.2.191 (up to v0.2.199)

- **`imc://` URL operands** - `imc://https://host/file.zip` links and download-page
  buttons download the URL directly, and an OS-launched `imc://` console waits for a
  keypress before closing
- **compat week from archive names** - downloaded packs such as
  `Icarus server modpack - w262.7z` or `Name_w260_P.pak` declare their content week, and
  the deploy notice prints the week plus a mismatch caution
- **plain `http://` downloads** - the transport is no longer TLS-only
- **OpenCode / AI help setup** - `config.ai_agents` entries gain `detect` and display
  names; `imc setup opencode now [--force] [--latest]` installs a pinned (or latest
  stable) internal OpenCode with a local IMC config and DeepSeek preconfiguration; the
  info view reports availability, local state and versions and marks the install in use
- **setup download progress** - `setup opencode now`, `setup 7zip`, `setup repak` and
  `setup unrealpak` show the same live download line as `imc mods download`
- **internal OpenCode is self-contained** - it always runs `--standalone` on its local
  IMC config and never depends on a global OpenCode config; the AI help start prompt
  asks its question through the question tool

## What is new since v0.1.100 (up to v0.2.191)

- **`imc convert <mod>`** - convert whole-file (pak / baked data) mods into update-safe
  `.EXMOD` or CrystalFerrai `.patch` mods, with `--format auto|exmod|patch`, a trusted
  game-data base (`--depot`, `--manifest`, `--week`), diff policy (`--diff`), `--verify`
  and an `--edit` review pause
- **`imc pack <mod> ... --type <none|minimal|exmod|mixed|patch>`** - build a
  distributable container instead of a `.pak`; `--container
  <exmodz|zip|patchzip|modpackz|patch7z|modpack7z|7z>` picks the envelope (7z needs
  `imc setup 7zip`), `--with-data` ships the merged table dumps too
- **`imc deploy`** - upload/copy already-built `.pak` mods without repacking to local
  folders, `ftp(s)://`, `dav(s)://`, `ssh/scp/sftp://` or any Cyberduck (`duck`) scheme;
  `--compress 7z|zip`, `--withpath`, `--name`, `--readme`, multiple `--target`s
- **`imc status`** - offline "needs repack / needs deploy" verdict plus cached engine/pak
  fingerprint; `imc game updates` reports installed vs available client/server builds
- **`imc help` / `imc ai`** - AI help session with an optional question, `Icarus.log`
  diagnosis and a prompt catalog (`--prompts`)
- **MCP server** - `imc start mcp` (Streamable HTTP on `http://127.0.0.1:7331/mcp`) and
  `imc start mcp-stdio`, with typed tools, `imc_run` and the docs as resources
- **NexusMods registry (`nmr`)** - anonymous search/metadata, key-based downloads
  (`IMC_NEXUS_API_KEY` or `credentials.json`); `nexus://` and official `nxm://` links work
  as download operands
- **`imc://` protocol handler** - `imc setup imc-handler` registers click-to-download
  links (`imc://download/<mod>`); after a modpack download IMC can offer to deploy it
- **mod pins** - `imc mods pin` / `mods unpin` (with `--permanent`), plus `@release` /
  `@asset` download pins; `mods update` skips pinned mods
- **cooked assets** - `--merge-uassets` merges overlapping `.uasset`/`.uexp` as
  CrystalFerrai Actor deltas; engine/pak gate detects UE4/UE5 and the optional UE5
  re-baking backend is available in `--ue5` builds
- **merged-pack modes** - `--recoverable [false|minimal|exmod|patch|mixed]` and
  `--recover-data-only`; read-only recipe (`.modpack.json`) for rebuilding
- **mod identity** - generated `.EXMOD`/`mod.info` carries the effective `type`,
  owner-qualified `id` (`[id:]owner/name`, `--id`), and version build counter (`+n`)
- **better data and config handling** - on-demand game data (`use_data_directly`),
  stored depots (`setup data --week/--depot`), ordered `config.registries` sources,
  JSON config overlays (`-c/--config`), portable/offline setups
- **more filters and listings** - `-f` with globs and `registry:`, `repo:`, `modinfo:`
  fields, `-s/--simple`, colorized listing rows, structured colored pack/merge log
- **self-update** - `imc update` lists and installs published releases (including
  pre-releases)

## Installation

Windows:

1. Download `imc-windows-x64.zip` from the releases page and unzip it into a folder of
   your choice. The archive contains the executable (`imc-windows-x64.exe`), `LICENSE`,
   `THIRD-PARTY-NOTICES.md` and this readme - keep the license files with the executable.
2. Open a terminal in that folder.
3. Run `imc setup all` once. It creates the config, downloads the helper tools
   (repak, UnrealPak, 7-Zip) and prepares the game data cache. See `imc --help` for the
   individual `setup` steps.

Linux:

1. Download `imc-linux-x64.zip` (or `imc-linux-arm64.zip`) and unzip it into a folder of
   your choice. The archive contains the executable (`imc-linux-x64` /
   `imc-linux-arm64`), `LICENSE`, `THIRD-PARTY-NOTICES.md` and this readme.
2. Make it executable (`chmod +x imc-linux-x64`) and open a terminal in that folder.
3. Run `./imc-linux-x64 setup all` once to create the config, download the helper tools
   and prepare the game data cache.

`imc config` prints every setting together with its description. Your own overrides live
in `config.json` next to the binary (or in the user config store); the packaged
`package.json` only holds the defaults.

## Usage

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
imc mods download Jimk72/Teleporter
imc mods update all
```

Convert a whole-file mod and build a distributable container:

```bash
imc convert MyPakMod
imc pack MyMod --type exmod
imc pack MyMod OtherMod --type mixed --container modpack7z
```

Deploy a built pak to multiple targets (local folder or remote server):

```bash
imc deploy --compress 7z --withpath --name "Icarus server modpack - w<week>" \
  --readme --target "D:\icarus server mod paks" \
  --target "ftps://<user>:<pass>@upload.example.com/web/"
```

Other useful commands:

- `imc data` - cached game data builds and their content weeks
- `imc week` - the current content update week (a bare number)
- `imc game updates` - installed versus available build for the game and the dedicated server
- `imc status` - offline repack/deploy verdict and engine fingerprint
- `imc update` - list and install IMC releases
- `imc help` - AI help session; `imc --help` - the complete command reference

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
`COMMANDS.README.md` and `FAQ.README.md` in the repository for the full documentation.

## Notes

- Content weeks follow the Friday update cycle; `w1` is 2021-12-10.
- Mods are merged against the current game data. `imc setup data` refreshes the cache
  after a game update; the next pack does it automatically when the cache is stale.
- 7z containers and 7z compression need a 7-Zip binary (`imc setup 7zip`); IMC never
  silently falls back to zip for an explicit 7z request.
- No installer is shipped - IMC is a single executable. Code signing is not provided.
- The default Windows binary is built for the game's current UE4.27 build; the UE5
  cooked-asset backend is opt-in at build time (`--ue5`). macOS is not planned.
- Planned, but not part of 0.2.199: UE4SS / UE5SS mod support, a TUI/WebUI, and other
  engine-wide mod features.

## Third-party notices

IMC itself is MIT-licensed. It bundles third-party code (the `uasset-wasm` Rust backend,
`uasset-wasm2`/UAssetAPI, `rfc6902`, and the Bun runtime) and contains code ported or
derived from **IcarusModManager** by Crystal Ferrai (Apache-2.0, Copyright 2025) - the
`cfp` patch channel: `app/crystalferrai_parser.ts` and the `uasset-wasm2`
`ActorIntegrator`/`AssetCopy` C# integrators.

Copyright notices and the full license texts (MIT, BSD-3-Clause, Apache-2.0) are in
[THIRD-PARTY-NOTICES.md](https://github.com/BananaAcid/icarus-mod-cli/blob/main/THIRD-PARTY-NOTICES.md);
`LICENSE` and `THIRD-PARTY-NOTICES.md` are both included in the release archive.

## Links

- Repository and full README: https://github.com/BananaAcid/icarus-mod-cli
- Releases: https://github.com/BananaAcid/icarus-mod-cli/releases
- Open mod repo list (gist): https://gist.github.com/BananaAcid/5dc703c5cf73a41291bdcee400a8ca38
