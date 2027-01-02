<table><tr><td>
<img width="300" height="300" alt="icon" src="https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/refs/heads/main/ref/icon-856.png" />
</td><td>
 
```
 _                                                    _            _ _
(_) ___ __ _ _ __ _   _ ___       _ __ ___   ___   __| |       ___| (_)
| |/ __/ _` | '__| | | / __|_____| '_ ` _ \ / _ \ / _` |_____ / __| | |
| | (_| (_| | |  | |_| \__ \_____| | | | | | (_) | (_| |_____| (__| | |
|_|\___\__,_|_|   \__,_|___/     |_| |_| |_|\___/ \__,_|      \___|_|_|

```
</td></tr></table>

# icarus-mod-cli

An Icarus Mod Manger *(IMC)* commandline tool to manage and repack mods (for weekly updates, desktop and server).

It creates merged mods compatible to [Jimk72/Icarus-Mod-Manager](https://github.com/Jimk72/Icarus_Software) *(IMM)*, but with a few bells and whistles
- it is terminal only (commandline)
- can be used with dedicated servers
- Uasset merging and UAsset re-baking (to support UE version changes, like UE4 mods to UE5)
- most methods can optionally return json - for automation / update scripts (for automated updating of game and servers)
- MCP server included to have AI automate mod packing / this API HTTP Rest Server can also be used by scripts directly
- Mod debugging and fixing using your installed AI harness (or lat IMC install OpenCode locally; comes with free AI)
- **supported mod types:** (this means more mods then IMM)
  - **.EXMOD/.EXMODZ**
  - **.PAK** files
  - **Laanp Script** (natively, IMM does not)
  - **CrystalFerrai patch** (natively, IMM does not)
  - **UE4SS mod** containing mods (natively, IMM does not)
  - **Mixed Mods** (**.MODPACKZ** -> .EXMOD + CrystalFerrai patch files + UE4SS + pak within one zip/EXMODZ) (IMM does not)
  - **Mod Pack** (.PAK with multiple mods merged and .exmod, like IMM Merged Mod)
  - **Mod Bundles** (zip with multiple packed mods) as one mod (natively, IMM does not)
  - **MergeOptions** (IMM's specific options that patch into the final merged mods, just handled as extra mods but compatible with IMM's exmods in PAKs)
- NexusMods downloaded Icarus mods are supported as well (these are default pak files), just move them to IMC's download folder then remove them from the game
- merges all content like folders (IMM looses some folders on merging sometimes, like UI folders)
- supports downloading and searching for mods from the same repos as IMM
- additionally supports an open mod author repo listing, Independent of any mod manager author [Gist Registry: Icarus Mod Repo List](https://gist.github.com/BananaAcid/5dc703c5cf73a41291bdcee400a8ca38)
- hopefully intuitive to use
- supports Win10+/Server 2019+, Linux
  - MacOS not planned. It is technically possible, but gatekeeper is a hassle and way larger binary.
- single binary
- uses Rust libraries

> [!IMPORTANT]
> During dev, code is not yet released and not all features are stable (version < 1.0.0)
>
> Building mods and merging is stable -> windows binary is tested regularly and is available.
> Supporting all mods IMM does and from the same repos IMM does as well.

<details>
<summary>0.1.60 - <b>support for .EXMOD/.EXMODZ and Laanp Script natively, mod download from Project Daedalus Mods Database</b></summary>
 
- support for .EXMOD/.EXMODZ, and Laanp Script natively
- merges all content like folders (like UI folders)
- search and download from Project Daedalus Mods Database
- open mod author repo listing, Independent of any mod manager author [Gist Registry: Icarus Mod Repo List](https://gist.github.com/BananaAcid/5dc703c5cf73a41291bdcee400a8ca38)
</details>


<details>
<summary>0.1.100 - <b>Multiple registries, better mod search, and a lot more</b></summary>

- support for other kind of registries (next to the default Project Daedalus Mods Database):
  - `Gist Registry: Icarus Mod Repo List` (https://gist.github.com/BananaAcid/5dc703c5cf73a41291bdcee400a8ca38)
  - `Local Registry File` (user can create a `registry.json` for testing or for the dedicated server)
  - `CrystalFerrai Readme Registry` (https://github.com/CrystalFerrai/IcarusMods/blob/main/Release/readme.md) (IMM does currently not list such mods)
  - `IMM MergeOptions Registry` (inbuild, reflects IMM's merge options as exmods)
  - Repository format types:
    - ModInfo JSON (Project Daedalus modinfo.json)
    - CrystalFerrai Readme (specially formated readme with links to the patch mod files (h2 + readmecontent + link) )
    - ModInfo Repository (based on ModInfo but can optionally contain the files as payload (next to .files is .filesData with same keys as files + extra .readme) - perfect for local/network distribution, when added to local repositories.json)
- native support for downloading and merging CrystalFerrai-IcarusModManager mods (merging of manually downloaded mods was already available)
- native support for CrystalFerrai-IcarusModManager SOURCE mods (.patch files) merging (IMM does not do this).
- reliable mod names (like `Jimk72/Jimk_Cupboard_Signs` or explicitly `id:Jimk72/Jimk_Cupboard_Signs`)
  - `[id:]<repouser>[/<reponame>][/<optional_other_dirs>]/<modfilename>[<ext>][#<branch>][@<version>|@w<weeknum>]`
- search prefixes:
  - `id:`, `any:` (alias `*:`),
  - `name:`, `author:`, `version:`, `compatibility:` (alias `week:`), `imageURL:`, `readmeURL:`, `description:`
  - `files:` (to match a filename), `filetype:` (to match the file key)
  - combining: with comma like -> `name,readme:`
- zipped mod bundles (zip with multiple mods) can be handles as one mod.
- support for referring to mods by `repo/modname`
- converting `static/baked` mods (those with only a PAK) into CrystalFerrai Mods or EXOD (to make them independend of the game data)
- inbuild IMC update
- uasset patching
</details>

<details>
<summary>0.2.191 - <b>UAsset merging + re-baking, NexusMods, Multiple deploy targets, MCP server, use your tool for Mod analysis using AI</b></summary>
 
- 🗹 `--edit` prompt update to include steam depot access info for deeper debugging
- 🗹 Convert paks (data json) to EXMOD, with optional depot download for correct data diffing
- 🗹 UAsset merging
- 🗹 UAsset re-baking - with UE engine check for games uasset (only relevant if Icarus changes UE Engine)
- 🗹 --json for all commands (except setup commands)
- 🗹 Example scripts for weekly updating and repacking
- 🗹 Command documentation (detailed)
- 🗹 NexusMods as registry (requires access token/login - at least free user login)
- 🗹 Multiple deploy targets, local and remote (ftp/ssh/dav)
- 🗹 MCP server for IMC (http stream, stdio)
- 🗹 Mod analysis using AI (AI debugging is available while merging with `--edit` and be with `imc help`)
- 🗹 mod pinning (prevent update of a pinned mod)
- 🗹 UE5 uasset patching (basics) / mod packing
- 🗹 Log analysis using AI (dedicated prompt with `imc help`)
</details>

<details>
<summary>0.2.199 - <b>linux version, download progress, internal OpenCode install</b></summary>
 
- 🗹 imc:// URL operands, supporting different styles (required due to chromium modifying the uris)
- 🗹 rework terminal output for imc handler
- 🗹 linux version
- 🗹 setup commands get download progress
- 🗹 internal OpenCode installation (`imc setup opencode now`)
</details>


<details>
<summary>0.2.231 - <b>UE4SS, NexusMods auth, --json output</b></summary>
 
- 🗹 **UE4SS** (for UE4 + UE5) support and UE4SS mods support
- 🗹 mod search with image output
- 🗹 wiki download for faster local AI help
- 🗹 Icarus Starlink Mod Manager compatible mod packing / mod installation (repacking == merging -> mod bundles)
- 🗹 NexusMods description to markdown
- 🗹 NexusMods non-premium: easier download
    - 🗹 opens browser window to click download button (required by NexusMods TOS)
    - 🗹 NexusMods id's can have `@file:*searchword*` for mods with multiple downloadable files to be able to update
    - 🗹 possible to register IMC for `nxm://` links (NexusMods protocol) to generally catch downloads from NexusMods
        - 🗹 non-Icarus nxm:// links will be forwarded to the original nxm handler holder
- 🗹 --json for all setup commands
- 🗹 **extensively** reworked `--json` surface: mostly same json shapes, and errors should not exit abruptly but finish the json output
- 🗹 documented commands `--json` example output in [JSONOUTPUT.README.md](JSONOUTPUT.README.md)
- 🗹 optinal detailed deployment readme containing all mods readmes
</details>

<details>
<summary>0.3.242 - <b>UE4SS packing with mods, UE4SS deployable locally and to remote targets, better --help</b></summary>

- 🗹 UE4SS containing mods -> packing and deploying (compatibility to Starlink at least)
     - 🗹 UE4SS folder structure in packed mods finalized
     - 🗹 UE4SS installation on demand
     - 🗹 UE4SS version handling & updating
- 🗹 pack --preset for to not need to select --type and --container
     - `jkimm|cfimm|slimm|imcmm` (aliases `exmod`, `patch`, `bundle`, `modpack`)
          - JimiK Icarus Mod Manager, CrystalFerrai Icarus Mod Manager, StarLink Mod Manager, Icarus-Mod-Cli Mod Manager
- 🗹 --help output cleanup / part 2
- 🗹 --help output cleanup / part 3 (restructure/unify display of defaults and enums)
- 🗹 --help supports showing only help for specific part: `imc --help [<command|--option>]` to just spit out the usage and options line from help (or multiline) regarding the command
- 🗹 Cleanup Backlog / duplicate code removals
- 🗹 integrated 7zip variant, for several times faster packing speed, use `imc setup 7zip`
- 🗹 auto complete shell scripts installation (completes commands, subcommands, fixed values, --options)
- 🗹 deploy logic got super slow - needs to be fixed
- 🗹 added support for rclone, a way faster substitute for cyberduck cli (and less install problems on windows)
</details>

<details>
<summary>0.3.247 TESTING - <b>better linux support, config search and set</b></summary>

- 🗹 more bugfixes
- 🗹 more output should be using `[<identifier>] [...]` markers - better for automation script logs
- 🗹 Linux: tries detecting Icarus in default wine prefixes: steam/proton installation, Lutris, Bottles, Heroic Games Launcher, UMU launcher
- 🗹 desktop start to trigger `imc setup all` ... for desktop users
- 🗹 `imc config "search term"` with glob support to find config keys/values
- 🗹 `imc config set` and `reset` to set and clear a config key directly
- 🗹 slow nexus mods search (replace live search with cache)
</details>

▼ 0.4.249 TESTING - <b>all about imc-handler</b> <i>(desktop user clicking a link to install a modpack directly into the game)</i>
- 🗹 MODAPACKZ and MODPACK7z package format and imc-handler deployment reworking
     - imc://....MODPACK.... (filename/uri containing string modpack) as well as appending ?modpack triggers deployment, as well as #modpack (if the uri filename does not contain modpack as string).
     - and ?modpak and #modpak (in case the filename does not end in .MODPAKZ)
     - there is no more MODPACK7z -> MODPACKZ is always 7zip
     - MODPAKZ and MODPAK7z will be the pak file + ue4ss/ and readme -> user can just extract it to the correct folders
     - MODPACKZ is now correctly run through the repacking and deployment proccess (MODPA_K is pre-merged pak, MODPA_C_K is the mods mixed and ready for merging)
- 🗹 MODAPACKZ bugfixes
- 🗹 more output should be using `[<identifier>] [...]` markers - better for automation script logs
- 🗹 more testing

▼ >0.4.249 *WiP*
<br>Highlight: ... getting close to a stable release
- ☐ more bugfixes
- ☐ more testing

▼ **future options**
- ☐ a TUI - full mod manager UI
- ☐ (maybe) Update + check by specific --target (for modpack urls)
- ☐ more output should be using `[<identifier>] [...]` markers - better for automation script logs
- ☐ more bugfixes
- ☐ more output changes
- ☐ Maybe a WebUI + App window
- ...

## Installation

Get a release binary from the [releases page](https://github.com/BananaAcid/icarus-mod-cli/releases)
(current releases are pre-releases; the installer picks the newest published release).
Supported platforms: Windows x64, Linux x64, Linux arm64. macOS is not supported.

### Install script (one-liners)

The installer asks where to install:

1. **App folder (recommended)** - `%LOCALAPPDATA%\Programs\icarus-mod-cli` on Windows (added to your user `PATH`) or `~/.local/bin` on Linux
2. **Current folder**
3. **Custom path**

It downloads the platform asset, verifies its SHA-256, installs `imc.exe` / `imc` (plus `LICENSE` and `THIRD-PARTY-NOTICES.md`), and prints the installed version.

**Windows (PowerShell 5.1+ / 7+)**
```powershell
irm https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/main/install.ps1 | iex
```

**Windows (cmd, uses built-in curl)**
```bat
curl -fsSL https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/main/install.cmd | cmd
```

**Linux (bash)**
```bash
curl -fsSL https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/main/install.sh | bash
```

Options (specific version / install folder):
```powershell
# Windows PowerShell: -Version 0.2.199, -InstallDir C:\Tools\imc, -Stable
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/main/install.ps1))) -Version 0.2.199 -InstallDir C:\Tools\imc
```
```bash
# Linux: --version 0.2.199, --dir ~/.local/bin, --stable
curl -fsSL https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/main/install.sh | bash -s -- --version 0.2.199 --dir ~/.local/bin
```
`-Stable` / `--stable` installs the newest stable release; the default is the newest published release, pre-releases included.

After installing, open a new terminal and run `imc setup all` once (creates the config, downloads helper tools and prepares the game data cache). Update later with `imc update latest --pre-release`, or re-run the installer.

### Manual installation

1. Download the asset for your platform from the [newest release](https://github.com/BananaAcid/icarus-mod-cli/releases): `imc-windows-x64.zip` (Windows x64), `imc-linux-x64.zip` (Linux x64) or `imc-linux-arm64.zip` (Linux arm64).
2. Unzip it and put the executable somewhere on your `PATH` (`imc.exe` on Windows; on Linux rename `imc-linux-x64` / `imc-linux-arm64` to `imc` and `chmod +x imc`). Keep `LICENSE` and `THIRD-PARTY-NOTICES.md` with it.
3. Open a terminal and run `imc setup all` ... it will unpack needed files, create a config, download dependencies. See the help below.

## Third-party notices

IMC bundles third-party code. Copyright notices and license texts are in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md); `LICENSE` and `THIRD-PARTY-NOTICES.md` are both included in every release archive.

## Usage example

### Merge 2 mods and deploy the modpack to the game's/server's mod dir

```ps1
imc TrueProgression_LevelCap313 laanp-RealLevels --deploy
```
*Note:* IMM would have problems merging, with IMC it just works (EXMOD + Laanp script).

### Repack and deploy

```ps1
# update mods
imc mods update all

# create modpack from mod name and mod id, could use `--deploy` to not need `imc deploy`
imc "modname1" repouser/mod2

# deploy last repacked modpack to game (like repacking with `--deploy`)
imc deploy

# deploy latest repacked modpack as 7zip and readme to some folder AND server AND network share ("\\<pcname>\<share>" -> smb://<pcname>/<share>)
imc deploy --compress 7z --withpath \
  --name "Icarus server modpack - w<week>" --readme  \
  --target "D:\icarus server mod paks" \
  --target "ftps://<user>:<pass>@upload.example.com/web/" \
  --target "smb://<user>:<pass>@networkstorage/projects/icarusmods/archive"
```

### Want help (imc commands, mods debugging, anyhting)

```powershell
imc setup opencode now    # if no ai harness is installed/available, this installs one locally to IMC with free ai use (generous free tokens each day/model)

imc help
```
then press `e` and select `1`

### Config file

Config file locations see `imc --help` (specific section `Config file:`) 

For config keys see `imc config`

... or ask he AI to help you set up a config to your liking `imc help "help me setup the imc config"`

### Automation: Example check updates and handle result (Powershell)

```powershell
$amount = ((.\imc mods update --json) -join "" | ConvertFrom-Json).summary.updates
if ($amount) {
  Write-Host "Mod Updates available: $amount" 
}
else {
  Write-Host "Mod Updates available: NONE" 
}
```

For more automation logic / examples see [AUTOMATION.README.md](AUTOMATION.README.md)

### NexusMods link file selectors

Append one trailing selector to a Nexus link operand (`nexus://` marker or short `nxm://` link) to
pick the file directly. Quote the link in the shell. `--nexusmods-allow-open` (`-n`) only opens the
browser when the API refuses a free-account download, and it then expects you to click the selected
file. A selector cannot be combined with a full `nxm://.../files/<fid>` link that already names a
file; a link with no selector on a multi-file mod opens the Files tab so you can click any file.

| example link | selector | effect |
| --- | --- | --- |
| `nexus://icarus/294` | no exact file | Listing the available files to for the user to select. |
| `nexus://icarus/294@file:1987` | exact file id | Downloads Nexus file **1987** of mod 294 (archived/old rows allowed; an unknown id errors listing the available files). |
| `nexus://icarus/294@file:*standalone*` | filename glob | Picks the **first current** file (`category` not `ARCHIVED`/`OLD_VERSION`) whose name matches `*standalone*` (case-insensitive `*` glob, API order; first match wins; no match errors listing the current files). |
| `nexus://icarus/338@type:zip` | unique type/extension | Picks the **unique current** file whose extension/type is `zip` (exact, case-insensitive; two current `zip` files are an ambiguity error naming both; none errors listing what is available; never a GitHub release asset). |

```powershell
# free account: -n opens the browser for the click; API/premium downloads use the same selector directly
imc mods download "nexus://icarus/294@file:1987" --nexusmods-allow-open   # exact Nexus file id 1987
imc mods download "nexus://icarus/294@file:*standalone*" -n               # first current name match, containing standalone
imc mods download "nexus://icarus/294@file:*1.2.0" -n                     # first current name match, name ending in 1.2.0
imc mods download "nexus://icarus/338@type:zip" -n                        # unique extension/type
imc mods update "nexus://icarus/338@file:*manager*" -n                    # same selectors on online update
```

### other ...

```ps1
imc mods "teleport"
```
```
Searching plugins for: teleport
Jimk Multi Teleport | by Jimk72 | v1.1 | week All | file: https://github.com/Jimk72/Icarus_Mods/raw/main/Jimk_MultiTeleport.EXMODZ | modinfo: https://raw.githubusercontent.com/Jimk72/Icarus_Mods/refs/heads/main/modinfo.json | repo: https://github.com/Jimk72/Icarus_Mods
Teleporter | by Jimk72 | v3.0 | week All | file: https://github.com/Jimk72/Icarus_Mods/raw/main/Jimk_Teleporter.EXMODZ | modinfo: https://raw.githubusercontent.com/Jimk72/Icarus_Mods/refs/heads/main/modinfo.json | repo: https://github.com/Jimk72/Icarus_Mods
laanp-MapTeleport | by laanp | v1.0 | week w259 | file: https://github.com/laanp/Icarus_Mods_Separated/releases/download/v1_w259/laanp-MapTeleport_v1_w259_P.pak | modinfo: https://raw.githubusercontent.com/laanp/Icarus_Mods_Separated/refs/heads/main/modinfo.json | repo: https://github.com/laanp/Icarus_Mods_Separated
laanp-WaypointTeleport | by laanp | v1.0 | week w259 | file: https://github.com/laanp/Icarus_Mods_Separated/releases/download/v1_w259/laanp-WaypointTeleport_v1_w259_P.pak | modinfo: https://raw.githubusercontent.com/laanp/Icarus_Mods_Separated/refs/heads/main/modinfo.json | repo: https://github.com/laanp/Icarus_Mods_Separated
```

```ps1
imc mods "teleport" --json
```
```
{"search": "teleport", "mods": [
{"name":"Jimk Multi Teleport","author":"Jimk72","version":"1.1","week":"All","file":"https://github.com/Jimk72/Icarus_Mods/raw/main/Jimk_MultiTeleport.EXMODZ","modinfo":"https://raw.githubusercontent.com/Jimk72/Icarus_Mods/refs/heads/main/modinfo.json","repo":"https://github.com/Jimk72/Icarus_Mods"},
{"name":"Teleporter","author":"Jimk72","version":"3.0","week":"All","file":"https://github.com/Jimk72/Icarus_Mods/raw/main/Jimk_Teleporter.EXMODZ","modinfo":"https://raw.githubusercontent.com/Jimk72/Icarus_Mods/refs/heads/main/modinfo.json","repo":"https://github.com/Jimk72/Icarus_Mods"},
{"name":"laanp-MapTeleport","author":"laanp","version":"1.0","week":"w259","file":"https://github.com/laanp/Icarus_Mods_Separated/releases/download/v1_w259/laanp-MapTeleport_v1_w259_P.pak","modinfo":"https://raw.githubusercontent.com/laanp/Icarus_Mods_Separated/refs/heads/main/modinfo.json","repo":"https://github.com/laanp/Icarus_Mods_Separated"},
{"name":"laanp-WaypointTeleport","author":"laanp","version":"1.0","week":"w259","file":"https://github.com/laanp/Icarus_Mods_Separated/releases/download/v1_w259/laanp-WaypointTeleport_v1_w259_P.pak","modinfo":"https://raw.githubusercontent.com/laanp/Icarus_Mods_Separated/refs/heads/main/modinfo.json","repo":"https://github.com/laanp/Icarus_Mods_Separated"}
], "total": 4}
```


## current (messy) help

`imc --help`
```
 _                                                    _            _ _ 
(_) ___ __ _ _ __ _   _ ___       _ __ ___   ___   __| |       ___| (_)
| |/ __/ _` | '__| | | / __|_____| '_ ` _ \ / _ \ / _` |_____ / __| | |
| | (_| (_| | |  | |_| \__ \_____| | | | | | (_) | (_| |_____| (__| | |
|_|\___\__,_|_|   \__,_|___/     |_| |_| |_|\___/ \__,_|      \___|_|_| v0.4.249

Complete CLI replicating IcarusModManager PAK repack: reads .EXMOD, Laanp Script and CrystalFerrai Patch, applies JSON changes to data/, builds a mod's /Icarus/Content/Data/, creates a .pak from a single mod or a mod pack with multiple mods

Author: Nabil Redmann (BananaAcid) - https://github.com/BananaAcid/icarus-mod-cli


Usage:
  imc <mod> ... [--out <dir|pak>] [--deploy] [--filter <f> ...] [--id <id>]                          repack mod(s) into a <mod>_P.pak (single) or IMC_Merged_Mod_P.pak (merged; --out <file>.pak)
                [--modlist <file>]                                                                   ... or add mod inputs from a file/stdin (repeatable, combines with <mod>)
                [--week [<n>]] [--data <dir>]                                                        ... optionally set the week or use a cached data set instead of the latest (game)
                [--force] [--force-uassets] [--force-reorder] [--merge-uassets]                      ... optionally force/merge overlapping cooked assets, or reorder for EXMOD dependencies (only for merged)
                [--recoverable [false|minimal|exmod|patch|mixed]] [--recover-data-only]              ... optionally choose the merged-pack output mode (auto/none/minimal/exmod/patch/mixed) or replay only its EXMOD rows
                [--edit [<id>] [--editid <setid>]] [--nexusmods-allow-open] [--json]                 ... optionally edit mod(s) before repack; --nexusmods-allow-open allows a visible browser for a free-account NexusMods download

  imc setup 7zip [--json]                                                                            download 7-Zip (tried first for 7z archives in archive_backend="wasm"; required for archive_backend="native"; embedded 7z wasm is the fallback)
  imc setup repak [--check] [--force] [--json]                                                       download repak (default pak tool); --check reports the installed version vs the pin, --force re-downloads
  imc setup unrealpak [--json]                                                                       download UnrealPak (fallback; primary when config -> pak_tool="unrealpak")
  imc setup uassetapi [--json]                                                                       show the cooked-asset backend this build has (UE5 assets require a --ue5 build)
  imc setup data [--week [<n>]] [--depot <num|dir>] [--force] [--json]                               prepare the game data cache (a current full dump is reused, otherwise the full dump is extracted; --week/--depot unpack a stored depot's)
  imc setup specs [--json]                                                                           write the EXMOD file specification to the temp dir (referenced by the --edit prompt)
  imc setup registry.json [--json]                                                                   write a demo local registry file (registry.json) next to the config (read by the Local Registry File source)
  imc setup repos [--json]                                                                           update repo sources
  imc setup mods [--json]                                                                            reset the modinfo cache and refetch all modinfo files from all repos
  imc setup migrate [--json]                                                                         copy icarus mod manager's Extracted_Mods/TempDownload into local dirs and add missing .modinfo.json
  imc setup mergeoptions [--data <dir>] [--json]                                                     build IMM merge options as ordinary EXMOD mods (single-file repo document + local-registry registration)
  imc setup ue4ss [latest|<version>] [--pin|--unpin] [--force] [--uninstall] [--json]                status + install help; latest/<version> installs/repairs, --pin/--unpin set/clear the version pin, --force replaces, --uninstall removes
  imc setup imc-handler [--unregister] [--dry-run] [--json]                                          register the imc:// protocol handler for the current user (--unregister removes it; --dry-run prints the plan)
  imc setup nxm-handler ["<token>"] [--unregister] [--dry-run] [--json]                              register the nxm:// protocol handler (NexusMods "Mod manager download" links
  imc setup opencode [now] [--force] [--latest] [--json]                                             print OpenCode info/instructions; "now" installs an internal copy (--force re-downloads; --latest gets the latest release)
  imc setup rclone [now] [--json]                                                                    print rclone install/setup info (recommended deploy upload helper: faster then duckcli or curl); "now" downloads the pinned binary into <rclone_dir> for imc deploy
  imc setup duckcli [--json]                                                                         print Cyberduck CLI (duck) install/setup instructions (never installs; optional deploy upload fallback helper)
  imc setup wiki [--force] [--json]                                                                  download the repo wiki into <app_temp_dir>/wiki for local help docs (--force refreshes; info-only inside setup all)
  imc setup autocomplete [<shell>|all] [--show] [--json]                                             install shell completions for imc (bash|zsh|fish|pwsh|powershell|all; default: this shell); --show prints one script to stdout (info-only inside setup all)
  imc setup all [--force] [--json]                                                                   run all setup steps in dependency order, not triggered by setup all: the unselected pak tool (unrealpak, or repak when pak_tool="unrealpak")

  imc --help ["<cmd|--opt>"]                                                                         print the CLI help; with command or --option only that entry block from this help
  imc help ["<question>"] [--no-wait] [--editid <setid>] [--prompts] [--json]                        (alias: imc ai) AI help session: To answer questions to help with IMC commands, or mods, or diagnose Icarus.log and more;
                                                                                                     ... shows prompt and pause (e for AI interface); --json implies --no-wait; --prompts for prompt catalog
  imc start [mcp|mcp-stdio] [--host <ip>] [--port <n>]                                               start MCP services (bare = all defaults: mcp; mcp = Streamable HTTP on /mcp; mcp-stdio = stdio transport); --host/--port to override
  imc config [--descriptions] [--initial] [--json]                                                   print the current config: keys, values and descriptions; --descriptions key->description, --initial bundled package.json
  imc config "<search term>" [--descriptions] [--initial] [--json]                                   print matching config keys/values (keys+values only; * and ? globs; no-match hint shows a glob example)
  imc config set "<exact_config_key>" "<json-compatible value>" [--json]                             set a package.json config key in the user store (JSON value; kept even when equal to the default; error if the key does not exist)
  imc config reset "<exact_config_key>" [--json]                                                     remove a key from the user store (restores the package.json default; error if the key does not exist)
  imc week [--json]                                                                                  print only the computed current content update week number (--json: {"week": "260"})
  imc repos [--fresh] [-s] [--json]                                                                  lists repos: url | repoType | registry (--json: url, type, typetitle, registries, total; -s: just the urls)
  imc data [--fresh] [--json]                                                                        list cached game data builds and their weeks
  imc status [--json]                                                                                offline "needs repack / needs deploy" verdict + cached engine/pak fingerprint (UE4/UE5, pak version, IoStore)
  imc update [latest|<version>] [--pre-release] [--json]                                             self-update: list published releases; install the latest (stable) or a selected version
  imc game updates [--fresh] [--json]                                                                detailed client/server update status (installed vs available build, week, action)
  imc unpack <mod> [--out <dir>] [--unpacker repak|unrealpak] [-f <f> ...] [--json]                  raw unpack with repak for INSPECTING the original content (default: E:\TEMP_icarus_mods\app_temp\extracted_raw); you want "imc mods extract"

  imc mods [-d] [-r] [--fresh] [-f <f> ...] [-s] [--files] [--json]                                  lists all mods
  imc mods "<search term>" [-d] [-r] [--fresh] [-f <f> ...] [-s] [--files] [-i] [--json]             fuzzy search for mod or id or regular expressions; optionally with search field prefix
  imc mods download [-d] [-r] [-f <f> ...] [-s] [--json]                                             lists the downloaded mods (no names = local listing; -f narrows the list)
  imc mods download <mod> ... [--out <dir>] [-f <f> ...] [--nexusmods-allow-open] [--json]           downloads mod(s) by name (--json streams one JSON document; --nexusmods-allow-open = visible browser for free-account NexusMods)
  imc mods extract [-d] [-r] [-f <f> ...] [-s] [--out <dir>] [--json]                                lists the extracted mods and marks the locally patched ones (no names; -f narrows the list)
  imc mods extract <mod> ... [--out <dir>] [--unpacker <tool>] [-f <f> ...] [--force] [--json]       extract downloaded mod(s) into the extracted dir (UE4SS components -> ue4ss/Mods/<Name>/; --json streams one JSON document)
  imc mods meta ["*"|all|<mod> ...] [--force] [--fresh] [-f <f> ...] [--json]                        write missing .modinfo.json/.readme.md sidecars from cached repo modinfos
  imc mods update [--fresh] [--names] [-s] [-f <f> ...] [--json]                                     compare installed mods vs online repos
  imc mods update ["*"|all|<mod> ...] [--fresh] [-f <f> ...] [--nexusmods-allow-open] [--json]       "all"/"*": re-download available updates; --nexusmods-allow-open allowing a visible browser for free-account NexusMods downloads
  imc mods pin [--json]                                                                              list pinned mods
  imc mods pin <mod> ... [--permanent] [--json]                                                      pin mod(s) so "mods update"/"mods update all" skip them; --permanent moves+version-renames the files into downloads\_pinned
  imc mods unpin [<mod> ...] [--json]                                                                remove update protection for mod(s) (no names = list pins from the downloads-dir pin store)

  imc convert <mod> [--week [<n>]] [--depot <num|dir>] [--manifest <id>]                             convert a whole-file mod into an EXMOD-compatible mod (default) or a CrystalFerrai .patch folder
                    [--steam-user <name>] [--fresh] [--format patch|exmod|auto]                      ... optionally resolve the game base first; --format chooses patch, exmod or auto
                    [--diff auto|forward|2way] [--out <dir>] [--id <id>]                             ... optionally pick the diff policy, output folder or owner-qualified id
                    [--verify <dir>] [--edit [<id>] [--editid <setid>]] [--force] [--json]           ... optionally re-check an output, pause to edit, continue through clashes, or emit JSON
  imc deploy [<mod> ...] [--target [<target>] ...]                                                   upload/copy already-built .pak mods + UE4SS component folders (no repack; bare = the last repacked pak);
             [--preset <pak|7z|zip|pak7z|pakz|exmodz>]                                              ... --preset pak = default, 7z/zip = compress keeping .7z/.zip, exmodz = zip .EXMODZ (keeps --with-path); pak7z/pakz = .MODPAK7z/.MODPAKZ (ignores --with-path);
             [--compress [<fmt>]] [--with-path] [--verbatim]                                         ... --compress overrides the preset format; --readme: add readme; --verbatim: upload an already packed mod file as-is;
             [--name <base>] [--readme [<template>]] [--readme-detailed] [--secure] [--json]         ... --name: uploaded pak/archive/packed-file base (placeholders <week> <version> <name> <basename>)
  imc pack <mod> ... [--preset <jkimm|cfimm|slimm|imcmm>]                                            build a distributable container instead of a .pak (same merge; no deploy; bundle = unmerged per-mod archives + root UE4SS):
                     [--type none|minimal|exmod|mixed|patch|bundle]                                  ... --type decides the content/layout and overwrites --preset;
                     [--container exmodz|zip|patchzip|bundlezip|modpackz|patch7z|7z]                 ... --container only the envelope and overwrites --preset (default exmodz/patchzip/modpackz; bundle -> bundlezip);
                     [--name <base>] [--id <id>]                                                     ... --name renames the container AND the inner payload/spec identity; --id sets the owner-qualified EXMOD/mod.info id; 
                     [--with-data] [--out <dir|file>]                                                ... --with-data ships the merged table dumps; --out ending in \ or / is a dir, otherwise a file
                     [--week [<n>]] [--modlist <file>] [--filter <f> ...]                            ... --week picks the base week, --modlist adds inputs from a file/stdin, -f selects files;
                     [--force] [--force-uassets] [--force-reorder] [--merge-uassets]                 ... optionally force/merge overlapping cooked assets, or reorder for EXMOD dependencies;
                     [--edit [<id>] [--editid <setid>]] [--nexusmods-allow-open] [--json]            ... optionally edit mod(s) before pack; -n allows a visible browser for a free-account NexusMods download

Options:
  -v, --version                print version
  -h, --help ["<cmd|--opt>"]   (alias: -?) print this CLI help or a specific command or --option (for the AI help session use "imc help")

  -j, --json                   global: output JSON instead of plain text (stdout is machine-only; human progress/warnings go to stderr; multi-item commands stream one JSON document)
  -c, --config <file>          global: load a JSON config overlay like `usercfg.json` - can be used with all commands
                               ... (deep-merged over the effective config: package.json defaults + `config.json` store; first occurrence wins; never persisted)
      --no-progress            global: disable the interactive stderr activity line (also IMC_NO_PROGRESS=1)

  -d, --description            show mod descriptions
  -r, --readme                 show mod readme
      --descriptions           with imc config (display/search): print key -> description (JSON map / "key: description" lines); not with config set/reset
      --initial                with imc config (display/search): show the bundled package.json defaults instead of the effective config; not with config set/reset
      --deploy                 copy resulting .pak into the game mods dir (config icarus_content_mod_path)
      --target [<t>]           deploy only: target folder or URL (repeatable; put <mod> operands before --target)
                               ... URL like `ftps://<user>:<pass>@example.com/upload`; `local folder, ftp/ftps, dav/davs, ssh/scp/sftp`
                               ... cloud schemes (rclone first, duck fallback): `s3, b2, azure, smb, swift, gcs, qingstor, onedrive, dropbox, googledrive, pcloud, mega`
                                   Default:  bare `--target` = configured game mods dir
      --compress [<fmt>]       deploy only: bundle each .pak + UE4SS component folders + its readme as <pak>.7z or <pak>.zip (overrides --preset compression)
                                   Values:   `7z` | `zip`
                                   Default:  `7z` when available - 7-Zip first, embedded 7z wasm fallback, else `zip`
      --with-path              deploy and pack (`--withpath` alias): nest the payload under the game-root layout
                               ... with --compress inside the archive, without --compress under the target folder (paks + readme in Icarus\Content\Paks\mods\, UE4SS folders in Icarus\Binaries\Win64\ue4ss\Mods\)
                               ... a local game target keeps paks flat and components in <Win64>\ue4ss\Mods
      --with-ue4ss [<ver>]     deploy and pack: include the verified official UE4SS core
                               ... pack: exmod -> dwmapi.dll + ue4ss\ at the container root, other types -> _ue4ss_install\<release zip>; with --with-path -> Icarus\Binaries\Win64\ paths
                               ... deploy: compressed archive root (with --with-path: game-root paths), local game target -> <Win64>, local folder -> root (with --with-path: game-root), remote only with --with-path
                                   Values:   `latest` | `x.y.z`
                                   Default:  `latest` (bare = latest GitHub release)
      --name <base>            deploy and pack: base name for the uploaded .pak / compressed archive / container
                               ... placeholders `<week>, <version>, <name>, <basename>`
                               ... pack: also the inner identity - payload root, Extracted Mods/<name>.EXMOD, mod.info and recipe base
                                   Default:  pak stem without `.pak` and without a trailing `_P`
      --id <id>                repack, pack, convert: owner-qualified .EXMOD/mod.info id
                               ... `owner/name` = both, `owner/` = owner only (name auto), `name` = name only
                               ... owner ladder: --id > IMC_MOD_ID_OWNER > config mod_id_owner > OS user > imc-convert. An id that already has an owner is kept
      --preset <name>          pack and deploy preset (case-insensitive; explicit --type/--container or --compress overrides the matching field)
                               ... pack: `jkimm` (alias `exmod`) -> exmod + exmodz; `cfimm` (alias `patch`) -> patch + patchzip; `slimm` (alias `bundle`) -> bundle + bundlezip; `imcmm` (alias `modpack`) -> patch + modpackz
                               ... pack aliases: `jkimm` = `exmod`, `cfimm` = `patch`, `slimm` = `bundle`, `imcmm` = `modpack`
                               ... deploy: `pak` = default, `7z`/`zip` = compress keeping .7z/.zip, `exmodz` = zip `.EXMODZ` (keeps --with-path), `pak7z` = .MODPAK7z, `pakz` = .MODPAKZ (ignore --with-path); compressed archives carry a basic .EXMOD
                                   Values:   `jkimm` | `cfimm` | `slimm` | `imcmm` | `pak` | `7z` | `zip` | `pak7z` | `pakz` | `exmodz`
      --type <t>               pack only (required unless --preset is given): container type
                               ... `false` = `none`; an explicit type never falls back
                               ... `bundle` = numbered archive per mod + root UE4SS folders + .bundle.json
                                   Values:   `none` | `minimal` | `exmod` | `mixed` | `patch` | `bundle`
      --container <c>          pack only: envelope for the container
                               ... `bundlezip` (.bundle.zip) requires --type bundle and --type bundle requires --container `bundlezip`
                               ... content/layout still comes from --type; 7z envelopes (.patch.7z/.MODPACKZ/.7z) use native 7-Zip first when installed
                               ... (embedded 7z wasm fallback; archive_backend=native requires 7-Zip) - never a silent zip fallback
                                   Values:   `exmodz` | `zip` | `patchzip` | `bundlezip` | `modpackz` | `patch7z` | `7z`
                                   Default:  by --type (exmod -> `exmodz`, patch -> `patchzip`, none|minimal|mixed -> `modpackz`, bundle -> `bundlezip`)
      --with-data              pack only: also ship the merged data/<category>/*.json table dumps
                                   Default:  off - only the type's delta channel (rows, patches or recipe) so nothing is applied twice
      --readme [<tpl>]         deploy only: also upload the readme as <tpl>
                               ... placeholders `<name>, <basename>, <ext>, <week>, <version>`
                                   Default:  `<basename>.md` (bare `--readme`)
      --readme-detailed        deploy only: generate a detailed readme - merge-order mod list, each mod's own readme under ## sections
                               ... replaces the paired readme source, same upload/--compress naming
      --secure                 deploy only: verify the ftp/ftps TLS certificate
                                   Default:  off - trusts the server certificate (mod servers commonly use self-signed or expired certs)
      --verbatim               deploy only: upload ONE already packed mod file byte-for-byte (e.g. `<name>.MODPACKZ` or `.patch.7z`)
                               ... no unpacking, repacking, extraction or compression; refuses --compress/--with-path/--with-ue4ss/--readme-detailed
                               ... pairs the readme beside it as `<file>.md` by default, or names it with --readme (e.g. `--readme "<name>.md"`); works with --target/--secure/--json
                               ... --name <base> renames the uploaded packed file (its extension kept; default readme follows `<uploaded>.md`)
      --week [<num>]           deploy into a w<num> subfolder (Friday release cycle); convert: use the cached game-data build for that content week; pack: the container's week (recipe/exmod identity)
                                   Default:  bare `--week` = the release-aware current content update week - no fetch, a cached steamcmd record that already has the new update counts
      --data <folder>          use an alternative (unpacked DATA.pak) game data folder (e.g. different version)
  -o, --out <dir>              output target: repack = a directory, or a .pak file (used verbatim); pack = a directory (trailing \ or /; gets <name><container-ext>)
                               ... or a file (kept verbatim; container ext appended only when it has none; an ext disagreeing with --container warns)
                               ... unpack / mods download / mods extract = the output root directory; convert: the output folder
                                   Default:  convert: `<converted_dir>\<modname>` (repack/pack defaults: see Repack information)
      --modlist <file>         repack: read mod inputs from a file/stdin IN ADDITION to the positional mods (repeatable, expanded in command-line order; one mod per line, blank/# comment lines skipped)
                               ... a .EXMOD file uses its Mods[] Rank order; "-" reads stdin, usable once per run
      --unpacker <tool>        force the pak backend for .pak extraction in unpack / mods extract
                                   Values:   `repak` | `unrealpak`
                                   Default:  `repak`
      --force                  with setup data / all: force re-extract (overwrite) of game data; setup repak: re-download; setup wiki: refresh the local wiki; setup ue4ss: install/reinstall/repair the pinned (or latest) core
                               ... replace unmanaged/partial files (also with --uninstall: remove unmanaged/partial); pack/merge: bypass merge safety errors (incl. payload conflicts and EXMOD dependency ordering)
                               ... mods meta: overwrite existing .modinfo.json/.readme.md; mods extract <names>: overwrite a locally patched extracted mod; convert: continue through clashes (skip/incomplete)
      --force-uassets          pack/merge only: same as --force, but ONLY for cooked asset binaries (.uasset/.uexp/.ubulk/.umap/.upk) - the later mod's asset wins; also the escape hatch when --merge-uassets refuses
      --force-reorder          pack/merge only: reorder the inputs so every EXMOD .dependencies[] entry is merged before the mod that requires it
                                   Default:  off - set config `auto_reorder_dependencies=true` to enable it as default
      --merge-uassets          pack/merge only: merge overlapping cooked assets as Actor deltas (diff vs. the game base, stacked on the earlier asset; complete-or-refuse) instead of aborting
                                   Default:  on - config `merge_uassets=true` is the default
      --recoverable [<mode>]   pack/merge only: merged-pack OUTPUT mode
                               ... `false`/`none` = no recipe (IMM-identical, store-dependent); `minimal` = recipe only; `exmod` = merged rows + per-mod EXMOD rows under _imc/;
                               ... `mixed` = full self-contained per-mod folders; `patch` = explicit only: the merged pak plus a flat CrystalFerrai patch set
                               ... a repack adopts its input mode unless overridden (config `force_recoverable` is ignored then)
                                   Values:   `auto` | `false` | `none` | `minimal` | `exmod` | `mixed` | `patch`
                                   Default:  `auto` when bare: `exmod` when every mod is rows-only, else `mixed`; omitted = `minimal` (repack: input mode)
      --recover-data-only      pack/merge only: rebuild an exmod pack from its shipped EXMOD rows only (never the store/folders); payload assets are not reconstructed
                               ... not valid with --recoverable patch
      --format <fmt>           convert only: output flavor
                               ... `auto` = EXMOD-compatible when every table is expressible - else `patch`; assets ride as payload either way
                               ... `patch` = CrystalFerrai .patch folder; `exmod` = EXMOD-compatible mod
                                   Values:   `patch` | `exmod` | `auto`
                                   Default:  `auto`
      --diff <mode>            convert only: diff policy
                               ... `forward` = author intent: never remove base-only rows/fields, emit leaf ops, and drop differing rows the shipped EXMOD does not name
                               ... `2way` = historical diff (removals, whole-field ops)
                                   Values:   `forward` | `2way` | `auto`
                                   Default:  `auto` - two-way only for a proven base (--depot/--manifest or a base week matching the mod), forward otherwise
      --depot <num|dir>        convert and setup data: the already-present depot to use - a number from the depot listing, or a folder (its Icarus\Content\Data\data.pak, that data.pak itself, a depot_w<n> cache, or any table tree)
      --week <n>               convert and setup data: select cached game data for release week n (depot_w<n> first, then a <buildid> cache); a miss falls back to the installed build for convert. Mutually exclusive with --depot
      --manifest <id>          convert only: download the exact depot build with steamcmd (+download_depot 1149460 1149461 <id>; needs an interactive terminal; stored under depots_dir for reuse)
      --steam-user <name>      convert only: steamcmd login name for --manifest (prompts for the password interactively; never stored)
      --verify <dir>           convert only: re-run the self-check on an existing converted folder (apply each *.patch / EXMOD row set to the base and compare with the mod); writes nothing
                               ... honors `--format patch|exmod|auto`
      --fresh                  with imc mods (list / search / update): ignore caches, refetch (list + per-repo modinfo/readme/merged repo list); with imc data / imc game updates: also refetch the steamcmd game-update check
                               ... with imc convert: prepare/refresh the game-data cache first
  -s, --simple                 bare imc mods update: print just the mods with updates available (warnings show too; "No updates available" when none)
                               ... a mods listing (mods, mods "<search>", mods download / mods extract without names): hide the path/URL columns (file, modinfo, repo)
                               ... imc repos / imc mods list: print only the repo URLs (one per line, never colored)
                               ... rejected with a named update/download/extract, and --json (the JSON document always carries every field)
      --names                  with bare imc mods update: show the mod NAME in the compare header instead of the repo id
                               ... rejected with all/"*" or named updates
                                   Default:  `id` (the repo id)
  -n, --nexusmods-allow-open   with online mods download <mod> ..., mods update <mod> ...|all|*, or repack/pack with inputs: allow a visible Chrome/Edge/Firefox window for a free-account NexusMods download
                               ... user logs in + clicks Vortex / "Mod manager download"; needs nexusmods_apikey; Windows/Linux only; config nexusmods_browser=auto|chrome|edge|firefox
                               ... repack/pack download a missing mod automatically even without this flag (premium/API-key); that free-account download fails with an error naming this flag
  -f, --filter <f>             with imc mods / repack / unpack: AND-filter the results or operands (repeatable; see "Filters" below)
      --files                  with imc mods (list / search): also print every downloadable file of a mod (as ids) and list every container of a mod as "<mod-id>/<files-key>"
  -i, --image                  with imc mods "<search term>" (text output only): print an inline Kitty or Sixel image under each matched row when the entry has an imageURL/image
                               ... Unsupported terminals are a silent no-op (same bytes/exit, zero fetches); refused with --json
      --edit [<id>]            repack/convert: pause before the merge (repack) or after the output is written (convert)
                               ... writes E:\TEMP_icarus_mods\app_temp\edits\prompt.<id> and waits for PRESS ANY KEY (e = edit in with AI: pick from
                               ... `OpenCode|OpenCode mini|Baio|Claude|Codex|Agy|Aider|Goose|Pi|Freehand|Gemini|Hermes|OpenClaw|Mini SWE Agent|Kimi`; ESC/Ctrl+C cancels)
                               ... files E:\TEMP_icarus_mods\app_temp\edits\continue.<id> / E:\TEMP_icarus_mods\app_temp\edits\cancel.<id>.
                               ... <id> (12 hex) reuses an existing prompt.<id> and skips straight to the wait
      --editid <setid>         repack/convert: ENFORCE the edit session id (never regenerated; the value must be 12 hex or the run errors)
                               ... A watcher tool can pre-create E:\TEMP_icarus_mods\app_temp\edits\continue.<setid> / E:\TEMP_icarus_mods\app_temp\edits\cancel.<setid> before the run;
                               ... EXISTING signal files are not cleared - stale ones resolve the pause
      --no-wait                help/ai only: write the session files and exit (no pause, no AI launch)
      --prompts                help/ai only: print the prompt catalog (key, purpose, placeholders, text) and its override files; no session or pause
      --host <ip>              start mcp only: override of mcp_http_host
                               ... `0.0.0.0` = all interfaces/reachable over network
                                   Default:  `127.0.0.1` = localhost only
      --port <n>               start mcp only: override of mcp_http_port
                               ... `0` = OS picks; valid from `0`-`65535`, but below `1024` they might be blocked by the OS
                                   Default:  `7331`
      --check                  setup repak only: report the installed version against the pin (read-only; exit 0 match, 3 missing/mismatch)
      --show                   setup autocomplete only: print the completion script to stdout and exit (installs nothing; one shell, not all; redirection: imc setup autocomplete --show > file)
      --latest                 setup opencode now only: ignore the pinned release and download the latest stable OpenCode release from GitHub
      --unregister             setup imc-handler/nxm-handler only: remove the per-user scheme registration (nxm-handler also clears nexusmods_apikey and restores any saved previous handler)
      --dry-run                setup imc-handler/nxm-handler only: print the plan (register or --unregister) and change nothing
      --uninstall              setup ue4ss only: remove the IMC-managed UE4SS core (backup first, dwmapi.dll removed first, user mods/settings kept; unmanaged/partial needs --force --uninstall)
      --pin                    setup ue4ss only: pin the installed/resolved core version in config ue4ss_core_version (installs it; with <version> installs that version then pins it; not with --unpin/--uninstall)
      --unpin                  setup ue4ss only: clear the ue4ss_core_version pin (installs latest unless a version operand is given; with --uninstall clears the pin after removal)
  -p, --permanent              mods pin only: make the pin permanent (move the archive + sidecars into _pinned/)
      --pre-release            imc update only: allow a pre-release asset (alias --prerelease; latest otherwise stays stable)

Repack mod(s) - information:
  EXMODs applied and merged in input order.
  Default out: E:\TEMP_icarus_mods\repacked (config pak_output_dir, relative = under app_temp_dir)
  Default out (imc pack): E:\TEMP_icarus_mods\packed (config packed_dir, relative = under app_temp_dir)
  Merge of several mods: fixed pack name "IMC_Merged_Mod_P.pak" (an --out <file>.pak is used verbatim and its base name is reflected in the merged EXMOD + .md list).
  --out/-o also works for mods download / mods extract / unpack (output root dir). NOTE: files saved to a CUSTOM download dir are not
  auto-discovered by name (name resolution only scans the config downloads dir) - extract/pack them via their archive PATH instead.
  --modlist <file> ADDS mod inputs to the positional list (repeatable, expanded at its command-line position; a bare "-" operand means the same stdin list):
  plain text one mod per line, or a merged .EXMOD (Mods[] Rank order); "-" = stdin, usable once per run.
  <mod> variations: bare name ("Teleporter" = extracted dir) | path to file.pak/.exmodz/.bundle.zip/.zip/.modpackz/.patch.zip/.patch.7z/.7z | bare archive name found in downloads
  ... bare name as last try also matches a downloaded *.modinfo.json (exact base or mods[0].name) ->
  "<base>.EXMODZ"/"<base>.bundle.zip"/"<base>.zip"/"<base>.MODPACKZ"/"<base>.patch.zip"/"<base>.patch.7z"/"<base>.7z"/"<base>.pak"
  (ladder exmodz > bundlezip > zip > modpackz > patchzip > patch7z > 7z > exmod > pak > nexus)
  (e.g. "Donovan's More Points" -> MorePoints.EXMODZ)
  Online fallback (repack / pack): a mod that is not available locally is downloaded, extracted and packed automatically from the online repos
  (a true local miss only - never an ambiguous local match or a typed non-container path; pinned constituents never auto-download a different
  version). nexus://<domain>/<id> and nxm:// link operands (with @file:/@type:) are accepted; a foreign-domain nxm link errors (never forwarded).
  --nexusmods-allow-open/-n only allows the visible browser for free-account NexusMods downloads (premium/API-key works without it).

Filters (imc mods / repack / unpack):
  -f, --filter <f>    repeatable; every filter is ANDed with the others AND with the "<search term>" (a filter needs no term).
    <field>:<value>   name, author, version, week (or compatibility), imageURL, readmeURL, description, files, filetype, id,
                      ... modinfo, repo, registry (alias: source), repositoryType, repositoryTypeName (alias: repotype = id
                      ... OR title), any (aliases: all, *) = every field at once. Comma = OR inside ONE filter: `name,readme:cave`.
    <value>           case-insensitive substring by default; "*" turns the value into an anchored glob over the WHOLE
                      ... value ("*272*", "Cave*", "owner/*"; everything else literal); "/re/" or "/re/i" = regex (invalid
                      ... flags or syntax is a hard error, never a plain term). A value with NO known field prefix is just
                      ... another search term over name + description (fuzzy) - so -f works without a positional term.
                      ... An empty value (or "<field>:" with nothing after it) is a no-op.
    file:<f>          (alias "files:") matches the WHOLE file URL.
    filetype:<k>      matches the files{} KEY (`exmodz/bundlezip/zip/patchzip/modpackz/patch7z/7z/exmod/pak/nexus`).
    modinfo:<u>       the resolved modinfo URL (repo search knows it; an entry may carry its own).
    repo:<u>          the repo URL that served the entry (`repo:*github*`).
    registry:<r>      the repo LIST SOURCE that delivered the repo, by id OR title: "registry:lrf" / "registry:Local Registry File".
    repotype:<t>      the repository parser, by id OR title: "repotype:lrp" / "repotype:Local Repository Path".
                      ... Long forms: repositoryType:<id>, repositoryTypeName:<title>.
    id:<id>           EXACT id, case-insensitive (never fuzzy): the constructed "<owner>/<file-stem>"
                      ... (and "<owner>/<repo>[/<dirs>]/<file-stem>") first, then the entry id, then the display name;
                      ... no "/" = the LAST segment only, "*" is a glob over the whole id ("olympus*", "*olympus*", "owner/*"),
                      ... "/re/" a regex. gh:/git+ are aliases.
                      ... Trailing "#<branch>" and "@<qualifier>" (must come LAST): "@w<n>"/"@week:<n>" = week n,
                      ... "@all" = All-week mods or the current content week, "@<version>" = that version (glob "2.*",
                      ... "2*", "2.2+*"; "@^2.2" = 2.2 and above), an empty "@" = no filter.
                      ... Download-only pins (mods download/update, ignored by matching): "@release:<tag>" = that GitHub release,
                      ... "@asset:<id>" = that GitHub release asset id. Operand/term order: URL -> field-prefixed regex
                      ... ("name:/re/") -> path -> id -> fuzzy; a bare "/re/" on an operand is a PATH, never a regex.
                      ... NexusMods download selectors (mods download/update): "@file:<fid>" = exact Nexus file id; "@file:<glob>" = first
                      ... CURRENT file name matching the case-insensitive glob; "@type:<value>" = unique match on entry type / files key /
                      ... Nexus file extension / local archive extension (no match or 2+ matches = error); no spaces in values.

Config file:
  Store in use: E:\TEMP_icaMoDev\app\config.json
  Candidate locations (first existing writable store wins):
    1. E:\TEMP_icaMoDev\app\config.json
    2. C:\Users\nabil\.config\icarus-mod-cli\config.json
    3. C:\Users\nabil\AppData\Local\icarus-mod-cli\config.json
  See `imc config` for details.

JSON:
  --json is available on every command. stdout carries machine output only; progress, warnings and errors go to stderr.
  Multi-item commands stream ONE valid JSON document: {"<list>": [ then one compact row per finished item (a ","
  line between rows), "]," + optional extras + ok/error, then "summary": with the compact summary object alone on its line.
  Rows are objects starting with ok/error/name (pack/repack rows add dir/originInput/sourcePakPath?); error is null or
  [kind, msgKey, msg]. setup step rows also carry details[] (the human lines logged while that step ran).
  Every list summary carries total; summary error is null unless the command aborts (["abort", key, msg]).
  Single-document summary commands (repos, mods meta, mods pin/unpin, unpack) emit one {..., summary:{...}} document;
  config, week, status, data, game updates, update and help keep their own shapes.
  A failed --json run still leaves a parseable document on stdout (an active stream is closed with an abort error).
  An interactive TTY (stdin/stdout/stderr all terminals) shows a throttled activity line on stderr (--no-progress / IMC_NO_PROGRESS=1 disables it; never in --json or pipes).
  The AI help session (imc help / imc ai) supports --json: it implies --no-wait and emits one session document (no editing, no AI launch).
  The session document carries the optional question and the resolved Icarus.log paths (client and/or dedicated server) for crash/mod diagnosis.
  `imc help --prompts [--json]` prints the prompt catalog (key, purpose, placeholders, text) and the override files it loaded.
  See JSONOUTPUT.README.md and COMMANDS.README.md for every command, flag and JSON shape.

Environment:
  NO_COLOR=1                 disable ANSI colors everywhere (help, mod listings, the mods update table); wins over FORCE_COLOR
  FORCE_COLOR=<v>            force ANSI colors even when stdout is piped (any value except 0/false; NO_COLOR still wins)
  TERM=dumb                  treat the terminal as non-interactive (plain help, uncolored listings)
  IMC_NO_PROGRESS=1          disable the interactive stderr activity line (same as --no-progress)
  IMC_HARNESS_CMD=<json>     prepend one AI harness to config.harnesses for this run: {"name":"","detect":"","cmd":[""]} (valid JSON object; invalid warns + ignored)
  IMC_IMAGE_PROTOCOL=<p>     force the inline --image/-i protocol: `kitty|sixel|off` (bypasses TTY/multiplexer detection; off disables images)

Adding your own mods repo (public repo list):
  Comment at https://gist.github.com/BananaAcid/5dc703c5cf73a41291bdcee400a8ca38:
  containing a line like REPO->https://github.com/<user>/<mod-repo> (the next space ends
  the URL). The repo must provide a modinfo.json or toolinfo.json. Repo URLs are picked
  up from the gist comments - setup/repos and "imc mods" list them like any other repo.
  Local folders:
  {"url":"`<imc:converted>`","type":"lrp"} in `registry.json` indexes a folder of
  <mod>/ dirs (*.EXMOD, mod.info, containers) or loose containers. Tokens: `<imc:KEY>` = a config
  *_dir key (downloads, extracted, converted, packed, ...); `<env:NAME>` = an environment variable.

Content Update:
  Current content update week: w265 (w1 = Fri 2021-12-10)
```
