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
> `imc mods extract`. `imc unpack` is the raw extractor for inspecting a mod's original content, not
> the mod-manager extract (`imc mods extract` gives you the mod imc packs/repacks from).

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
report (informational), the pak tool (repak, or UnrealPak when `pak_tool="unrealpak"`), the UE4SS
core, game data, specs, `registry.json`, repo sources, the modinfo cache, `migrate`, then `mergeoptions`; it finishes
with the informational `rclone`, `opencode`, `wiki`, `autocomplete` then `nxm-handler` reports (the
last one never registers `nxm://`; it only explains what the opt-in `imc setup nxm-handler` is good
for and how to install it; the `autocomplete` report only prints the `imc setup autocomplete
<shell>|all` hint and never edits rc/profile files; `duckcli` is not run by `setup all`). It exits `0` when every step is
usable and `3` otherwise - the same failure code as a failed pack. It ends by naming the only target
it did not trigger: the unselected pak tool. In the final reports an installed `rclone` / OpenCode (or
another AI harness) prints a short status, and a missing one prints the full instructions (why
rclone makes `imc deploy` much faster, just works, and how to install it - including `imc setup
rclone now`, which downloads the pinned binary into `rclone_dir`; `imc setup rclone` alone prints the
same info and never installs); the
`wiki` report is info-only and prints `imc setup wiki [--force]` without downloading anything.

Each step is also callable on its own:

```powershell
imc setup imc-handler           # register imc:// links to `imc mods download` (per user)
imc setup imc-handler --dry-run # show the registry/.desktop plan without changing anything
imc setup imc-handler --unregister  # remove only imc's own registration
imc setup nxm-handler           # OPT-IN: register nxm:// links (replaces Vortex/Mod Organizer); never run by setup all
imc setup nxm-handler "YOUR_NEXUS_API_KEY"  # register + save the token to config nexusmods_apikey (never echoed/backed up)
imc setup nxm-handler --dry-run # show the nxm:// registration/restore-file/token plan without changing anything
imc setup nxm-handler --unregister  # remove imc's nxm:// registration, clear nexusmods_apikey, restore any saved previous handler (and re-enable Vortex's own nxm handling when it was Vortex)
imc setup 7zip                  # external 7-Zip (tried first for 7z archives; embedded 7z wasm fallback)
imc setup repak                 # default pak tool
imc setup repak --check         # read-only: installed repak vs the pinned release (exit 0 match, 3 mismatch)
imc setup repak --force         # remove and re-download the pinned repak (recover a broken/outdated binary)
                                # --check and --force are separate runs (combining them is refused)
imc setup uassetapi             # report the cooked-asset backend this build has (no install; also an informational step in setup all; --ue5 builds include UE5 support)
imc setup unrealpak             # fallback pak tool (primary when pak_tool="unrealpak")
imc setup ue4ss                 # UE4SS v4 core status + manual install/uninstall help (writes nothing)
imc setup ue4ss latest          # install / repair the latest GitHub release (backup first; unmanaged needs --force)
imc setup ue4ss 4.0.0           # install / repair a specific version (unknown -> exit 1 listing available)
imc setup ue4ss latest --force  # also back up and replace an unmanaged or partial v4 install
imc setup ue4ss --pin           # pin the installed version (latest when none is installed)
imc setup ue4ss 4.0.0 --pin     # install that version and pin it in ue4ss_core_version
imc setup ue4ss --unpin         # clear the pin and install latest (or the given version)
imc setup ue4ss --uninstall     # remove the IMC-managed UE4SS core (keeps user mods + player settings)
imc setup ue4ss --force --uninstall  # also remove an unmanaged or partial v4 install
imc setup ue4ss --json          # streamed {"steps":[ {"ok":true,"error":null,"name":"ue4ss","details":[...]} ]} document + ok/error + summary (target extras, total, warnings)
imc setup data                  # prepare the game-data cache (leaves a full dump unless a current one exists)
imc setup data --force          # recovery: ALWAYS unpack the complete game data (direct mode bypassed)
imc setup specs                 # write the EXMOD specification to the temp dir
imc setup registry.json         # write a demo local registry at the selected config base
imc setup repos                 # update the repo source snapshots
imc setup mods                  # reset the modinfo cache and refetch every repo's modinfo
imc setup migrate               # copy IMM's Extracted_Mods/TempDownload into the local dirs
imc setup mergeoptions          # build IMM Merge Options as ordinary EXMOD mods
imc setup opencode              # print OpenCode availability/versions + local install state + instructions (never installs)
imc setup opencode now          # install the pinned internal OpenCode copy into opencode_dir + functional check
imc setup opencode now --latest # install the newest stable OpenCode release instead of the pin
imc setup opencode now --force  # remove and re-download the internal OpenCode copy
imc setup rclone                # print rclone install/why instructions (recommended deploy upload helper; never installs)
imc setup rclone now            # download the pinned rclone release into rclone_dir (reused by imc deploy; cached copy)
imc setup duckcli               # print Cyberduck CLI (duck) fallback instructions (never installs; not part of setup all)
                                # direct setup rclone/duckcli always show the instructions; setup all runs rclone info-only (status when installed on PATH or in rclone_dir)
imc setup wiki                  # download the repo wiki into <app_temp_dir>\wiki for local help docs (reuses an existing copy)
imc setup wiki --force          # refresh the local wiki from GitHub (failure leaves the existing copy untouched)
imc setup autocomplete          # install completions for the default shell (Windows: powershell; elsewhere $SHELL, else bash)
imc setup autocomplete all      # install completions for every supported shell on this OS
imc setup autocomplete bash     # one shell: bash | zsh | fish | pwsh | powershell (5.1, Windows only)
                                # re-run setup autocomplete after an imc update: installed scripts embed a snapshot of the completion spec
imc setup autocomplete --show bash > imc.bash   # print only the rendered script (no install, no --json)
```

Every `imc setup <target>` (including `setup all`) accepts `--json`: stdout is one valid JSON
document streamed as `{"steps": [` with one `{"ok":<bool>,"error":<null|["abort","<KEY>","<msg>"]>,"name":"<step>","details":["..."]}`
row per finished step (`details` is the string list of human lines logged while that step ran,
same text as stderr), `,` lines between rows, then closing `ok`/`error` and
`"summary":` followed by the compact summary object on its own line
`{"...targetFields","target":"<target>","total":<steps>,"warnings":[...]}`
(`engine` in the summary for `setup all`; on failure the summary `error` is the abort triplet such as
`["abort","SETUP_SPECS_FAILED","…"]` and the same non-zero exit code is kept). The summary line parses independently, and the whole
stdout also parses as one JSON object. See
[`JSONOUTPUT.README.md`](JSONOUTPUT.README.md).

`setup migrate` also writes missing `.modinfo.json` sidecars. `setup mergeoptions` registers its
generated `mergeoptions_repo.json` in the local registry, so the options list like any other mod.

The local registry (`registry.json`) takes repo URLs with a type. A plain folder is a repo too
(`lrp` = Local Repository Path), and two placeholders keep the file portable:

```json
{ "schemaVersion": 1,
  "repos": [
    { "url": "https://github.com/DonovanMods/Icarus-Mods", "type": "mij" },
    { "url": "<imc:converted>", "type": "lrp" },
    { "url": "<imc:packed>",    "type": "lrp" }
  ] }
```

`<imc:KEY>` is a config `*_dir` key (`<imc:downloads>` = `downloads_dir`, `app_temp` = the temp
root); `<env:NAME>` is an environment variable. Both work inside a longer URL and a missing value
skips that entry with a warning. A relative path anchors on the folder `registry.json` lives in.

The file is picked up by the default `lrf` entry in `config.registries`:

```json
{ "registries": [
  { "type": "lrf", "url": "./registry.json", "name": "Local Registry File" }
] }
```

`config.registries` is an ordered array of `{type, url, name}` entries (multiple entries per type
allowed; array order is setup/display order). A store value replaces the bundled list wholesale, so
add/remove/reorder entries to control which sources are active; `[]` disables every registry.

To cook assets for a UE5 game build, select the embedded UAssetAPI backend for one run (a JSON
overlay, never persisted). Nothing needs installing. Compiled release builds omit the embedded
bundle (the game is still UE4.27); a maintainer rebuild with `builder/build_bun.mjs --ue5` bakes it
in, otherwise point `UASSET_WASM2_BIN` at a prebuilt sidecar:

```powershell
'{ "asset_backend": "uassetapi" }' | Set-Content .\uassetapi.json
imc -c .\uassetapi.json status          # shows the backend and the highest engine it can write
imc -c .\uassetapi.json --modlist mods.txt --week --deploy
```

`archive_backend` selects how 7z archives (and 7z envelopes) are read/written: `"wasm"` (default)
tries native 7-Zip first and falls back to the embedded 7z wasm module when 7-Zip is missing or
fails, and
`"native"` uses the external 7-Zip ladder only. Zip envelopes use `Bun.Archive` in wasm mode and
the platform ZIP tools in native mode. Force the external tools for one run:

```powershell
'{ "archive_backend": "native" }' | Set-Content .\native.json
imc -c .\native.json unpack MyMod.MODPACKZ
```

## 1. Look at the install

```powershell
imc config                 # every setting + its description (paths, dirs, AI agents)
imc config --json          # the same settings + resolved gameMods/permissiblePath (top-level)
imc config --descriptions  # just key -> description (add --json for a JSON map)
imc config --initial       # the original bundled package.json defaults
imc config "*path*"        # search keys and values only (substring, or * / ? glob); no match hints a glob
imc config apikey --json   # matching keys/values only, secret values masked as ***
imc config set debug true  # set a package.json config key in the user store (JSON value: bool/num/null/array/object, quote strings; kept even if equal to default)
imc config set mod_id_owner '"alice"'   # string values are JSON too (double-quoted)
imc config reset debug     # remove the key from the user store; restores the package.json default
imc week                   # current content update week, e.g. 260 (bare integer)
imc week --json            # {"week": "260"} (string)
imc status                 # offline verdict: needs a repack? needs a deploy? + engine/pak fingerprint
imc status --json          # {week, game, engine, extracted, pak, deployed, needsRepack, needsDeploy, assetBackend}
imc repos                  # where mod info comes from: url | repoType | registry
imc repos -s               # only the repo URLs, one per line (plain; not with --json)
imc repos --json           # {repos:[{url,type,typetitle,registries}], summary:{total}}
imc mods olympus           # also searches local folders registered as `lrp` (converted/packed)
imc data                   # cached game-data builds (weeks/build ids) + the depot section
imc data --json            # {week, update:{check,...}, data:[...], depots:[...]}
imc data --fresh           # also refetch the steamcmd game-update check
imc game updates           # installed vs available build (game + dedicated server)
imc game updates --json    # {week, cacheDir, cacheBuildIds, engine, apps:[...]}
imc -v                     # version
imc                        # no DO_SETUP trigger: full usage screen, exit 0
imc -h                     # CLI help: the command surface (one screen)
imc --help pack            # only the pack usage block (all continuation lines)
imc --help setup ue4ss     # one command row (`--help=setup ue4ss` works too)
imc --help --force         # only the --force option block
imc --help -f              # the -f/--filter option row + Filters reference
imc --help repack          # the bare `imc <mod> ...` (repack/merge) usage block

# AI help session (distinct from `imc -h`): write a path-aware prompt and pause.
# Press `e` to launch a configured AI; any other key closes the session.
imc help                   # alias: imc ai
imc help "why does my pack crash on load?"   # optional question: the AI answers it first
imc help --no-wait         # write prompt.<id> + prompt_data.json.<id>, then exit (no pause/AI)
imc help --json            # one session document; implies --no-wait
imc help --prompts         # prompt catalog: each prompt's purpose, placeholders, text + override files
imc help --prompts --json  # the same catalog as one machine-readable document
imc setup opencode         # print OpenCode availability/versions + local install state + instructions (never installs)
imc setup opencode now     # install a pinned internal OpenCode copy preconfigured for DeepSeek
imc setup opencode now --latest  # install the latest stable release instead of the pin

# Debug/edit a mod with the same AI: the help prompt hands off to the repack pause.
imc MyMod --edit           # press e to launch the agent; edit the extracted folder + .EXMOD
imc MyMod --out D:\work\out --json   # verify the edited mod before deploying

# any command accepts a JSON config overlay (deep-merged, never persisted)
imc -c D:\work\config.override.json data --json
```

The AI help prompt reads **local copies of the docs when they exist** (absolute paths next to the
app - and for the wiki, `<app_temp_dir>\wiki\index.md` first once downloaded with `imc setup wiki`)
and the GitHub URLs otherwise; it never inlines them, and it tells the AI to read `FAQ.README.md`
first. `imc help --json` reports the source actually used per document under `docs.*.source`
(`local` or `url`). Every prompt is a template in the packaged
`prompts.json`; a Config-Location `prompts.json` overrides it, and `imc help --prompts` documents
the placeholders. The prompt always adds the resolved `Icarus.log` paths (client/server install
and the UE per-user default, plus the newest backups) so the AI can diagnose a crash or two mods
fighting over the same rows; `.logs` in the JSON document lists them. Its `=== START ===` block
asks the AI to use its question tool (not plain text) for the a/b/c/d next-step choice and wait
for the answer; a supplied question is answered first.

`imc setup opencode` reports every OpenCode install found: the external CLI and the local internal
copy in `config.opencode_dir`, each with path and `-v` version when known (`OpenCode is installed
at <path> ...`; desktop bundle `opencode-cli.exe`, `opencode-cli` on PATH, or legacy `opencode`
verified with `-v` + semver - a desktop app without its CLI warns instead of probing the GUI
shim). Each install is listed once and the one `imc` uses (internal first) is marked ` - in use.`.
With either install present the full `OpenCode (free AI harness):` block is hidden and only the
short `Then set it up:` steps are printed (`/models`, `/connect`, `imc help` + `e`); with neither
it prints the full instructions including `to install now locally, use imc setup opencode now`.
`imc setup opencode now` downloads the pinned v2.5.1 release for the current OS/arch, installs it
as `<opencode_dir>\opencode.exe` (or `<opencode_dir>/opencode`) with `config\opencode.jsonc`
preconfigured for `opencode/deepseek-v4.1-flash-free`, verifies `-v`, proves config discovery
(`debug config --standalone` lists the internal config document with that model), then runs a
headless functional check (`run --standalone <prompt>`, no `--model`) with stdin ignored; `--latest`
ignores the pin and resolves the newest stable release from GitHub instead. Launching the internal
binary forces `--standalone` (unless the template already has `--standalone` or `--server`) and sets
`OPENCODE_CONFIG_DIR` to its config folder, so the local config applies to a private server instead
of the shared background service (never a global config). To try a custom harness without editing config, prepend
one with `IMC_HARNESS_CMD` (same `{name, detect, cmd}` entry shape; `detect` `true`/`false`/command):

```powershell
$env:IMC_HARNESS_CMD = '{"name":"MyAgent","detect":"myagent --version","cmd":"myagent --prompt {prompt}"}'
imc help --json
```

`imc config` is the authority for paths. The defaults used below are:

| what | default |
| --- | --- |
| app temp root | `<app_temp_dir>` (shipped default: `.cache` next to `imc`; explicit `null` = `.temp`) |
| downloads | `<app_temp_dir>\downloads` |
| extracted mods | `<app_temp_dir>\extracted` (`config.extracted_dir`) |
| raw unpacked mods | `<app_temp_dir>\extracted_raw` (`config.extracted_raw_dir`) |
| game-data cache | `<app_temp_dir>\game_data\<buildid>` |
| `--edit` handshake files | `<app_temp_dir>\edits` |
| converted mods | `<app_temp_dir>\converted\<modname>` |
| packed containers | `<app_temp_dir>\packed` |
| repacked paks | `<app_temp_dir>\repacked` |
| internal OpenCode | `<app_temp_dir>\opencode` (`config.opencode_dir`) |
| cached rclone | `<app_temp_dir>\rclone` (`config.rclone_dir`; `imc setup rclone now`; read by `imc deploy` after PATH) |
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

# fuzzy search by name/author, plus field: filters, exact id: (glob with *) and /regex/
imc mods "teleporter"
imc mods "laanp"
imc mods "name:/teleport/i"
imc mods "id:olympus*"                      # id: is EXACT; "*" is an anchored glob over the id
imc mods "modinfo:*272*"                    # "*" works in EVERY filter value (anchored glob)
imc mods -f "author:Jimk72" -f "week:260"   # ANDed filters, no search term needed
imc mods "cave" -f "name,readme:cave"       # comma = OR inside one filter
# NexusMods: search/listing is keyless; downloads need a free API key from
#   https://www.nexusmods.com/settings/api-keys
#   (set `nexusmods_apikey` in config, env IMC_NEXUSMODS_APIKEY, or `imc setup nxm-handler <token>`; masked as *** in `imc config`)
imc mods -f "registry:nmr"                  # the NexusMods list source (id or title)
imc mods download "nexus://icarus/429"
imc mods download "nxm://icarus/mods/429/files/3565?key=…&expires=…"  # setup nxm-handler link form (opt-in); pair never stored/echoed
imc mods download "nxm://stardewvalley/mods/42/files/9?key=…&expires=…"  # valid non-Icarus link (not icarus: other game or foreign host): forwarded raw to the previous nxm:// handler cached by setup nxm-handler (needs its restore file; never resolved as a mod)
# Free-account NexusMods download: open a visible Chrome/Edge/Firefox window, log in once in the
# dedicated profile, click Vortex / "Mod manager download"; imc captures the link, closes the
# browser and downloads. Never headless; Windows + Linux only. Without --nexusmods-allow-open the
# item fails with an error naming the flag and the run exits 1/2 by the usual rules.
# After "Opening NexusMods in <Browser>: <url>" stderr prints a short expected-action block
# (log in, click "Mod manager download"/Vortex, capture/cancel hint); --debug reports ignored
# browser links (redacted) as "ignored browser link: <reason> - <link>".
imc mods download "nexus://icarus/429" --nexusmods-allow-open
imc mods download "nexus://icarus/294@file:1987" --nexusmods-allow-open   # exact Nexus file id
imc mods download "nexus://icarus/294@file:*standalone*" -n              # first current name match
imc mods download "nexus://icarus/338@type:zip" -n                        # unique extension/type
# browser choice: config nexusmods_browser = auto (default: Chrome, Edge, Firefox) | chrome | edge | firefox
# forwarded-only nxm:// handler window auto-close: config nxm_forward_timeout = "mm:ss" (default "00:04" = 4s)
# Nexus downloads save under a meaningful mod filename + canonical archive extension (.7z/.zip/.pak/.EXMOD),
# not the opaque CDN UUID path; Content-Disposition / file metadata / archive sniffing fill in the name.
imc mods "teleporter" -f "repotype:ModInfo" # GitHub ModInfo repositories (parser id or title)
imc mods "SalJam55/SalJam_SuperTeslaCoil" --readme  # the mod's own readmeURL section
imc mods "teleporter" --image                       # inline Kitty/Sixel image under each matched row (text only; -i = short alias)

# download by name, stable id, per-file id or URL
imc mods download Jimk72/Jimk_Teleporter
imc mods download laanp/laanp-RealLevels
imc mods download "https://example.com/mods/SomeMod.EXMODZ"
imc mods download Jimk_Teleporter --out D:\mods\downloads
imc mods download Jimk_Teleporter laanp-RealLevels --json  # streamed {"mods":[ row, row ]} document + summary (see JSONOUTPUT.README.md)
imc mods download "imc://download/Some_Mod"                  # the setup imc-handler link form
imc mods download "imc://https//host/modpack.zip"            # a page's IMC button (browser form)

# fetch one exact GitHub release asset (instead of the rolling file URL)
imc mods download "SalJam_Workshop_Deployables@asset:123456789"
imc mods download "SomeMod@release:IcarusExmodz"

# filter by version (trailing, must come last): exact, glob, or ^ = that version and above
imc mods search "SomeMod@2.2"
imc mods download "SomeMod@2.*"
imc mods update "SomeMod@^2.2"

# handler triggers: URI contains "modpack" or ends ?modpack/#modpack -> modpack handling
#   (.MODPACKZ repacks + deploys, 7z or legacy zip; ordinary merged archives deploy directly)
# URI ends ?modpak/#modpak or name ends .modpak7z/.modpakz -> direct deploy (suffix stripped)
# a downloaded modpack/merged mod asks once (interactive): single target
#   "Deploy it now to <game|gameserver> or download [Y/d]" (Enter = deploy),
#   both targets "Deploy it now to Game/Server or download only [G/s/d]" (G/Enter game, s server, d no)
# non-interactive runs only print: imc pack "<archive>" --deploy  (or: imc deploy "<archive>")
# a ready-made merged pack (IMC_Merged_Mod_P.pak inside) needs no merge
# a name like "Icarus server modpack - w262.7z" reports its compat week (and
# cautions when it differs from the current game build)

# no names = list what is already downloaded (local only)
imc mods download
imc mods download --json
imc mods download -f "name:teleporter"

# extract downloaded mod(s) into the extracted dir
imc mods extract Jimk_Teleporter
imc mods extract laanp-RealLevels --unpacker repak
imc mods extract Jimk_Teleporter laanp-RealLevels --json  # streamed {"mods":[ row, row ]} document + summary
imc mods extract "D:\mods\MyOwnMod.zip" --out D:\work\extracted
imc mods extract "https://example.com/mods/SomeMod.EXMODZ"

# no names = list extracted mods (marks locally patched ones with a "+<n>" build counter)
imc mods extract
imc mods extract --json

# back-fill metadata sidecars from the repo caches
imc mods meta all --fresh
imc mods meta "Jimk_Teleporter" --force
imc mods meta --json
```

`imc mods extract` unpacks the mod-manager way (`.EXMODZ`, `.MODPACKZ` (7z; legacy zip sniffed), `.MODPAK7z`, `.MODPAKZ`, `.pak`, bundles) into the
`extracted_dir` layout a repack uses. UE4SS component folders are normalized to
`ue4ss/Mods/<Name>/` (old `ue4ss/<Name>/` accepted on read). Extracted trees never contain
loader/framework files
(`dwmapi.dll`, `UE4SS.dll`, `UE4SS-settings.ini`, `UE4SS.log`, `mods.txt`, `*.dmp`,
`UE4SS_SDK_Backends/`), except under `data/` and `_imc/`. Bundle child folders lose the `NN_`
prefix only when unique and non-colliding; duplicates stay separate (`01_Teleporter/`,
`02_Teleporter/`) and are never merged. Use `imc unpack <mod>` only to inspect the raw contents:

```powershell
imc unpack Jimk_Teleporter --out D:\work\teleporter-raw
imc unpack "D:\downloads\SomeMod_P.pak" --unpacker unrealpak
```

`unpack` always writes a folder (a `.pak` target is a usage error) and prints the folder path on
success. Without `--out` it defaults to `<extracted_raw_dir>\<bare mod name>` (`config.extracted_raw_dir`,
shipped default `<app_temp_dir>\extracted_raw`), separate from the `extracted_dir` that `mods extract`
and repacking use. A bare archive name is looked up in the downloads dir; a path or URL is used as
given.

### NexusMods file selectors

Append one trailing selector to a Nexus link operand (`nexus://` marker or short `nxm://` link) to
pick the file directly. Quote the link in the shell; `--nexusmods-allow-open` (`-n`) only opens the
browser when the API refuses a free-account download, and it then expects you to click the selected
file. A selector cannot be combined with a full `nxm://.../files/<fid>` link that already names a
file; a link with no selector on a multi-file mod opens the Files tab so you can click any file.
The same selectors work on repack/pack link operands (`imc "nexus://icarus/294@file:1987"`,
`imc pack ...`); a foreign-domain `nxm://` link is an error there and is never forwarded.

| example link | selector | effect |
| --- | --- | --- |
| `nexus://icarus/294@file:1987` | exact file id | Downloads Nexus file **1987** of mod 294 (archived/old rows allowed; an unknown id errors listing the available files). |
| `nexus://icarus/294@file:*standalone*` | filename glob | Picks the **first current** file (`category` not `ARCHIVED`/`OLD_VERSION`) whose name matches `*standalone*` (case-insensitive `*` glob, API order; first match wins; no match errors listing the current files). |
| `nexus://icarus/338@type:zip` | unique type/extension | Picks the **unique current** file whose extension/type is `zip` (exact, case-insensitive; two current `zip` files are an ambiguity error naming both; none errors listing what is available; never a GitHub release asset). |

```powershell
# free account: -n opens the browser for the click; API/premium downloads use the same selector directly
imc mods download "nexus://icarus/294@file:1987" --nexusmods-allow-open   # exact Nexus file id 1987
imc mods download "nexus://icarus/294@file:*standalone*" -n              # first current name match
imc mods download "nexus://icarus/338@type:zip" -n                        # unique extension/type
imc mods update "nexus://icarus/338@file:*manager*" -n                    # same selectors on online update
```

### Keep mods current

```powershell
imc mods update                 # compare installed mods with the repos (header = repo id)
imc mods update --names         # same, with the human mod name as the header
imc mods update --simple        # only mods with an update/warning (same: -s)
imc mods update --json          # full compare document
imc mods update --json --simple # same document, filtered to updates/warnings
imc mods update all             # re-download every mod with an update (download lines + summary only)
imc mods update all --nexusmods-allow-open   # free-account NexusMods: visible browser click (Windows/Linux)
imc mods update "nexusmods/294@type:zip" -n  # named update + selector + browser fallback
imc mods update "*" --json      # same, machine-readable
imc mods update Jimk_Teleporter # show old version, re-download, show new version
imc mods update Jimk_Teleporter laanp-RealLevels --json  # streamed {"mods":[ row, row ]} document + summary

# keep a mod on its current files: pin it (skipped by update / update all)
imc mods pin SalJam_Workshop_Deployables
imc mods pin --permanent SalJam_Workshop_Deployables  # also move+rename into downloads\_pinned
imc mods pin --json                        # list the pin store (update-only vs permanent)
imc mods download                          # local listing marks pinned rows
imc mods update "SalJam_Workshop_Deployables@asset:123456789"  # one-shot override of the pin
imc mods unpin SalJam_Workshop_Deployables  # restores files moved by a permanent pin
```

`mods update all` re-downloads archives into the downloads store; it does **not** re-extract them,
and it prints no comparison list (only the `[Update]`-marked download lines and the final `[Update]` summary; run
bare `mods update` to see the compare report). Follow it with `imc mods extract <updated names>`
before repacking. `--simple`/`-s` is only valid on the bare `mods update`, a mods listing (where it
hides the `file:`/`modinfo:`/`repo:` columns) or the repo list (`imc repos` / `imc mods list`, where
it prints only the URLs); `--names` works on bare update only (never on `all`/`"*"` or a named
update).
Pinned mods are skipped and reported under `summary.pinned` / `summary.pinnedMods` in the
update-all JSON. The `--json` document streams compare rows as they finish (the stream opens before
downloads so human progress lines stay on stderr) and closes with `summary` carrying `total`
(expanded targets) plus the update-all counts.
On NexusMods a **free account** cannot download directly through the API: pass
`--nexusmods-allow-open` (`-n`) to open a visible Chrome/Edge/Firefox window on the file page and
click Vortex / "Mod manager download" once imc has opened it; without the flag that item fails with
an error naming the flag, the other updates continue, and the exit code is `1` (all failed) / `2`
(partial). `mods update all` remembers a `@file:<glob>` / `@type:<value>` selection in the sidecar
(`nexusFileGlob` / `nexusFileType`) and re-resolves it against the new version's file list instead
of reusing a stale file id. `--json` adds `browserOpened` / `browserOpenedMods` to the `summary`
of the `all`/`*` document only when at least one download used the browser; per-name success records may add
`browserOpened: true` and `fileId`.

## 3. Convert a whole-file mod

`imc convert` is for mods that ship **whole table dumps** or a changed cooked asset pair. It reads
the mod's own files, diffs them against a provable game-data base, and writes the smallest faithful
EXMOD-compatible mod (the default `--format auto`) or CrystalFerrai `.patch` folder. The output is a
complete mod: `UI/`, cooked assets, config JSON and every other file the delta does not replace is
copied along verbatim. A table it cannot prove is refused with the first difference - it never
guesses.

`laanp-RealLevels` is a real example that converts cleanly (it ships a full
`D_CharacterGrowth.json` dump):

```powershell
# the mod declares no week, so name the base week explicitly
imc convert laanp-RealLevels --week 260

# same thing with a chosen output folder
imc convert laanp-RealLevels --week 260 --out D:\work\RealLevels-patch

# owner-qualified identity for the emitted EXMOD / mod.info (id defaults to the derived name)
imc convert laanp-RealLevels --week 260 --id "myteam/RealLevels"
```

With no `--out`, the result lands in `<app_temp_dir>\converted\laanp-RealLevels` (the `converted_dir`
config key) together with `convert-report.md`. The report names every target and every refusal.

### Choosing the game-data base

Highest priority first:

```powershell
# an already-present depot (listing number from `imc data`/the printed listing, or a folder)
imc convert laanp-RealLevels --depot 1
imc convert laanp-RealLevels --depot "C:\steamcmd\steamapps\content\app_1149460\depot_1149461"

# a cached content week (depot_w<n>[-k] first, then <app_temp_dir>\game_data\<buildid>)
imc convert laanp-RealLevels --week 260

# let imc run steamcmd for the exact build (needs an interactive terminal; kept in depots_dir)
imc convert laanp-RealLevels --manifest 1234567890123456789 --steam-user yourname

# prepare/refresh the installed cache first (--fresh stays in direct mode: marker + needed tables)
imc convert laanp-RealLevels --fresh

# no flag at all: the installed build is the base (unproven -> forward diff)
imc convert laanp-RealLevels
```

`--depot` wins over every cache; `--week` and `--depot` are mutually exclusive. If the mod declares a
week that is not cached, `imc data` shows what is available; the run prints a loud warning and uses
the installed build, or download the exact build with `--manifest` (or download it yourself and pass
`--depot`). `imc setup data --week <n>` unpacks a stored depot's tables into the data cache first.

### Author intent vs two-way (`--diff`)

A base is **proven** when it is an explicit `--depot`/`--manifest`, or its week matches the mod's
declared week. The default `auto` uses the historical two-way diff only for a proven base and the
author-intent `forward` diff otherwise:

```powershell
# default auto: 2way for a proven base, forward for the installed/unmatched one
imc convert laanp-RealLevels --week 260

# force author intent: never remove a base-only row/field, emit nested leaf ops,
# and if the mod ships an .EXMOD emit only the rows that spec names
imc convert laanp-RealLevels --week 260 --diff forward

# force the historical two-way diff: whole-field ops and row removals
imc convert laanp-RealLevels --week 260 --diff 2way
```

`forward` is the safe default for an old whole-table dump: new game rows/keys the dump predates are
kept, so the conversion cannot delete content the author never saw. `convert-report.md` and `--json`
record the resolved policy as `diff`.

`--fresh` prepares/refreshes the installed cache; it is ignored when `--depot` supplies the base. In
the default direct mode that cache is a marker plus only the tables already needed (extracted from
`data.pak` on demand), not a full dump. For a full dump run a plain `imc setup data` (a current dump
is reused, otherwise every table is unpacked), or `imc setup data --force` (always re-dumps, even in
direct mode), or set `use_data_directly=false` and run `imc setup data`, or pass an unpacked
`Data\data.pak` tree with `--depot`. A `--depot` root with `data.pak` also matches the asset half;
a table-only base warns once that assets fall back to the installed game paks.

`--force` never selects a base and never invents values: it only lets a run continue through clashes
(skipped + warning).

### Re-check or emit an EXMOD

```powershell
# re-run the self-check on an existing converted folder; writes nothing
imc convert laanp-RealLevels --week 260 --verify D:\work\RealLevels

# the default auto: a real EXMOD mod when every table is expressible, else the flat
# CrystalFerrai folder (mod.info + *.patch + info-only <mod>.EXMOD; never overwritten)
imc convert laanp-RealLevels --week 260 --out D:\work\RealLevels

# force the flat CrystalFerrai folder (an asset without a faithful Actor delta is
# copied verbatim instead of refused)
imc convert laanp-RealLevels --week 260 --format patch --out D:\work\RealLevels-patch

# always EXMOD instead of a CrystalFerrai patch (never a mod.info; assets ride along as
# payload; refuses only the removals a --diff 2way diff would emit)
imc convert laanp-RealLevels --week 260 --format exmod --out D:\work\RealLevels-exmod

# explicit --format auto: identical to the default (all-or-nothing, never a per-table mix)
imc convert laanp-RealLevels --week 260 --format auto --out D:\work\RealLevels-auto

# machine-readable report
imc convert laanp-RealLevels --week 260 --json
```

A pure EXMOD-compatible `auto` run (or `--format exmod`) writes one `<mod>.EXMOD` per expanded source
plus the payload (every non-table file, assets included); it never writes a `mod.info`. When a table
needs a patch - a `2way` removal, a `Defaults` change or an unprovable table - `auto` switches the
WHOLE table half to the flat patch folder: `mod.info`, one `Items__D_Items.patch` per target (the
leading `data/` and the table `.json` are dropped; CF reads the document's `target`), and an
info-only `<mod>.EXMOD` whose `Rows` is just `EndOfMod` - the patches carry the delta, so replaying
the folder never applies a table twice. In both channels the source's own identity is carried into
the `.EXMOD` header and `mod.info` (spec → `mod.info` → `.modinfo.json` sidecar → name), and every
other file is copied verbatim; a table dump is never copied, because its delta replaces it.

If the source mod ships its own `.EXMOD`, its `File_Items` names are the author's declared delta. In
`--diff 2way` the run only warns (stderr, exit code unchanged) when the table diff disagrees with
that spec - e.g. a whole-table dump made against an older build. In `forward` the spec filters the
delta: rows it does not name are kept at the base value and named, rows it names that need no change
are noted. Picking the mod's build with `--week`/`--depot` is still the best fix.

`--verify` works for `patch`, `exmod` and `auto` output: it replays the tables and also checks every
expected payload file is present byte-for-byte. It exits `0` when everything verifies, `2` on a
mismatch (the message names the row, field or payload file) and `3` when the folder has no
convertible output. `--json` keeps stdout to the JSON document; the report files still land in the
output folder and each table target carries its `channel` (`exmod`/`patch`) under `--format auto`
(the default); a carried file is flagged `copied: true`.

### Review the converted output (`--edit`)

```powershell
imc convert laanp-RealLevels --week 260 --edit
```

The conversion runs first; the command then pauses **after the output and `convert-report.md` are
written**, so you (or the AI) review what was actually produced. The prompt carries the mod folder,
the output folder, the report path and the per-target table. It writes a prompt and a small handshake
protocol into `<app_temp_dir>\edits`:

| file | meaning |
| --- | --- |
| `prompt.<id>` | the full prompt (mod + output folder, report path, targets, base, depot guidance) |
| `prompt_data.json.<id>` | the same facts as JSON for tools (`output`, `targets`, `summary`) |
| `continue.<id>` | write it to continue; the file's text is printed as the review summary |
| `cancel.<id>` | write it to stop the review; the converted output is kept and the exit code is unchanged |

With no `--editid`, `<id>` is a random 12-hex id printed by the command. Pin it when an external
watcher needs to know the name up front:

```powershell
imc convert laanp-RealLevels --week 260 --edit --editid 0123456789ab
# from the folder that contains imc (default app_temp_dir), write the continue file:
Set-Content ".\.cache\edits\continue.0123456789ab" "checked: only RealLevels rows in the output"
```

If `app_temp_dir` / `edits_dir` is overridden, use the path printed by `imc config`.

Editing the source mod during this pause does **not** re-convert it (the files are already written).
To change the output, edit it and prove it with `imc convert <mod> --verify <outDir>`, or fix the
source and run `imc convert` again. In an interactive terminal `e` launches a configured AI harness,
`s` re-shows a hidden prompt, and ESC/Ctrl+C cancels (the output is kept). The repack pause
(`imc <mod> --edit`) is separate and still runs before the merge. The prompt is the `convert.prompt`
template (repack: `pack.prompt`) in the packaged `prompts.json`; a user `prompts.json` in a
Config-Location overrides it. `imc help --prompts` prints every prompt key, purpose and placeholder,
and the AI help prompt explains this edit handoff.

## 4. Pack, merge, deploy

Pack one mod:

```powershell
imc Jimk_Teleporter --deploy
imc Jimk_Teleporter --deploy --json   # streamed object mods rows + ok/error + summary:{pak, deployed, week, engine, modpack?, total, warnings}
```

A mod that is not available locally is downloaded from the online repos, extracted and packed
automatically (a true local miss only; ambiguous local matches, typed non-container paths and `-f`
filter misses never download; pinned constituents never auto-download a different version):

```powershell
imc "Some Nexus Mod"                        # missing locally -> downloaded from the repos + packed
imc "nexus://icarus/294@file:1987"          # link operand: online-only, selectors accepted
imc "Some Nexus Mod" --nexusmods-allow-open # free-account 403: allow the visible browser click
imc pack "nexus://icarus/294" --type exmod  # same fallback for container packs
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

Pack/merge output is structured into `[Mod  x/N] [ACTION]` and `[Pack] [ACTION]` lines with
indented continuation lines (`[SCRIPT]`, `[DATA]`, `[INFO]`, `[MODS]`). Colors appear only on an
interactive terminal (or with `FORCE_COLOR`); captured output is plain, and the plain layout is
identical with or without color.

The other action commands prefix every non-empty human output line with one `[Tag]` marker:

```text
imc Alpha --deploy
...
[Pack] [PAK] packed 3 file(s) (repak) -> D:\work\out\Alpha_P.pak
[Pack] [DEPLOY] Alpha_P.pak -> D:\Icarus\...\Paks\mods\Alpha_P.pak

imc deploy
[Deploy] Alpha_P.pak -> D:\Icarus\...\Paks\mods
[Deploy] finished OK - all 1 upload(s) succeeded

imc mods update all
[Update] [Mod 1/1] Downloading "Some Mod" (exmodz) from ... to ...\downloads\Some_Mod.EXMODZ
[Update] [Mod 1/1] Downloaded: ...\downloads\Some_Mod.EXMODZ

[Update] 3 checked, 1 update(s), 1 downloaded, 0 failed, 0 warning(s)

imc mods download "Some Mod" "Other Mod"
[Download] [Mod 1/2] Downloading "Some Mod" (exmodz) from ... to ...\downloads\Some_Mod.EXMODZ
[Download] [Mod 1/2] Downloaded: ...\downloads\Some_Mod.EXMODZ
[Download] [Mod 2/2] Downloading "Other Mod" (pak) from ... to ...\downloads\Other_Mod_P.pak
[Download] [Mod 2/2] Downloaded: ...\downloads\Other_Mod_P.pak

[Download] Downloaded mods: Some Mod, Other Mod

imc setup specs
[Setup] [specs] EXMOD file specification written to ...\app_temp\exmod-specs.md

imc convert ProbeMod --verify out\ProbeMod
[Convert] [Verify] 1 verified, 0 failed (out\ProbeMod)

imc pack --bogus          (stderr)
[Pack] [ERROR] Unknown flag: --bogus

imc mods extract ProbeMissing   (stderr)
[Extract] [ERROR] No downloaded file found for: ProbeMissing ...
```

`imc mods extract <names>` uses `[Extract]`, `imc mods download <names>` uses `[Download]` with a
per-mod `[Mod  i/N]` counter (`[Download] [Mod 1/2] ...`, padded to the width of `N`),
`imc mods update all`/`<names>` uses `[Update]` with the same counter on each downloaded item
(`[Update] [Mod 1/1] ...`; `all` counts update candidates, named counts operands; the closing
summary stays `[Update] ...`),
`imc convert` uses `[Convert]`, `imc convert --verify` uses `[Convert] [Verify]`,
`imc setup <target>` uses `[Setup] [<target>]`, and `imc setup all` logs each step as
`[Setup] [<step>]` with the closing `[Setup] [all]` line. Lines written to stderr as errors carry
an extra `[ERROR]` marker after the leading tag/sub: `[Tag] [ERROR] rest` or
`[Tag] [sub] [ERROR] rest` with `[ERROR]` and the message in bold bright red (convert's stderr
notes such as `base:`/`diff:` render as `[Convert] [ERROR] base: ...`; verify errors as
`[Convert] [Verify] [ERROR] ...`). Warning lines on stderr add `[WARNING]` in bold yellow
instead (`[Tag] [WARNING] rest`; e.g. `[Setup] [ue4ss] [WARNING] Kept player-modified ...`), with
a redundant `Warning: ` prefix dropped. Setup info-only blocks put `ℹ️` after the tags on the first
non-empty line with the message text bold cyan, e.g.
`[Setup] [autocomplete] ℹ️ shell completions are not installed by setup all - install them with: imc setup autocomplete <shell>|all`.
The markers are in the plain text (also captured/piped); their
colors come from the same gate as the pack log (per stream: stdout for logs, stderr for errors),
and `--json` output never carries them. Full table:
[`COMMANDS.README.md`](COMMANDS.README.md#human-output-markers).

Merge several mods into one pak (default name `IMC_Merged_Mod_P.pak`):

```powershell
imc Jimk_Teleporter laanp-RealLevels --out IMC_Merged_Mod_P.pak --deploy
imc Jimk_Teleporter laanp-RealLevels --out IMC_Merged_Mod_P.pak --deploy --json
```

Merge overlapping cooked assets instead of aborting (complete-or-refuse per asset):

```powershell
imc ModA ModB --merge-uassets --deploy
```

Pick the merge output mode with `--recoverable [mode]` (bare = auto; default is `minimal`):

```powershell
imc ModA ModB --recoverable exmod --out D:\work\IMC_Merged_Mod_P.pak  # merged rows + per-mod EXMOD rows
imc ModA ModB --recoverable mixed --out D:\work\IMC_Merged_Mod_P.pak  # full self-contained folders
imc ModA ModB --recoverable patch --out D:\work\IMC_Merged_Mod_P.pak  # + flat CF .patch set at the root
imc D:\work\IMC_Merged_Mod_P.pak --out D:\work\IMC_Merged_Mod_repack_P.pak  # adopts the input mode
imc D:\work\IMC_Merged_Mod_P.pak --recover-data-only --out D:\work\rows_P.pak  # rows-only replay
```

A default (`minimal`) merge re-resolves the mods from the store at repack time. `exmod` ships the
merged rows plus each constituent's shipped EXMOD rows under `_imc/`; `mixed` ships full
self-contained per-mod folders (spec/script/patch/payload) and rebuilds fully offline. `patch`
(explicit only) keeps the working merged pak and writes a flat CrystalFerrai patch set at the content
root - one `.patch` per changed table/asset, `mod.info`, an info-only merged spec, no `_imc/` - which
CF replays from a folder (the in-pak documents are inert, so nothing double-applies). `--recoverable
false` (or `none`) writes no recipe at all (the IMM-identical build). Tables that only exist as baked
payload are warned at pack time and marked `baked` in the recipe (see the `imc convert <mod>` hint).
With `mixed` the payload copy rides along in `_imc/`, so an offline repack reproduces it as-is (not
re-derived from the game dump); with `exmod` (no payload folder) such a table cannot be rebuilt
offline. See `COMMANDS.README.md` → *Merged output modes*.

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
imc deploy Alpha --target s3:bucket/mods --compress   # rclone first, duck fallback; 7z/zip bundle
imc deploy Alpha --target D:\backup --compress zip --with-path   # archive extracts at the game root
imc deploy Alpha --target D:\backup --with-path                   # uncompressed game-root layout under D:\backup
imc deploy Alpha --target D:\backup                              # pak in D:\backup, component in D:\backup\ue4ss\Mods\<Name>\
imc deploy Alpha --target D:\backup --json  # streamed {deployed:[row,...], ok, error, summary:{withPath, preset?, withUe4ss, name, readme, readmeDetailed, week, targets[], mods[], ue4ss[], errors[], total, core?, coreInclude?, engine?}}
imc deploy --compress 7z --with-path --name "Icarus server modpack - w<week>" --readme "<name>.md"
imc deploy --preset pak7z --name "Icarus server modpack - w<week>" --readme "<name>.md" --target D:\web  # .MODPAK7z (7z: .pak + ue4ss/ + readme) + <name>.MODPAK7z.md
imc deploy --preset pakz --name "Icarus server modpack - w<week>" --target D:\web    # zip variant .MODPAKZ
imc deploy Alpha --preset zip --target D:\backup    # = --compress zip (keeps .zip)
imc deploy Alpha --preset 7z --target D:\backup     # = --compress 7z (keeps .7z)
imc deploy Alpha --preset pak7z --compress zip --target D:\backup   # zip bytes named .MODPAK7z (--compress overrides format only)
imc deploy --preset pak7z --with-path --target D:\web               # modpak presets ignore --with-path (notice)
imc deploy Alpha --preset exmodz --target D:\backup    # zip archive named .EXMODZ (keeps --with-path)
imc deploy --preset exmodz --with-path --name "Icarus server modpack - w<week>" --target D:\web  # .EXMODZ game-root layout + nested .EXMOD
imc deploy Alpha --with-ue4ss                              # game target: core auto-installed/updated to latest, then components
imc deploy Alpha --target D:\backup --compress zip --with-ue4ss 4.0.0  # archive with the verified official core
imc deploy Alpha --target D:\backup --readme-detailed   # merged mod list with #-links + mod readmes + ⚠️ UE4SS notice
imc deploy MkHatersBags --target D:\Icarus\Content\Paks\Mods   # pak + <Win64>\ue4ss\Mods\MkHatersBags + core auto-install
imc deploy MkHatersBags --target D:\backup --compress zip --with-path  # paks + Icarus\Binaries\Win64\ue4ss\Mods\<Name>\
imc deploy BundleMod --target D:\backup --with-path             # bundle: root components + paks nested for the game root
imc deploy "D:\dist\Icarus server modpack - w264.MODPACKZ" --verbatim --target D:\web --readme "<name>.md"  # already packed file byte-for-byte + .MODPACKZ.md
imc deploy "D:\dist\Icarus server modpack - w264.MODPAK7z" --verbatim --target D:\web --readme "<name>.md"  # handler archive byte-for-byte + .MODPAK7z.md
```

`--preset pak7z` / `--preset pakz` build the **small handler-deployable archives**: `<name>.MODPAK7z`
(7z) or `<name>.MODPAKZ` (zip) holding the `.pak`(s), the carried `ue4ss/` component folders and
the readme; both presets ignore `--with-path` (with a notice). `--preset pak` is the default
behavior, `--preset 7z`/`zip` compress keeping `.7z`/`.zip`, and `--preset exmodz` compresses zip
with the `.EXMODZ` extension and keeps `--with-path` (nested game-root layout; the `.EXMOD` nests
beside the pak/readme). Every compressed deploy archive also carries a basic `.EXMOD`
(`IMC_Merged_Mod.EXMOD`, rows `EndOfMod`; `--name` overrides the identity base, e.g. `w265.EXMOD`;
sidecar author/version/week when present else `icarus-mod-cli`/`1.0`/`w<week>`) at the archive
root - except `exmodz` with `--with-path`. An explicit `--compress` overrides only the preset's
compression format while the `.MODPAK7z`/`.MODPAKZ`/`.EXMODZ` suffix is kept; invalid presets exit
`1`, and `--preset` is refused outside `imc pack`/`imc deploy`.

`imc deploy <file> --verbatim --target <dir|url> [--readme "<name>.md"]` uploads or copies one
already packed mod file (e.g. the built `.MODPACKZ` / `.MODPAK7z` / `.patch.7z`) byte-for-byte: no unpacking,
extraction, repacking or compression, exactly one direct regular-file operand, and it refuses
`--preset`, `--compress`, `--with-path`, `--with-ue4ss` and `--readme-detailed`. The file keeps its own
basename, or `--name <base>` renames it (extension kept; a default readme follows as
`<uploaded>.md`); a readme beside it (`<file>.md`, `<file>.readme.md`, `<file base>.readme.md`,
`<file base>.md`, then `.txt`/folder fallbacks) uploads as `<uploaded>.md` by default, or
`--readme "<template>"` names it (e.g. `<name>.md` -> `Icarus server modpack - w264.MODPACKZ.md`);
`--readme` only names a readme already beside the file (it cannot generate one) and errors if none
is found.

`imc deploy` resolves an existing `.pak` plus any carried UE4SS component folders per mod (typed
path → repacked + side components → extracted → downloads → online; a pure-UE4SS mod has no `.pak`
and still deploys), pairs `<pak>.readme.md` when present, and copies/uploads everything to every
target. No target means the configured game mods folder. Components copy to
`<Win64>\ue4ss\Mods\<Name>\` (or the `ModsFolderPath` from `UE4SS-settings.ini`) on the game target
or `<target>\ue4ss\Mods\<Name>\` for a local backup folder (`--with-path` nests to
`<target>\Icarus\Binaries\Win64\ue4ss\Mods\<Name>\`). Local component deploys mirror the source
folder: stale files and empty subfolders are removed (logged; `ue4ss[].removed` in JSON) while a
player `config.lua` is never pruned. The author's config is kept and a player `config.lua` is never
overwritten, `mods.txt` is never edited, C++ components warn `restart the game`, and a **local
game/gameserver target auto-installs/updates the core** before copying components: required version
= `--with-ue4ss` → container `core.version` → config pin `ue4ss_core_version` → `latest`. A matching
managed install logs `UE4SS enabled (<ver>)`; an unmanaged/partial install is refused (components
skipped, exit `2`, hint `imc setup ue4ss latest --force`). Remote targets never install the core
(without `--with-path` deploy prints the reminder; with `--with-path` the verified core files upload
to `Icarus/Binaries/Win64/...`). Deploying a bundle whose inner archives yield no `.pak`/component warns on
stderr and reports `mods[].skippedArchives`; deploy never repacks. `--compress [7z|zip]` bundles
the pak + components + readme; bare `--compress` prefers 7z when a 7-Zip binary or the embedded
7z wasm (`archive_backend="wasm"`, default) is available, otherwise zip, and the default
archive name drops
`.pak` and a trailing `_P` (`IMC_Merged_Mod_P.pak` → `IMC_Merged_Mod.7z`). `--with-path` (alias
`--withpath`; with or without `--compress`) uses the game-root layout: with `--compress` inside the archive, without it
nested under the target folder (remote and local non-game) - paks + readme under
`Icarus\Content\Paks\mods\`, components under `Icarus\Binaries\Win64\ue4ss\Mods\<Name>\`. Without
`--with-path` paks stay at the target root and components go to `ue4ss\Mods\<Name>\` (inside the
archive or next to the pak). The local game target keeps paks flat in the mods folder and
components in `<Win64>\ue4ss\Mods\<Name>\`. `--with-ue4ss [<version>]` includes the verified
official core (bare = `latest`; unknown versions exit `1` listing available releases): in archives
root (`dwmapi.dll` + `ue4ss\`) or game-root paths with `--with-path`, or the install zip layout;
uncompressed non-game targets receive it at their root (game-root with `--with-path`). `--name
<base>` renames the uploaded pak/archive; `--readme [<template>]` also uploads the readme as a
separate file (bare = `<basename>.md`). Both accept `<week>` and `<version>`; `--name` also
`<name>`/`<basename>` (the default base, the same resolver as `imc pack --name`), and `--readme`
also `<name>`, `<basename>` and `<ext>`. `--readme-detailed` generates the uploaded readme from the
merge-order `<pak base>.md` list (linked `[mod](#slug)` entries, duplicate suffixes) followed by each
mod's readme under `## <mod>` (headings demoted +2, missing readme = `_No readme found for this
mod._`; single-mod/pure-UE4SS artifacts get a synthesized one-entry list). The generated readme
carries the bold `**⚠️ UE4SS is required — current UE4SS core version: <v>.**` notice right below
the title (version = `--with-ue4ss` → container `core.version` → config pin → installed managed
core → `latest`) and, for 2+ mods, ends with the raw `<modpack ... />` tag after three newlines
(sidecar tag wins; else the 2+-constituent `.modpack.json` without `id`; config `add_modpack_tag:
false` omits the tag). It replaces the readme
source only, so naming/embedding (`--compress`, `--readme`, `--name`) is unchanged; `summary`
reports `readmeDetailed`. Target output and JSON redact `user:pass@`; compressed artifacts report their
writer `backend`/`durationMs` (and log `(backend <name>, <ms> ms)`), and extracted artifacts report
extraction `backend`/`durationMs` on the artifact row and log line. Archive/zip backend labels are
`7z-binary`, `7z-inbuild`, `zip-inbuild`, and `zip-native-<binary>` (native zip tools:
`zip-native-tar`, `zip-native-unzip`, `zip-native-bsdtar`, `zip-native-zip`). Exit codes:
`0` all, `1` none/usage, `2` partial. On `ftp(s)`/`dav(s)` rclone is tried first when installed
(a PATH copy first, then the cached copy in `rclone_dir`; `copy` for whole component/core folders
with `--transfers`/`--checkers`, `copyto` for paks/readmes,
`--size-only` skips files already equal on the remote so retried uploads continue with the missing
ones), then Cyberduck CLI (`duck -e overwrite --upload <dir>/ <folder> --parallel`) as the first
fallback, then native `curl` (folder uploads use parallel curl processes; curl PUTs always
overwrite and append-resume is never used). A failed remote upload waits 10 s then retries up to 10
times (`IMC_DEPLOY_RETRIES`, `IMC_DEPLOY_RETRY_DELAY_MS`, `IMC_DEPLOY_PARALLEL` tune retries, wait
and parallel connections; missing tools/unsupported schemes fail at once). Mapped cloud schemes
(`s3:`, `b2:`, `azure:`/`azureblob:`, `smb:`/`cifs:`, `swift:`, `gcs:`/`gs:`/`googlecloudstorage:`,
`qingstor:`, `onedrive:`, `dropbox:`, `drive:`/`googledrive:`, `pcloud:`, `mega:`) try rclone first
through an on-the-fly `:<backend>,...:` remote (URL `user:pass@` and query parameters become backend
options; `env_auth=true` when no credentials are given), then Cyberduck CLI (`duck`); unmapped
schemes use `duck` only. `imc setup duckcli` prints how to get duck; `imc setup rclone` prints
why/how to install the recommended rclone upload helper and `imc setup rclone now` downloads the
pinned copy into `rclone_dir`.

### Build a container instead of a pak (`imc pack`)

`imc pack` runs the same merge and writes a distributable archive; `--preset <name>` picks a
mod-manager format (type + container) and `--type` picks the serialization directly — one of the two
is required:

```powershell
imc pack Jimk_Teleporter --preset jkimm                # Jimk_Teleporter.EXMODZ (JimiK Icarus Mod Manager; alias exmod)
imc pack ModA ModB --preset cfimm                      # IMC_Merged_Mod.patch.zip (CrystalFerrai Icarus Mod Manager; alias patch)
imc pack MkHatersBags --preset slimm                   # MkHatersBags.bundle.zip (Starlink Icarus Mod Manager; alias bundle)
imc pack ModA --preset imcmm                           # ModA.MODPACKZ (IMC Mod CLI Mod Manager; alias modpack; 7z: 7-Zip first, embedded 7z wasm fallback)
imc pack ModA --preset jkimm --type mixed              # override only the type: mixed layout in an .EXMODZ envelope
imc pack ModA --preset imcmm --container zip           # override only the envelope: patch layout in a .zip
imc pack Jimk_Teleporter --type exmod                  # Jimk_Teleporter.EXMODZ (IMM-native)
imc pack Jimk_Teleporter --type mixed                  # Jimk_Teleporter.MODPACKZ (offline rebuild)
imc pack ModA ModB --type minimal --out D:\dist\       # D:\dist\IMC_Merged_Mod.MODPACKZ (recipe only)
imc pack ModA ModB --type patch --name "My Patch"      # My_Patch.patch.zip (CrystalFerrai set)
imc pack Jimk_Teleporter --type none --with-data       # payload + merged table dumps
imc pack ModA ModB --type exmod --out D:\dist\Merged.EXMODZ --json
imc pack ModA ModB --type exmod --id "myteam/MergedMod"  # owner-qualified EXMOD/mod.info id
imc pack ModA ModB --type mixed                        # IMC_Merged_Mod.MODPACKZ (7z; 7-Zip first, 7z wasm fallback; envelope-only)
imc pack ModA --type exmod --container zip             # ModA.zip (same exmod layout, plain zip envelope)
imc pack ModA --type patch --container patch7z --out D:\dist\ModA_patch.7z  # explicit file kept verbatim
imc pack MkHatersBags --type bundle                     # MkHatersBags.bundle.zip (root ue4ss/Mods/MkHatersBags/ + .bundle.json)
imc pack MkHatersBags "Other Mod" --type bundle --out D:\dist\   # D:\dist\IMC_Merged_Mod.bundle.zip (01_..., 02_..., root ue4ss/Mods/)
imc pack MkHatersBags --type exmod                      # MkHatersBags.EXMODZ with root ue4ss/Mods/MkHatersBags/...
imc pack ModA --type mixed --with-ue4ss                 # + verified latest UE4SS core zip in _ue4ss_install/
imc pack ModA --type exmod --with-ue4ss 4.0.0           # + extracted dwmapi.dll + ue4ss/ at the root
imc pack ModA --type mixed --with-path                  # components + core under Icarus/Binaries/Win64/...
imc pack "nexus://icarus/294@type:zip" --type exmod -n  # link operand + free-account browser click
imc pack MissingMod --type minimal                      # not local -> downloaded from the repos automatically
```

- **`--preset`** expands to a type + container pair (`jkimm`/`exmod` → `exmod`+`exmodz`,
  `cfimm`/`patch` → `patch`+`patchzip`, `slimm`/`bundle` → `bundle`+`bundlezip`, `imcmm`/`modpack` →
  `patch`+`modpackz` (a 7z `.MODPACKZ`); case-insensitive), then an explicit `--type` and/or `--container` overrides
  its own field and the usual pairing checks run on the result. An invalid preset or a preset outside
  `imc pack`/`imc deploy` exits `1`.
- **`exmod`** (`.EXMODZ`): payload under `<name>/` plus `Extracted Mods/<name>.EXMOD`, whose rows are
  regenerated by diffing the merged result against the current game base. Script/CF mods are fine —
  their effect is baked into those rows.
- **`mixed`** (`.MODPACKZ`): payload, the `.modpack.json` recipe and `_imc/<rank> <mod>/` rebuild
  sources (the only type that carries `*_Script.txt`); a repack rebuilds it offline.
- **`minimal`** (`.MODPACKZ`): payload + recipe (a repack re-resolves the mods from the store).
- **`none`** (`.MODPACKZ`): payload only; refuses with exit `3` when the merge touched tables unless
  `--with-data` ships the dumps.
- **`patch`** (`.patch.zip`): CrystalFerrai `mod.info` + one `*.patch` per changed table/asset + an
  info-only spec.
- **`bundle`** (`.bundle.zip`): unmerged per-mod archives numbered at the zip root
  (`01_<Name>.EXMODZ`/`.patch.zip`/`.MODPACKZ`/`.pak`; numbers are contiguous over emitted
  archives in rank order and pure-UE4SS records consume none, while manifest `mods[].order`
  stays `1..N`), UE4SS component folders at the root (`ue4ss/Mods/<Name>/...`), and `.bundle.json` written
  last. A pure-UE4SS input is folder-only (`mods[].type: "ue4ss"`, top-level `ue4ss[]`) and is not
  a merge contributor (1 data mod + 1 pure-UE4SS keeps the data mod's single-mod identity). A
  payload-only single-mod `.pak` input is copied byte-for-byte. Needs at least one archive or
  component (else exit `3`). `bundle` and `--container bundlezip` pair only with each other.
  Loader/framework files are never copied into components.
- **UE4SS components** of any input ship at `ue4ss/Mods/<Name>/...` (container root and bundle root;
  `Icarus/Binaries/Win64/ue4ss/Mods/<Name>/...` with `--with-path`; outside
  `Paks/`, `_imc/` and the EXMOD spec); differing same-name folders keep the first in rank order,
  warn, and appear under `--json` `conflicts`. A folder that is itself a component (directly
  contains `Scripts/*.lua` and/or `dlls/*.dll`) is a root component: zero payload, no `.EXMOD`
  synthesis (identity falls back to the folder name, and no `.EXMOD` is written inside the source),
  shipping as `ue4ss/Mods/<Name>/...`; excluded basenames `data`, `_imc`, `ue4ss`, `ue4ss mods`,
  `_ue4ss_install`, `UE4SS_SDK_Backends` and framework mod names are never components. With no
  components the output is unchanged. Old `ue4ss/<Name>/` input trees are still accepted on read.
- **`--with-ue4ss [<version>]`** includes the verified official UE4SS core (bare = `latest`; unknown
  versions exit `1` listing available releases). `exmod` puts the extracted core (`dwmapi.dll` +
  `ue4ss/**`) at the container root; `minimal`/`mixed`/`patch`/`bundle` put the release zip in
  `_ue4ss_install/<asset>`; `--with-path` places the extracted core under
  `Icarus/Binaries/Win64/...`. Recorded in the recipe/manifest and `--json` `core`.
- **⚠️ UE4SS notice**: the merged build's in-pak `readme.txt` (and the merge-order `<base>.md`)
  carries the bold `**⚠️ UE4SS is required — current UE4SS core version: <v>.**` line right below
  the header (version = `--with-ue4ss` → container `core.version` → config pin → installed managed
  core → `latest`), except `.modpack*` containers (`.MODPACKZ`), which stay exempt (Q6).
  EXMODZ containers have no content-root `readme.txt`.
- **`<modpack ... />` tag**: a plain-repack merge-order `<pak base>.md` (2+ mods, every mode) ends
  with the raw tag after three newlines: `<modpack version="..." createdAt="..." id="..."
  week="..." gameBuild="..." engine="..." packMode="..." />` (fixed attr order, empty attrs skipped,
  XML-escaped; no trailing newline). `deploy --readme-detailed` appends the same tag from the
  sidecar or, when absent, from a 2+-constituent `.modpack.json` (without `id`); single-mod readmes
  and in-pak `readme.txt` stay untagged. Config `add_modpack_tag` switches the tag on/off (default
  `true`; `false` omits it from both generated readmes without touching the notice or the recipe).
  `.modpack.json` `pack.version` is the real merged version (e.g. `1.0+2`), never hardcoded `1.0`.
- **Repack stays data-only**: `imc <mods>` with UE4SS components keeps the `.pak` data-only and
  carries the components beside it at `<app_temp>\repack_build\<build>\ue4ss\Mods\<Name>\`
  (`[Pack] [INFO] UE4SS components carried (N): ... - they are not inside the pak`). `--deploy`
  copies those side components — auto-installing/updating the local game core first (config pin
  else `latest`) and resolving the `UE4SS-settings.ini` `ModsFolderPath` — and carries the notice
  in the merge-order `.md` and in-pak `readme.txt`. Repacking a container that carries
  components re-emits them in the new layout; for a bundle input, `.bundle.json` attributes
  components to each child, and packing one extracted child inherits only its attributed folders
  (unknown attribution warns instead of silently pulling in parent components).
- `--with-data` adds the merged `data/**/*.json` dumps for any type (the delta channel stays; IMM
  ignores payload dumps while the manifest is present, so nothing applies twice).
- A table the type cannot express (e.g. no game base, removed rows) aborts with exit `3` and names
  it; `--with-data` ships the merged dump instead.
- `--container <exmodz|zip|patchzip|bundlezip|modpackz|patch7z|7z>` picks only the
  envelope (content/layout stays with `--type`); the suffixes are `.EXMODZ`, `.bundle.zip`, `.zip`,
  `.patch.zip`, `.MODPACKZ` (7z), `.patch.7z`, `.7z`. Defaults stay `exmod` → `exmodz`,
  `patch` → `patchzip`, `none`/`minimal`/`mixed` → `modpackz`, `bundle` → `bundlezip`. 7z envelopes
  (`.MODPACKZ`, `.patch.7z`, `.7z`) try installed 7-Zip first with the embedded 7z wasm fallback;
  with `archive_backend="native"` they require 7-Zip
  (`imc setup 7zip`) and exit `3` when it is missing - never a silent zip fallback. The pack
  summary carries the writer `backend`/`durationMs`, and the `container written` log line ends with
  `(<backend>, <ms> ms)`. The
  same tokens work as `modinfo.json` `files` keys (including `mir` payloads and `lrp` folders).
- `--name` renames the container **and** the inner identity (payload root, `Extracted Mods/<name>.EXMOD`,
  `mod.info`, recipe base).
- `--out` ending in `\` or `/` is a directory and gets `<name><container-ext>`; any other `--out` is a
  file kept verbatim (the container extension is appended only when its basename has no extension; a
  disagreeing extension warns). `D:\dist` without the trailing separator is therefore a FILE
  `D:\dist.<ext>` - write `D:\dist\` for a directory.
- `--id <owner>/<name>` (or `owner/`, or a bare `name`) sets the owner-qualified `id` written to the
  `.EXMOD` header and `mod.info`, independent of `--name`. Owner ladder: `--id` > `IMC_MOD_ID_OWNER` >
  config `mod_id_owner` > OS user > `imc-convert`. The `patch` info-only spec also states `type: "patch"`.
- Zip envelopes (`.EXMODZ`/`.zip`/`.patch.zip`) use `Bun.Archive` in wasm mode or the
  platform ZIP extractor in native mode; 7z envelopes (`.MODPACKZ`/`.patch.7z`/`.7z`) try native
  7-Zip first with the embedded 7z wasm fallback (7-Zip only with `archive_backend="native"`),
  erroring naming `imc setup 7zip` when missing. A legacy **zip** `.MODPACKZ` is detected by magic
  bytes, still read as zip, and repacked + deployed like a 7z `.MODPACKZ` on a handler modpack trigger. `imc unpack`, `imc mods extract` and repacking all
  accept every container kind, including the handler archives `.MODPAK7z`/`.MODPAKZ` (input-only;
  built by `imc deploy --preset pak7z|pakz`).
- Refused on `pack`: `--recoverable`, `--recover-data-only`, `--deploy`, `--data` and the deploy-only
  flags. Need a `.pak`? Run `imc <mod> ...` without `pack`.

## 5. When something goes wrong

- **`MOD WEEK UNKNOWN` / base mismatch** — pass `--week <n>`, `--depot <num|dir>` or
  `--manifest <id>`. `imc data` lists cached weeks and depots; `imc week` prints the current one.
  A mismatch only warns and a target is never marked `incomplete`; an unproven base runs `forward`
  (base-only rows/fields kept), so pass `--diff 2way` if you really want removals.
- **`REFUSED: not found in the game paks`** — the mod ships a *new* asset, not a changed
  version of an existing one. Convert only handles deltas of assets that already exist in
  the base; a new asset stays a payload file and must be packed as-is.
- **Merge conflict** — disjoint table/asset deltas stack; two mods changing the same
  property or component abort. `--merge-uassets` merges cooked assets as Actor deltas, `--force`
  skips the clashing part, `--force-uassets` lets a later mod overwrite cooked asset binaries.
  All are merged-only escape hatches; config `merge_uassets=true` makes the first one the default.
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

Config over MCP uses `imc_config`: `{ "search": "*path*" }` searches keys/values (secret values
stay masked as `***`), while `{ "action": "set", "key": "debug", "value": "true" }` and
`{ "action": "reset", "key": "debug" }` edit the user `config.json` store (`set` keeps the key even
when equal to the package default; only `reset` removes it). Full schema/examples:
[`APIENDPOINTS.README.md`](APIENDPOINTS.README.md#41-config-and-status-tools).

## License and third-party notices

`imc` is MIT-licensed. Third-party code and code ported or derived from a third-party source -
including the Apache-2.0 **CrystalFerrai/IcarusModManager** `cfp` patch channel - are listed with
their copyright notices and full license texts in
[THIRD-PARTY-NOTICES.md](https://github.com/BananaAcid/icarus-mod-cli/blob/main/THIRD-PARTY-NOTICES.md).
`LICENSE` and `THIRD-PARTY-NOTICES.md` ship with every release.
