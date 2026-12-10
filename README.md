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
- **supported mod types:** (this means more mods then IMM)
  - .EXMOD/.EXMODZ
  - .PAK files
  - Laanp Script (natively, IMM does not)
  - CrystalFerrai patch (natively, IMM does not)
  - Mixed Mods (.EXMOD + CrystalFerrai patch files + pak within one zip/EXMODZ) (IMM does not)
  - Mod Pack (.PAK with multiple mods merged and .exmod, like IMM Merged Mod)
  - Mod Bundles (zip with multiple packed mods) as one mod (natively, IMM does not)
  - MergeOptions (IMM's specific options that patch into the final merged mods, just handled as extra mods but compatible with IMM's exmods in PAKs)
- Vortex/NexusMods downloaded Icarus mods are supported as well (these are default pak files), just move them to IMC's download folder then remove them from the game
- merges all content like folders (IMM looses some folders on merging sometimes, like UI folders)
- supports downloading and searching for mods from the same repos as IMM
- additionally supports an open mod author repo listing, Independent of any mod manager author [Gist Registry: Icarus Mod Repo List](https://gist.github.com/BananaAcid/5dc703c5cf73a41291bdcee400a8ca38)
- hopefully intuitive to use
- supports Win10+/Server 2019+, MacOS, Linux
- single binary

> [!IMPORTANT]
> During dev, code is not yet released and not all OS targets build (version < 1.0.0)
>
> Building mods and merging is stable -> making the first windows binary available.
> Supporting all mods IMM does and from the same repos IMM does as well.

**0.1.60**
- support for .EXMOD/.EXMODZ, and Laanp Script natively
- merges all content like folders (like UI folders)
- search and download from Project Daedalus Mods Database
- open mod author repo listing, Independent of any mod manager author [Gist Registry: Icarus Mod Repo List](https://gist.github.com/BananaAcid/5dc703c5cf73a41291bdcee400a8ca38)

**0.1.100**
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

**0.1.160** *WiP*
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

**> 0.1.160** *WiP*
- ☐ Log analysis using AI (dedicated prompt with `imc help`)
- ☐ UE4SS / UE5SS support and UE*SS mods support

**future options**
- ☐ Maybe a TUI
- ☐ Maybe a WebUI + App window
- ☐ possible to register IMC for nxm:// links (NexusMods protocol)
- ...

## Installation

1. Get the binary from the releases
2. Open your terminal and navigate to the unzipped imc binary
3. Type `imc setup all` ... it will unpack needed files, create a config, download dependencies. See the help below 

## Third-party notices

IMC bundles third-party code (the `uasset-wasm` Rust backend, `rfc6902`, and the Bun runtime). Copyright notices and license texts are in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md); `LICENSE` and `THIRD-PARTY-NOTICES.md` are both included in every release archive.

## Usage example

### Merge 2 mods and deploy the modpack to the game's/server's mod dir

```ps1
imc TrueProgression_LevelCap313 laanp-RealLevels --deploy
```
*Note:* IMM would have problems merging, with IMC it just works (EXMOD + Laanp script).

### repack and deploy
*v0.1.152+*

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


### Check updates

```powershell
$amount = ((.\imc mods update --json) -join "" | ConvertFrom-Json).summary.updates
if ($amount) {
  Write-Host "Mod Updates available: $amount" 
}
else {
  Write-Host "Mod Updates available: NONE" 
}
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
|_|\___\__,_|_|   \__,_|___/     |_| |_| |_|\___/ \__,_|      \___|_|_| v0.1.100

Complete CLI replicating IcarusModManager PAK repack: reads .EXMOD and Laanp Script, applies JSON changes to data/, builds a mod's /Icarus/Content/Data/, creates a .pak from a single mod or a mod pack with multiple mods

Author: Nabil Redmann (BananaAcid) - https://github.com/BananaAcid/icarus-mod-cli


Usage:
       imc [<mod> ...] [--out <dir|pak>] [--deploy] [-f <f>]                                         repack mod(s) into a <mod>_P.pak (single) or IMC_Merged_Mod_P.pak (merged; --out <file>.pak)
                       [--modlist <file>]                                                            ... or add mod inputs from a file/stdin (repeatable, combines with <mod>)
                       [--week [<n>]] [--data <dir>]                                                 ... optionally set the week or use a cached data set instead of the latest (game)
                       [--force] [--force-uassets]                                                   ... optionally force to continue on merge problems (only for merged)
                       [--edit [<id>] [--editid <setid>]]                                            ... optionally edit mod(s) before repack
       imc setup 7zip                                                                                download 7-Zip (ZIP extraction fallback; tar/unzip/bsdtar are used when present)
       imc setup repak                                                                               download repak (default pak tool)
       imc setup unrealpak                                                                           download UnrealPak (fallback; primary when config -> force_unrealpak=true)
       imc setup data [--force]                                                                      prepare the game data cache (direct mode: on-demand tables; use_data_directly=false: full extract)
       imc setup specs                                                                               write the EXMOD file specification to the temp dir (referenced by the --edit prompt)
       imc setup registry.json                                                                       write a demo local registry file (registry.json) next to the config (read by the Local Registry File source)
       imc setup repos                                                                               update repo sources
       imc setup mods                                                                                reset the modinfo cache and refetch all modinfo files from all repos
       imc setup migrate                                                                             copy icarus mod manager's Extracted_Mods/TempDownload into local dirs and add missing .modinfo.json
       imc setup mergeoptions                                                                        build IMM merge options as ordinary EXMOD mods (single-file repo document + local-registry registration)
       imc setup all [--force]                                                                       run all setup steps (order: as listed in in this help)
       imc config [--json]                                                                           print the current config: keys, values and descriptions
       imc week                                                                                      print only the computed current content update week number
       imc repos [--json]                                                                            lists repo URLs (--json: url, type, typetitle, total)
       imc data [--json] [--fresh]                                                                   list cached game data builds and their weeks
       imc game updates [--json] [--fresh]                                                           detailed client/server update status (installed vs available build, week, action)
       imc update [<latest|version>] [--pre-release] [--json]                                        self-update: list published releases (the installed one is marked); install the latest (stable) or a selected version (--pre-release allows a pre-release on the latest channel)
       imc mods [--description] [--readme] [--json] [--fresh] [-f <f>] [--files]                     lists all mods
       imc mods "<search term>" [--description] [--readme] [--json] [--fresh] [-f <f>] [--files]     fuzzy search for mod or id or regular expressions; optionally with search field prefix
       imc mods download <mod> [<mod> ...] [--out <dir>] [-f <f>]                                    downloads mod(s) by name
       imc mods download [--description] [--readme] [--json] [-f <f>]                                lists the downloaded mods (no names = local listing; -f narrows the list)
       imc mods extract <mod> [<mod> ...] [--out <dir>] [--unpacker repak|unrealpak] [-f <f>]        extract downloaded mod(s) into the extracted dir
       imc mods extract [--description] [--readme] [--json] [-f <f>] [--out <dir>]                   lists the extracted mods and marks the locally patched ones (no names; -f narrows the list)
       imc mods meta ["*"|"all"|<mod> ...] [--force] [--fresh] [--json] [-f <f>]                     write missing .modinfo.json/.readme.md sidecars from cached repo modinfos
       imc mods update [--json] [--fresh] [--simple] [-f <f>]                                        compare installed mods vs online repos
       imc mods update ["*"|"all"|<mod> ...] [--json] [--fresh] [-f <f>]                             compare installed mods vs online repos; "all"/"*" also re-downloads updates
       imc mods update <mod> [<mod> ...] [-f <f>]                                                    show old version, re-download, show new version
       imc unpack <mod> [--out <dir>] [--unpacker repak|unrealpak] [-f <f>]                          raw extract mod with repak (default: E:\TEMP_icarus_mods\build\.cache\extracted; a raw file path is accepted too)

Options:
  -v, --version           print version
  -h, --help, -?          print this help
  -d, --description       show mod descriptions
  -r, --readme            show mod readme
  -j, --json              output JSON instead of plain text
  -c, --config <file>     load a JSON config overlay - can be used with all commands (deep-merged over the effective config: package.json defaults + config.json store; first occurrence wins; never persisted)
      --deploy            copy resulting .pak into the game mods dir (config icarus_content_mod_path)
      --week [<num>]      deploy into a w<num> subfolder (Friday release cycle; bare --week = the release-aware current content update week - no fetch, a cached steamcmd record that already has the new update counts)
      --data <folder>     use an alternative (unpacked DATA.pak) game data folder (e.g. different version)
  -o, --out <dir>         output target: repack = a directory, or a .pak file (used verbatim); unpack / mods download / mods extract = the output root directory
      --modlist <file>    repack: read mod inputs from a file/stdin IN ADDITION to the positional mods (repeatable, expanded in command-line order; one mod per line, blank/# comment lines skipped; a .EXMOD file uses its Mods[] Rank order;
                          "-" reads stdin, usable once per run)
      --unpacker <tool>   force the pak backend for .pak extraction in unpack / mods extract ("repak"|"unrealpak"; default: repak)
      --force             with setup data / all: force re-extract (overwrite) of game data; pack/merge: bypass merge safety errors (incl. payload conflicts); mods meta: overwrite existing .modinfo.json/.readme.md sidecars;
                          mods extract <names>: overwrite a locally patched extracted mod
      --force-uassets     pack/merge only: same as --force, but ONLY for cooked asset binaries (.uasset/.uexp/.ubulk/.umap/.upk) - no uasset merging exists yet, so the later mod's asset wins
      --fresh             with imc mods (list / search / update): ignore caches, refetch (list + per-repo modinfo/readme/merged repo list); with imc data / imc game updates: also refetch the steamcmd game-update check
      --simple            with bare imc mods update ONLY: print just the mods with updates available (warnings show too); "No updates available" when none; rejected with named mods / list / search
  -f, --filter <f>        with imc mods / repack / unpack: AND-filter the results or operands (repeatable, no search term needed);
                          field:value with name|author|version|week|compatibility|imageURL|readmeURL|description|files|filetype|id|any|all|*
                          comma = OR across fields ("name,readme:cave"); "/re/" or "/re/i" = regex (bad flags/syntax is a hard error,
                          never a plain term); a bare value is another name+description term; empty value = no-op;
                          "id:<owner>/<file>" (also gh:/git+) matches the constructed id first, then the entry id; on a positional
                          term/operand a regex needs a field prefix ("name:/re/") - a bare "/re/" there is a path, then an id, then fuzzy
      --files             with imc mods (list / search): also print every downloadable file of a mod (as ids)
      --edit [<id>]       repack: pause before EXMOD patching; writes E:\TEMP_icarus_mods\build\.cache\edits\prompt.<id> and waits for
                          PRESS ANY KEY (e = edit in with AI: pick from opencode|opencode mini|baio|claude|codex|agy|aider|goose; ESC/Ctrl+C cancels),
                          files E:\TEMP_icarus_mods\build\.cache\edits\continue.<id> / E:\TEMP_icarus_mods\build\.cache\edits\cancel.<id>.
                          <id> (12 hex) reuses an existing prompt.<id> and skips straight to the wait
      --editid <setid>    repack: ENFORCE the edit session id (never regenerated; the value must be 12 hex or the run errors).
                          A watcher tool can pre-create E:\TEMP_icarus_mods\build\.cache\edits\continue.<setid> /
                          E:\TEMP_icarus_mods\build\.cache\edits\cancel.<setid> before the run; EXISTING signal files are not cleared - stale ones resolve the pause.

Repack mod(s) - information:
  EXMODs applied and merged in input order.
  Default out: E:\TEMP_icarus_mods\build\.cache\repacked (config pak_output_dir, relative = under app_temp_dir)
  Merge of several mods: fixed pack name "IMC_Merged_Mod_P.pak" (an --out <file>.pak is used verbatim and its base name is reflected in the merged EXMOD + .md list).
  --out/-o also works for mods download / mods extract / unpack (output root dir). NOTE: files saved to a CUSTOM download dir are not
  auto-discovered by name (name resolution only scans the config downloads dir) - extract/pack them via their archive PATH instead.
  --modlist <file> ADDS mod inputs to the positional list (repeatable, expanded at its command-line position; a bare "-" operand means the same stdin list):
  plain text one mod per line, or a merged .EXMOD (Mods[] Rank order); "-" = stdin, usable once per run.
  <mod> variations: bare name ("Teleporter" = extracted dir) | path to file.pak/.exmodz/.zip | bare archive name found in downloads
  ... bare name as last try also matches a downloaded *.modinfo.json (exact base or mods[0].name) -> "<base>.exmodz"/"<base>.pak"/"<base>_P.pak"/"<base>.zip"
  (e.g. "Donovan's More Points" -> MorePoints.EXMODZ)

Filters (imc mods / repack / unpack):
  -f, --filter <f>      repeatable; every filter is ANDed with the others AND with the "<search term>" (a filter needs no term).
    <field>:<value>     name, author, version, week (or compatibility), imageURL, readmeURL, description, files, filetype, id,
                        any (aliases: all, *) = every field at once. Comma = OR inside ONE filter: "name,readme:cave".
    <value>             case-insensitive substring; "/re/" or "/re/i" = regex (invalid flags or syntax is a hard error, never a
                        plain term). A value with NO known field prefix is just another search term over name + description
                        (fuzzy) - so -f works without a positional term.
    files:              matches the WHOLE file URL; filetype: matches the files{} KEY (exmodz/pak/zip/...).
    id:<id>             constructed "<owner>/<file-stem>" (and "<owner>/<repo>[/<dirs>]/<file-stem>") first, then the entry id;
                        gh:/git+ are aliases. Trailing "#<branch>" and "@<qualifier>" (must come LAST): "@w<n>" = week n,
                        "@all" = All-week mods or the current content week, "@<version>" = that version, an empty "@" = no
                        filter. Operand/term order: URL -> field-prefixed regex ("name:/re/") -> path -> id -> fuzzy; a bare
                        "/re/" on an operand is a PATH, never a regex.
    --files             with imc mods (list / search): list every container of a mod as "<mod-id>/<files-key>".

Config file:
  Trying to load config store first: E:\TEMP_icarus_mods\build\config.json
  Second: C:\Users\nabil\.config\icarus-mod-cli\config.json
  See `imc config` for details.

Adding your own mods repo (public repo list):
  Comment at https://gist.github.com/BananaAcid/5dc703c5cf73a41291bdcee400a8ca38
  containing a line like REPO->https://github.com/<user>/<mod-repo> (the next space ends
  the URL). The repo must provide a modinfo.json or toolinfo.json. Repo URLs are picked
  up from the gist comments - setup/repos and "imc mods" list them like any other repo.

Content Update:
  Current content update week: w260 (w1 = Fri 2021-12-10)
```
