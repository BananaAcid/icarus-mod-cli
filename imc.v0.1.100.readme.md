```
 _                                                    _            _ _
(_) ___ __ _ _ __ _   _ ___       _ __ ___   ___   __| |       ___| (_)
| |/ __/ _` | '__| | | / __|_____| '_ ` _ \ / _ \ / _` |_____ / __| | |
| | (_| (_| | |  | |_| \__ \_____| | | | | | (_) | (_| |_____| (__| | |
|_|\___\__,_|_|   \__,_|___/     |_| |_| |_|\___/ \__,_|      \___|_|_|

```

# Icarus Mod CLI (IMC) - v0.1.100

IMC is a terminal-only mod manager and repacker for the game Icarus (First Cohort).
It downloads, extracts and merges mods into one game-ready pak, and keeps them working
across the weekly content updates - on the local game and on dedicated servers.

IMC builds merged mods that are compatible with Jimk72's Icarus Mod Manager (IMM), but it
is command line only, scriptable and supports more mod formats than IMM does.


> [!IMPORTANT]
> During dev, code is not yet released and not all OS targets build (version < 1.0.0)
>
> **Preview build.** v0.1.100 is a pre-release. Everything listed in `imc --help` is expected
to work and repacking/merging is stable, but it is still beta software.

## Highlights

- terminal only, one single binary, no installer
- mods are re-merged against the current game data on every weekly update
- works for the local game and for dedicated servers
- JSON output on most commands, so weekly updates can be automated
- merges every content folder (IMM sometimes loses folders such as `UI` while merging)

## Supported mod types

- `.EXMOD` and `.EXMODZ`
- `.pak` files (including Vortex/NexusMods downloads)
- laanp `*_Script.txt` scripts (applied natively at merge time)
- CrystalFerrai patch mods (`.patch` + `mod.info`, natively - IMM does not)
- mixed mods (EXMOD + CrystalFerrai patches + pak inside one zip or EXMODZ)
- mod packs (a pak with several mods merged, plus its `.EXMOD`)
- mod bundles (a zip that contains several mods, handled as one input)
- IMM Merge Options (shipped as ordinary EXMODs, still IMM-compatible)

## What is new in v0.1.100

- several registry sources next to the Project Daedalus mods database:
  - Gist registry (open mod repo list, independent of any mod manager author)
  - local `registry.json` (for testing, or for a dedicated server)
  - CrystalFerrai readme registry
  - NexusMods registry (anonymous search/metadata; key-based download, since 0.1.120)
  - inbuilt IMM Merge Options registry
- four repository formats: ModInfo JSON, CrystalFerrai readme, ModInfo Repository
  (a `modinfo.json` that carries its own file and readme payloads - practical for local
  or network distribution), and the NexusMods GraphQL catalogue
- native download and merge of CrystalFerrai mods, including their `.patch` source mods
- stable, readable mod ids:
  `[id:]owner[/repo][/optional_dirs]/modfile[.ext][#branch][@version|@wN]`
  for example `Jimk72/Jimk_Cupboard_Signs` or `id:Jimk72/Jimk_Cupboard_Signs`
- search by field with `-f`/`--filter`: name, author, version, week, readmeURL, imageURL,
  description, files, filetype, id, registry/source, any; comma = OR, `/re/` = regular expression
- mod bundles are unpacked and merged as one input
- `imc update` lets the CLI update itself (release list, pre-releases, JSON)
- uasset patching through the CrystalFerrai channel

## Installation

1. Download `imc-windows-x64.zip` from the releases page and unzip it into a folder of
   your choice (the current preview release ships a Windows x64 build). The archive contains
   the executable, `LICENSE` and `THIRD-PARTY-NOTICES.md` - keep those two files with it.
2. Open a terminal in that folder.
3. Run `imc setup all` once. It creates the config, downloads the helper tools
   (repak, UnrealPak, 7-Zip) and prepares the game data cache.

`imc config` prints every setting together with its description. Your own overrides live
in `config.json` next to the binary; the packaged `package.json` only holds the defaults.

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
imc mods update
```

Other useful commands:

- `imc data` - cached game data builds and their content weeks
- `imc week` - the current content update week (a bare number)
- `imc game updates` - installed versus available build for the game and the dedicated server
- `imc update` - list and install IMC releases
- `imc --help` - the complete command reference

## Automation

Most commands accept `--json` (or `-j`):

```powershell
$updates = ((.\imc mods update --json) -join "" | ConvertFrom-Json).summary.updates
if ($updates) { Write-Host "Mod updates available: $updates" }
else { Write-Host "Mod updates available: NONE" }
```

## Notes

- Content weeks follow the Friday update cycle; `w1` is 2021-12-10.
- Mods are merged against the current game data. `imc setup data` refreshes the cache
  after a game update; the next pack does it automatically when the cache is stale.
- No installer is shipped - IMC is a single executable. Code signing is not provided.
- Planned, but not part of 0.1.100: converting pak-only mods into EXMOD or `.patch` mods,
  uasset merging, Steam Workshop registries, remote deploy targets.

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
