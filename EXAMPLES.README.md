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
imc setup duckcli               # print Cyberduck CLI (duck) instructions (never installs)
                                # both also print a short status when installed; direct calls always show the instructions
```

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
imc repos                  # where mod info comes from: url | repoType | registry
imc repos -s               # only the repo URLs, one per line (plain; not with --json)
imc repos --json           # {repos:[{url,type,typetitle,registries}], total}
imc mods olympus           # also searches local folders registered as `lrp` (converted/packed)
imc data                   # cached game-data builds (weeks/build ids) + the depot section
imc data --json            # {week, update:{check,...}, data:[...], depots:[...]}
imc data --fresh           # also refetch the steamcmd game-update check
imc game updates           # installed vs available build (game + dedicated server)
imc game updates --json    # {week, cacheDir, cacheBuildIds, engine, apps:[...]}
imc -v                     # version
imc -h                     # CLI help: the command surface (one screen)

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
app, including `wiki/index.md`) and the GitHub URLs otherwise; it never inlines them, and it tells
the AI to read `FAQ.README.md` first. `imc help --json` reports the source actually used per
document under `docs.*.source` (`local` or `url`). Every prompt is a template in the packaged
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
one with `IMC_AIAGENT_CMD` (same `{name, detect, cmd}` entry shape; `detect` `true`/`false`/command):

```powershell
$env:IMC_AIAGENT_CMD = '{"name":"MyAgent","detect":"myagent --version","cmd":"myagent --prompt {prompt}"}'
imc help --json
```

`imc config` is the authority for paths. The defaults used below are:

| what | default |
| --- | --- |
| app temp root | `<app_temp_dir>` (shipped default: `.cache` next to `imc`; unset falls back to `.temp`) |
| downloads | `<app_temp_dir>\downloads` |
| extracted mods | `<app_temp_dir>\extracted` |
| game-data cache | `<app_temp_dir>\game_data\<buildid>` |
| `--edit` handshake files | `<app_temp_dir>\edits` |
| converted mods | `<app_temp_dir>\converted\<modname>` |
| packed containers | `<app_temp_dir>\packed` |
| repacked paks | `<app_temp_dir>\repacked` |
| internal OpenCode | `<app_temp_dir>\opencode` (`config.opencode_dir`) |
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
imc mods -f "registry:nmr"                  # the NexusMods list source (id or title)
imc mods "teleporter" -f "repotype:ModInfo" # GitHub ModInfo repositories (parser id or title)
imc mods "SalJam55/SalJam_SuperTeslaCoil" --readme  # the mod's own readmeURL section

# download by name, stable id, per-file id or URL
imc mods download Jimk72/Jimk_Teleporter
imc mods download laanp/laanp-RealLevels
imc mods download "https://example.com/mods/SomeMod.EXMODZ"
imc mods download Jimk_Teleporter --out D:\mods\downloads
imc mods download Jimk_Teleporter laanp-RealLevels --json  # NDJSON: one record per mod + summary
imc mods download "imc://download/Some_Mod"                  # the setup imc-handler link form
imc mods download "imc://https//host/modpack.zip"            # a page's IMC button (browser form)

# fetch one exact GitHub release asset (instead of the rolling file URL)
imc mods download "SalJam_Workshop_Deployables@asset:123456789"
imc mods download "SomeMod@release:IcarusExmodz"

# filter by version (trailing, must come last): exact, glob, or ^ = that version and above
imc mods search "SomeMod@2.2"
imc mods download "SomeMod@2.*"
imc mods update "SomeMod@^2.2"

# a downloaded modpack/merged mod asks once (interactive): deploy it now? [y/N]
# non-interactive runs only print: imc deploy "<archive>"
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
imc mods extract Jimk_Teleporter laanp-RealLevels --json  # NDJSON: one record per mod + summary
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

`imc mods extract` unpacks the mod-manager way (`.EXMODZ`, `.MODPACKZ`, `.pak`, bundles) into the
`extracted_dir` layout a repack uses. Use `imc unpack <mod>` only to inspect the raw contents:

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
imc mods update --simple        # only mods with an update/warning (same: -s)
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
Follow it with `imc mods extract <updated names>` before repacking. `--simple`/`-s` is only valid on the
bare `mods update`, a mods listing (where it hides the `file:`/`modinfo:`/`repo:` columns) or the
repo list (`imc repos` / `imc mods list`, where it prints only the URLs);
`--names` works on bare update and on `all`/`"*"` (never on a named-only update).
Pinned mods are skipped and reported under `updateAll.pinned` / `updateAll.pinnedMods`.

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
Set-Content ".\.temp\edits\continue.0123456789ab" "checked: only RealLevels rows in the output"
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

Pack/merge output is structured into `[Mod  x/N] [ACTION]` and `[Pack] [ACTION]` lines with
indented continuation lines (`[SCRIPT]`, `[DATA]`, `[INFO]`, `[MODS]`). Colors appear only on an
interactive terminal (or with `FORCE_COLOR`); captured output is plain, and the plain layout is
identical with or without color.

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
`<basename>.md`). Both accept `<week>` and `<version>`; `--name` also `<name>`/`<basename>` (the
default base, the same resolver as `imc pack --name`), and `--readme` also `<name>`, `<basename>`
and `<ext>`. Target output and JSON redact `user:pass@`. Exit codes: `0` all,
`1` none/usage, `2` partial. Non-native URL schemes (`s3:`, `b2:`, `azure:`, `smb:`, …) need
Cyberduck CLI — `imc setup duckcli` prints how to get it.

### Build a container instead of a pak (`imc pack`)

`imc pack` runs the same merge and writes a distributable archive; `--type` is required and picks the
serialization:

```powershell
imc pack Jimk_Teleporter --type exmod                  # Jimk_Teleporter.EXMODZ (IMM-native)
imc pack Jimk_Teleporter --type mixed                  # Jimk_Teleporter.MODPACKZ (offline rebuild)
imc pack ModA ModB --type minimal --out D:\dist\       # D:\dist\IMC_Merged_Mod.MODPACKZ (recipe only)
imc pack ModA ModB --type patch --name "My Patch"      # My_Patch.patch.zip (CrystalFerrai set)
imc pack Jimk_Teleporter --type none --with-data       # payload + merged table dumps
imc pack ModA ModB --type exmod --out D:\dist\Merged.EXMODZ --json
imc pack ModA ModB --type exmod --id "myteam/MergedMod"  # owner-qualified EXMOD/mod.info id
imc pack ModA ModB --type mixed --container modpack7z  # IMC_Merged_Mod.MODPACK7z (needs 7-Zip; envelope-only)
imc pack ModA --type exmod --container zip             # ModA.zip (same exmod layout, plain zip envelope)
imc pack ModA --type patch --container patch7z --out D:\dist\ModA_patch.7z  # explicit file kept verbatim
```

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
- `--with-data` adds the merged `data/**/*.json` dumps for any type (the delta channel stays; IMM
  ignores payload dumps while the manifest is present, so nothing applies twice).
- A table the type cannot express (e.g. no game base, removed rows) aborts with exit `3` and names
  it; `--with-data` ships the merged dump instead.
- `--container <exmodz|zip|patchzip|modpackz|patch7z|modpack7z|7z>` picks only the envelope
  (content/layout stays with `--type`); the suffixes are `.EXMODZ`, `.zip`, `.patch.zip`,
  `.MODPACKZ`, `.patch.7z`, `.MODPACK7z`, `.7z`. Defaults stay `exmod` → `exmodz`, `patch` →
  `patchzip`, `none`/`minimal`/`mixed` → `modpackz`. 7z envelopes require 7-Zip (`imc setup 7zip`) and
  exit `3` when it is missing - never a silent zip fallback. The same tokens work as `modinfo.json`
  `files` keys (including `mir` payloads and `lrp` folders).
- `--name` renames the container **and** the inner identity (payload root, `Extracted Mods/<name>.EXMOD`,
  `mod.info`, recipe base).
- `--out` ending in `\` or `/` is a directory and gets `<name><container-ext>`; any other `--out` is a
  file kept verbatim (the container extension is appended only when its basename has no extension; a
  disagreeing extension warns). `D:\dist` without the trailing separator is therefore a FILE
  `D:\dist.<ext>` - write `D:\dist\` for a directory.
- `--id <owner>/<name>` (or `owner/`, or a bare `name`) sets the owner-qualified `id` written to the
  `.EXMOD` header and `mod.info`, independent of `--name`. Owner ladder: `--id` > `IMC_MOD_ID_OWNER` >
  config `mod_id_owner` > OS user > `imc-convert`. The `patch` info-only spec also states `type: "patch"`.
- Zip envelopes (`.MODPACKZ`/`.EXMODZ`/`.zip`/`.patch.zip`) use the platform ZIP extractor; 7z
  envelopes (`.patch.7z`/`.MODPACK7z`/`.7z`) use 7-Zip only and error naming `imc setup 7zip` when it
  is missing. `imc unpack`, `imc mods extract` and repacking all accept every container kind.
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

## License and third-party notices

`imc` is MIT-licensed. Third-party code and code ported or derived from a third-party source -
including the Apache-2.0 **CrystalFerrai/IcarusModManager** `cfp` patch channel - are listed with
their copyright notices and full license texts in
[THIRD-PARTY-NOTICES.md](https://github.com/BananaAcid/icarus-mod-cli/blob/main/THIRD-PARTY-NOTICES.md).
`LICENSE` and `THIRD-PARTY-NOTICES.md` ship with every release.
