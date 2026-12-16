# imc — FAQ, modding and troubleshooting guide

This is the user-facing knowledge base for playing Icarus with mods through `imc`. It answers
*what is this, which command do I use, and why did it fail?* — not how `imc` is built.

Companion documents:

| document | use it for |
| --- | --- |
| [`COMMANDS.README.md`](COMMANDS.README.md) | every command, positional, flag and default |
| [`EXAMPLES.README.md`](EXAMPLES.README.md) | copy-paste end-to-end examples |
| [`AUTOMATION.README.md`](AUTOMATION.README.md) | scheduled runs and PowerShell/Bash recipes |

`imc help` / `imc ai` start an **AI help session** built around this file. They write a
path-aware prompt, point the AI at this FAQ first, and pause so you can press `e` to launch a
configured AI. Pass an optional question (`imc help "why does my pack crash?"`) and the AI answers
it first; the prompt also resolves your `Icarus.log` path(s) for crash and mod-conflict diagnosis.
Without a question, its `=== START ===` block asks the AI to use its question tool for the
analyze/fix vs create/release vs find-a-command vs debug-with-`--edit` choice and wait for the
answer. (That is different from `imc --help`, the one-screen **CLI help**.) The prompt uses local copies of
these documents when they exist and their GitHub URLs otherwise; it never inlines them. If no AI
harness is installed, `imc help` prints OpenCode install/setup instructions; plain commands never
install a harness, but `imc setup opencode now` explicitly installs a pinned internal OpenCode copy.
See [Asking an AI for help](#113-asking-an-ai-for-help).

`imc` below means the installed executable (`imc.exe` on Windows). From a source checkout (the
`app/` directory) use `bun imc.ts` with the same arguments. Quote any argument that contains `&`
(a signed download URL does): the shell splits it otherwise.

## Contents

- [1. The 60-second version](#1-the-60-second-version)
- [2. First run](#2-first-run)
- [3. Vocabulary](#3-vocabulary)
- [4. What you can install: mod formats](#4-what-you-can-install-mod-formats)
- [5. Finding, downloading and extracting mods](#5-finding-downloading-and-extracting-mods)
- [6. The weekly loop](#6-the-weekly-loop)
- [7. Packing, merging and deploying](#7-packing-merging-and-deploying)
- [8. Authoring and fixing mods](#8-authoring-and-fixing-mods)
- [9. Repositories](#9-repositories)
- [10. Troubleshooting](#10-troubleshooting)
- [11. Automation and AI assistance](#11-automation-and-ai-assistance)
- [12. Glossary and cheat sheet](#12-glossary-and-cheat-sheet)

## 1. The 60-second version

`imc` is a mod manager and pak builder for **Icarus**. It can:

- find mods in configured repositories;
- download and unpack them;
- merge one or more mods against the game's own data;
- build a `.pak` and copy it into the game's mods folder;
- convert old "whole file" mods into small, update-friendly patches;
- help you author, test and publish your own fixes.

It does **not** run the game, modify the game executable, unlock paid content, or manage a
dedicated server for you. It only produces and installs mod paks.

The normal path is:

```powershell
imc setup all                 # once per install / after a big update
imc mods "teleporter"         # find
imc mods download Jimk_Teleporter
imc mods extract Jimk_Teleporter
imc Jimk_Teleporter --deploy  # build and install
imc status                    # did anything change since?
```

A multi-mod setup is the same, with several names (or a `--modlist`) and one mergepack:

```powershell
imc --modlist mods.txt --deploy --week
```

## 2. First run

### 2.1 Install and check the version

Install the release binary for your platform and put it on `PATH`, then:

```powershell
imc -v
imc --help
```

`imc --help` is the one-screen command surface. If you are running from a source checkout, the
equivalent is `bun imc.ts -h`.

Keep the binary current with `imc update` (list published releases and mark the running one) or
`imc update latest` (install the newest stable). A source run refuses to replace itself but still
prints the report.

### 2.2 Run the setup once

```powershell
imc setup all
```

`setup all` runs the steps in dependency order:

```text
imc-handler -> 7-Zip -> uassetapi (report) -> pak tool -> game data -> specs -> registry.json -> repos -> mods -> migrate -> mergeoptions
```

| step | what it gives you |
| --- | --- |
| `setup imc-handler` | registers `imc://` links to `imc mods download` for the current user (Windows HKCU / Linux XDG; macOS prints `.app` instructions) |
| `setup 7zip` | ZIP extraction fallback |
| `setup repak` | the default pak tool (`--check` reports the installed version vs the pin, `--force` re-downloads it; run them separately - combining the two is refused) |
| `setup uassetapi` | reports the cooked-asset backend this build has (the UE5-capable backend); information only - UE5 support comes from a build made with `--ue5`, and `setup all` runs this report without failing when the bundle is absent |
| `setup unrealpak` | the fallback pak tool (primary when `pak_tool="unrealpak"`) |
| `setup data` | the game-data cache used as the merge base (an explicit run leaves a full dump unless a current one exists; `setup all` and pack/convert auto-prepare keep only the direct-mode marker; `--force` always re-dumps) |
| `setup specs` | the EXMOD specification document |
| `setup registry.json` | a demo local repository file |
| `setup repos` | the repository source snapshots |
| `setup mods` | the mod metadata cache |
| `setup migrate` | imports an existing Icarus Mod Manager install |
| `setup mergeoptions` | IMM's "Merge Options" as ordinary EXMOD mods |
| `setup opencode [now] [--force] [--latest]` | OpenCode info/instructions (information only: external CLI + local internal install each once with version, the one in use marked ` - in use.`; with either found the full block is hidden and only the short `Then set it up:` steps print (`/models`, `/connect`, `imc help` + `e`), else full install/setup instructions; `setup all` runs it last: status when OpenCode, another AI harness or a local internal install is present, full instructions otherwise). `now` installs a pinned internal copy into `config.opencode_dir` preconfigured for the free DeepSeek model, proves config discovery and runs a functional check from that local config (launched with `--standalone` + `OPENCODE_CONFIG_DIR`, never a global config); `--force` re-downloads it; `--latest` (only with `now`) installs the newest stable OpenCode release instead of the pin |
| `setup duckcli` | Cyberduck CLI (`duck`) instructions for the extra `imc deploy` targets (information only; `setup all` runs it last: status when installed, full instructions otherwise) |
| `setup imc-handler` | registers `imc://` links to `imc mods download` for the current user; `--unregister` / `--dry-run` |

`setup all` ends by printing the only target it did **not** trigger: the unselected pak tool
(`unrealpak`, or `repak` when `pak_tool="unrealpak"`). `duckcli` and `opencode` run informationally
at the end (a short status when installed or another harness exists, the full instructions
otherwise); `setup all` never runs `setup opencode now`.

`imc setup opencode now` downloads the pinned OpenCode `v2.5.1` release for your OS/arch, unpacks
it into `config.opencode_dir` (`<opencode_dir>\opencode.exe` on Windows, `<opencode_dir>/opencode`
elsewhere; default `<app_temp_dir>\opencode`), writes `<opencode_dir>\config\opencode.jsonc` with
model `opencode/deepseek-v4.1-flash-free`, update checks disabled and read-deny permissions for
`.env*`/`*.key`, verifies `-v`, proves config discovery (`debug config --standalone` lists the
internal config document with that model), then runs a headless functional check
(`run --standalone <prompt>`, no `--model`) with stdin ignored. An existing usable binary is
reused; `--force` re-downloads it. `imc setup opencode now --latest` ignores the pin and resolves
the newest stable release from GitHub instead (reusing the installed binary only when its version
matches that release). `imc` launches the internal binary with `--standalone` (forced unless the
template already has `--standalone` or `--server`) and
`OPENCODE_CONFIG_DIR=<opencode_dir>\config`, so the local preconfiguration applies automatically to
a private server instead of the shared background service - global config is never needed or
modified.

`imc setup opencode` (without `now`) is the info view: it lists each OpenCode install found - the
external CLI and/or the local internal install in `config.opencode_dir`, each once with its `-v`
version - and marks the one `imc` uses with ` - in use.` (the internal copy wins). When either
install exists it hides the full install block and prints just the `Then set it up:` steps (choose
a free model with `/models`, select your own provider with `/connect`, use it with IMC via
`imc help` and `e`); when none exists it prints the full instructions including `to install now
locally, use imc setup opencode now`.

Exit code `0` means every step is usable; `3` means setup failed. Each step is also callable on
its own. A plain `imc setup data` leaves real tables on disk: a fingerprint-current full dump is
reused, and a missing, stale or marker-only cache is unpacked in full (a marker alone is not data).
Only the implicit paths - `setup all`, pack auto-preparation and `imc convert --fresh` - keep the
cheap direct-mode marker. `imc setup data --force` is the recovery path and ALWAYS unpacks the
complete game data, even in direct mode: the cache folder is purged first (a missing, truncated or
corrupt dump cannot survive) and every table `data.pak` ships is written.

### 2.3 Tell imc where the game is

`imc config` is the authority for every path and setting. `imc config --json` adds the resolved
deploy folder as the top-level `gameMods` key and the Config-Location base as `permissiblePath`
(the other directories stay as relative config values; `imc config --descriptions` prints just
key/description).

The important settings:

| setting | meaning |
| --- | --- |
| `icarus_content_path` | the game's `Icarus\Content` folder |
| `icarus_content_mod_path` | where mods are deployed; a relative value is under `icarus_content_path` (default `Paks\mods`) |
| `app_temp_dir` | working root for downloads, extracted mods, game data and build output |
| `opencode_dir` | install root for the internal OpenCode instance (`setup opencode now`; relative = under `app_temp_dir`, absolute as-is; default `.\\opencode`) |
| `downloads_dir` | where downloaded archives are stored |
| `extracted_dir` | where unpacked mods are stored |
| `converted_dir` | where `imc convert` writes its mod folders |
| `packed_dir` | where `imc pack` writes its containers |
| `pak_output_dir` | where repacked/build `.pak` files are written |
| `mod_id_owner` | default owner for the generated EXMOD/`mod.info` `id` (`<owner>/<name>`); null = fall back to env `IMC_MOD_ID_OWNER`, then the OS user. `--id` overrides it per run |
| `ai_agents` | configured AI harnesses for `--edit` `e` and `imc help`, ordered `{ name?, detect?, cmd }` entries; see [7.7](#77-pausing-before-the-merge---edit) |
| `unrealpak_path` | UnrealPak executable, if you use it |
| `sevenzip_path` | 7-Zip executable, if you use it |
| `pak_tool` | `"repak"` (default) or `"unrealpak"`: the pak backend tried first; the other stays as fallback |
| `permissible_path_overwrite` | pin where `config.json`/`prompts.json`/`registry.json` live: `"appdir"`, `"home"` or `"sysappdata"`; unset = automatic (home → per-user data dir → app dir) |

`config.json` next to `imc` holds **sparse overrides**; anything not set there falls back to the
shipped defaults. A relative path is resolved against the folder named in the table in
[`EXAMPLES.README.md`](EXAMPLES.README.md#1-look-at-the-install).

If the game is in a non-default Steam library, set `icarus_content_path` first:

```powershell
imc config --json
```

and edit `config.json` next to `imc`. Then verify:

```powershell
imc status
imc data
```

- `imc status` says whether a repack or deploy is needed, and prints the cached engine/pak
  fingerprint (`Engine:`, `Game version:`, `Game paks:`, `Engine gate:`). It always exits `0`; it is
  informational.
- `imc data` lists the cached game-data builds, their content weeks and build ids, plus a `Depots`
  section (extracted `depot_w<week>` table caches and stored depots that still need
  `imc setup data --week <n>`).

### 2.4 Do I need Icarus Mod Manager?

No. `imc` is standalone. If IMM is installed, `imc setup migrate` copies its extracted mods and
temporary downloads into the `imc` folders and writes missing metadata sidecars. You can keep
using IMM for browsing; the two do not need to share a folder.

### 2.5 Which pak tool should I use?

`repak` is the default and is what `imc` uses unless you change it. UnrealPak is the fallback and
becomes primary when `pak_tool="unrealpak"` (the legacy `force_unrealpak=true` still maps to that).
For most users the default is correct. Use
`imc setup repak` or `imc setup unrealpak` if a tool is missing; `imc --help` and `imc config`
show the effective choice.

## 3. Vocabulary

| term | meaning |
| --- | --- |
| **mod** | one change set: an `.EXMOD`, a `.pak`, a `.zip`/`.EXMODZ`, a folder, or a `.patch` |
| **modbundle** | an archive containing several mods; extraction expands it into individual mods |
| **modpack** | several mods combined; users often use this word for the merged result too |
| **mergepack** | the single `.pak` produced after several mods were merged against game data |
| **EXMOD** | a JSON mod specification (rows and fields to change) |
| **EXMODZ** | a ZIP containing `Extracted Mods/<Name>.EXMOD` |
| **MODPACKZ** | a ZIP mod container (`imc pack --type mixed|minimal|none`): payload + recipe/rebuild sources |
| **`.pak`** | an Unreal pak; for a mod, its payload is the changed files |
| **`.patch`** | a CrystalFerrai-style patch document (small, base-relative) |
| **`modinfo.json`** | a repository index describing many mods and their download files |
| **`.modinfo.json`** | a metadata sidecar next to a downloaded archive |
| **content week** | the game's weekly update number, `w1` = Friday 2021-12-10 |
| **build id** | the game's internal build number; not the same thing as a week |
| **base** | the game-data snapshot a mod is merged or converted against |
| **deploy** | copy the built pak into the game's mods folder |

A **modbundle** is a container; a **mergepack** is the result. When in doubt, call the installed
result "the merged pak" and the download "the mod archive".

## 4. What you can install: mod formats

`imc` accepts all of these as a pack input or as a `mods extract` target:

| input | what it is | notes |
| --- | --- | --- |
| `<Name>.EXMOD` | JSON mod specification | data-only; the most update-friendly format |
| `<Name>.EXMODZ` | ZIP with `Extracted Mods/<Name>.EXMOD` | the usual published data mod |
| `<Name>.MODPACKZ` | ZIP mod container written by `imc pack` | payload + `.modpack.json` recipe (`mixed`: `_imc/` rebuild sources) |
| `<Name>.patch.zip` | CrystalFerrai patch set written by `imc pack --type patch` | `mod.info` + `*.patch` + info-only `.EXMOD` |
| `<Name>.patch.7z` / `.MODPACK7z` / `.7z` | 7z envelopes written by `imc pack --container ...` | same content/layout as their `--type`; reading needs 7-Zip (`imc setup 7zip`) |
| `<Name>.pak` | cooked Unreal pak | may contain data JSON and/or cooked assets |
| `<Name>.zip` | generic archive | may be a mod, a bundle, or a pak wrapper |
| a folder | an already extracted mod | useful while authoring or testing |
| `<Name>.patch` | CrystalFerrai patch | a normal mod input; often produced by `imc convert` |
| an `http(s)` URL | a remote archive | downloaded first, then treated as its file type |
| a modbundle | an archive with several mods | expands into the individual mods |

Two names are easy to confuse:

- **`modinfo.json`** is the repository index. It lists many mods and their download URLs.
- **`<archive>.modinfo.json`** is a sidecar next to one downloaded archive. `imc mods update`
  needs it to know which repository entry an installed archive belongs to.

### 4.1 The `.EXMOD` / `.EXMODZ` pair

An `.EXMOD` is UTF-8 JSON. The short version:

```json
{
  "name": "MyFix",
  "author": "YourName",
  "version": "1.0",
  "compatibility": "All",
  "description": "What it changes. Apply AFTER MyBaseMod.",
  "fileName": "MyFix",
  "readmeURL": "https://example.com/MyFix.readme.md",
  "imageURL": "https://example.com/MyFix.png",
  "Level2": "True",
  "Rows": [
    {
      "CurrentFile": "Items-Types-D_BuildingTypes.json",
      "File_Items": [
        { "Name": "SomeRow", "SomeField": "new value" }
      ]
    },
    { "CurrentFile": "EndOfMod" }
  ]
}
```

An `.EXMODZ` is a ZIP with exactly one entry:

```text
Extracted Mods\<Name>.EXMOD
```

`imc mods extract` understands the archive and writes the mod into the extracted folder. You can
also hand it the bare `.EXMOD` while testing.

### 4.2 Paks with a script instead of an EXMOD

Some paks ship a `*_Script.txt` (the laanp script style) instead of an `.EXMOD`. `imc` reads and
applies those changes at merge time, so you install them like any other mod. You do not need a
separate command.

### 4.3 What a mod cannot do

- A **data-only** mod (`.EXMOD`, `.patch`, table JSON) can change rows, fields, costs,
  requirements and references. It cannot change compiled blueprint logic.
- An **asset** mod ships cooked `.uasset` / `.uexp` / `.ubulk` files. Those are tied to a game
  build. An asset from an older build can crash the game even when the data looks right.
- The shipped cooked-asset backend is pinned to **UE 4.27**, the engine the current game uses. A
  cooked asset cooked by **UE5** (the announced engine upgrade) cannot be diffed by `imc convert`
  with that backend: the raw pair is carried verbatim as payload instead; the pack merge still
  refuses/warns instead of writing it into a pak the game would reject. The pack also writes
  the pak version the installed game actually uses (`repak info`) rather than a hardcoded one.
- A mod cannot add a brand-new asset delta through `imc convert`; convert only reproduces changes to
  assets that already exist in the base. A new asset is carried verbatim in the converted mod and is
  packed as-is.

## 5. Finding, downloading and extracting mods

### 5.1 List and search

```powershell
imc mods                              # everything in the merged repositories
imc mods "teleporter"                 # fuzzy search
imc mods "name:/teleport/i"           # regex
imc mods -f "author:Jimk72"           # filter only, no search term
imc mods -f "author:Jimk72" -f "week:260"
imc mods "cave" -f "name,readme:cave" # comma = OR inside one filter
imc mods --files                      # also list every downloadable container
imc mods --readme                     # show each mod's readme
imc mods -s                           # short rows: hide file:/modinfo:/repo:
imc mods --fresh                      # refetch the repository metadata
```

Filters are ANDed. `field:value` fields include `name`, `author`, `version`,
`week`/`compatibility`, `imageURL`, `readmeURL`, `description`, `files`, `filetype`, `id`,
`modinfo`, `repo`, `registry` (`source` alias), `repositoryType`/`repositoryTypeName`
(`repotype` = either), and `any`/`all`/`*`. A filter never needs a search term.

`registry:` names the repo **list source** that delivered the repo, by id or title
(`registry:lrf`, `registry:"Local Registry File"`, `registry:nmr`); a repo delivered by several
registries matches each of them. `repositoryType:`/`repositoryTypeName:` name the repository
**parser** (`repositoryType:lrp`, `repositoryTypeName:"Local Repository Path"`), `repotype:` matches
either. `modinfo:`/`repo:` match the resolved modinfo URL / the serving repo URL.

A value is a case-insensitive substring by default. `*` turns it into an anchored glob over the
whole value: `modinfo:*272*`, `files:*CaveMap.zip`, `name:Cave*`, `filetype:p*`. Only `*` is special
(everything else is literal); `field:/re/i` is still the full-regex form.

`id:` is an **exact**, case-insensitive id match, not a fuzzy name search: `id:olympus` does not
find a mod whose id is `olympus_ore_overhaul` (its name may still contain "Olympus"). A slashless
operand matches the last id segment, an archive extension is stripped, and `*` is a glob over the
whole id (`id:olympus*`, `id:*olympus*`, `id:owner/*`). For an arbitrary pattern use
`id:/regex/`. A mod's display name is also a last-resort id spelling, so an `id:` operand equal to
(or globbing) the exact name can match too; the listing's `id:` column is the machine id.

`-s`/`--simple` drops the path/URL columns (`file:`, `modinfo:`, `repo:`) from the row; `id:`,
week, registry and the pin state stay. The same flag works on the local listings
(`imc mods download`, `imc mods extract`). It is a text filter only: with `--json` every field is
still in the document, so the pair is refused.

`--readme` prefers the mod's own `readmeURL`. A shared author document is narrowed to that mod's
section; the repository-level README is only the fallback.

### 5.2 Download

```powershell
imc mods download Jimk_Teleporter
imc mods download Jimk72/Jimk_Teleporter
imc mods download "https://example.com/mods/SomeMod.EXMODZ"
imc mods download Jimk_Teleporter --out D:\mods\downloads
imc mods download                     # no names: list what is already downloaded
```

Downloads land in `downloads_dir` unless `--out` is given. A download also writes the sidecar
metadata (`<archive>.modinfo.json`, `<archive>.readme.md`). A direct archive URL works when the
file name, a sibling `modinfo.json`, or the response's `Content-Disposition` identifies it - so a
browser-copied Nexus CDN link with an opaque path downloads as its advertised `.zip`; a web page URL
does not. A **custom** `--out` folder is not auto-discovered by name later; pass the archive path,
or extract it with `--out` as well.

To fetch one exact GitHub release asset instead of the rolling file URL, append a download pin:
`imc mods download "SalJam_Workshop_Deployables@asset:123456789"` or `"<name>@release:<tag>"`.
Pins are download-only (matching ignores them, local commands reject them); to keep an already
downloaded mod from being updated, use `imc mods pin <name>` (see
[6.4 Keeping a mod on an old version](#64-keeping-a-mod-on-an-old-version-pins)).

> Quote URLs: `&` separates commands in `cmd`/PowerShell, so always wrap a copied URL in double
> quotes (`imc mods download "https://...?md5=...&expires=..."`). Signed query values are redacted
> in every printed line.

### 5.3 Extract

```powershell
imc mods extract Jimk_Teleporter
imc mods extract Jimk_Teleporter laanp-RealLevels
imc mods extract "D:\mods\MyOwnMod.zip" --out D:\work\extracted
imc mods extract                      # no names: list extracted mods
```

Extraction is the mod-manager way: `.EXMODZ`, `.MODPACKZ`, `.pak`, bundles and folders are turned
into a mod folder under `extracted_dir`. A pack input is resolved **extracted first, then
downloads**, so after extraction the name alone is enough.

`imc mods extract` with no names marks locally rebuilt mods with a `+<n>` build counter (`v2.2+1`).
If you edited an extracted mod, `imc` protects it; `imc mods extract <name> --force` overwrites it and
discards your edits.

### 5.4 Raw extraction (`imc unpack`)

```powershell
imc unpack Jimk_Teleporter --out D:\work\teleporter-raw
imc unpack "D:\downloads\SomeMod_P.pak" --unpacker unrealpak
```

`imc unpack` is the raw extractor: use it to **inspect the original content** of one mod (a `.pak`'s
internal files, or an archive's payload tree). It always writes a **folder**; the output cannot be a
`.pak`. To extract a mod **so `imc` can pack/repack it**, use `imc mods extract` instead — that is the
mod-manager path (resolves the download, writes the `extracted_dir` layout, protects locally patched
mods, lists what is extracted).

### 5.5 Metadata sidecars

```powershell
imc mods meta all --fresh
imc mods meta "Jimk_Teleporter" --force
imc mods meta                         # list the downloads store and sidecar status
```

`imc mods update` only sees downloaded mods that have a `.modinfo.json` sidecar. If your store
predates the sidecars, or a scheduled run finds nothing, run `imc mods meta all --fresh` once
(or `imc setup migrate` when coming from IMM).

## 6. The weekly loop

### 6.1 What "week" means

Icarus ships a content update on Fridays. `imc` numbers them:

- **`w1` = Friday 2021-12-10**
- every later week is **+7 days**
- the current week is computed release-aware, with the cutover on **Friday 01:00 UTC**

```powershell
imc week          # bare integer, e.g. 260
imc week --json   # {"week": "260"}
```

`required_version` is **not** a week. It is the game build id. A mod may declare a week in its
filename (`_w260`), in its EXMOD `compatibility`, or in its `modinfo.json` entry. File mtimes are
only weak evidence and are not authoritative.

### 6.2 What changes on a game update

A game update can:

- add, remove or rename table rows;
- change field types or defaults;
- change cooked assets and blueprint bytecode;
- invalidate a mod that was built against an older base.

Data-only mods often survive. Asset mods and mods that depend on exact row shapes may not.

Icarus is **UE4.27.2** today. If the announced UE5 rebuild ships, the cooked assets and the pak format
change too, so imc refuses to write a cooked asset it cannot re-cook for the game's exact engine
version instead of producing a file the game will reject. `imc status` names the active cooked-asset
backend and the highest engine it can write (`UE4.27` for the built-in one), and prints the detected
engine, game version, pak format and a gate verdict from a per-build cache (`imc status --json`
exposes it as `.engine`). The
UE5-capable backend (UAssetAPI, no Unreal Engine editor needed) is bundled into source runs and
`--ue5` builds; `config asset_backend="uassetapi"` selects it, and `imc setup uassetapi` reports it
(information only - it installs and builds nothing). Compiled release builds leave the bundle out by
default because the game is still UE4.27; the maintainer build flag `--ue5` on
`builder/build_bun.mjs` bakes it in, and a configured sidecar still works either way. With that
backend a UE5 asset is a **recook** (pack and
convert proceed); with the default `wasm` backend it stays a **refuse**. IoStore (`.utoc`/`.ucas`)
paks cannot be read by repak, so `setup data` refuses and `imc data` warns; see
[the setup table](#22-run-the-setup-once) and [COMMANDS.README.md](COMMANDS.README.md#setup).

### 6.3 The weekly checklist

| step | command | why |
| --- | --- | --- |
| 1. see the game state | `imc game updates` | installed vs available build, client and dedicated server, plus the engine/pak fingerprint |
| 2. refresh the data cache | `imc setup data` | makes the new build the merge base |
| 3. compare installed mods | `imc mods update` | shows updates and warnings |
| 4. download updates | `imc mods update all` | downloads only, does not extract |
| 5. re-extract | `imc mods extract <names>` | makes the new versions visible to the packer |
| 6. check the verdict | `imc status` | needs repack? needs deploy? |
| 7. build and deploy | `imc --modlist mods.txt --deploy --week` | one merged pak for the current week |
| 8. confirm | `imc status` | should report nothing pending |

An explicit `imc setup data` leaves a full dump on disk for the new build (a current dump is
reused; a stale or marker-only cache is unpacked in full). If you only want the cheap marker,
`imc setup all`, pack auto-preparation and `imc convert --fresh` keep direct mode. `--force` always
re-dumps, and `use_data_directly=false` makes the full extract the permanent mode.

A typical PowerShell loop:

```powershell
imc game updates
imc setup data
$cmp = imc mods update --json --simple | ConvertFrom-Json
"updates: $($cmp.summary.updates)  warnings: $($cmp.summary.warnings)"

$res = imc mods update all --json | ConvertFrom-Json
if ($res.updateAll.downloaded -gt 0) {
    imc mods extract @($res.updateAll.updatedMods)
}

imc status
imc --modlist mods.txt --deploy --week
imc status
```

### 6.4 Keeping a mod on an old version (pins)

Some mods must stay on an exact version - e.g. a release breaks your merge, or a newer build
overwrites rows you rely on. Two mechanisms exist:

- **Persistent pin** - `imc mods pin <name>` protects a downloaded mod from `imc mods update` and
  `imc mods update all`. The pin lives in `<downloads_dir>\.imc-pins.json`; `imc mods unpin <name>`
  removes it, and bare `imc mods pin` / `imc mods unpin` list the store.
- **Permanent pin** - `imc mods pin --permanent <name>` (short `-p`) does the same and also moves
  the archive + sidecars into `<downloads_dir>\_pinned\<name>_v<version>.<ext>`, so the flat
  downloads dir stays clean and the exact bytes live in a vault. `imc mods unpin <name>` moves them
  back (it refuses rather than overwrite a file already present).
- **One-shot download pin** - `imc mods download "<name>@asset:<id>"` or
  `"<name>@release:<tag>"` fetches that exact GitHub release asset. The same tail on
  `imc mods update <name>` overrides a persistent pin for that one download.

```powershell
imc mods pin SalJam_Workshop_Deployables                 # skip it on every future update
imc mods pin --permanent SalJam_Workshop_Deployables    # ... and vault the exact files in _pinned
imc mods download "SalJam_Workshop_Deployables@asset:123456789"   # fetch one exact asset once
imc mods update "SalJam_Workshop_Deployables@asset:123456789"     # update it, bypassing the pin once
imc mods unpin SalJam_Workshop_Deployables               # allow updates again (restores a permanent pin)
```

Pinned mods are marked in mod search and listings: JSON rows gain
`pinned: "update"|"permanent"` (plus `pinnedVersion`), and text rows append `| pinned` or
`| pinned permanently (vX)`. Bare `imc mods update` shows each pinned mod's compare as a
`- pinned` / `- pinned (permanently)` version row and ends with `- pinned:` /
`- pinned (permanently):` summary lines.

`@week:<n>` is accepted everywhere `@w<n>` is (both mean content week `n`). A trailing
`@<version>` filters by version and must come last: exact by default (`@2.2` does not match the
rebuilt `2.2+1`), `*` is a glob (`@2.*`, `@2*`, `@2.2*`, `@2.2+*`, `@2.*.2`), and `@^2.2` means
`2.2` and above (`2.2+1` included).

### 6.5 The two most common weekly mistakes

1. **Downloading but not extracting.** `mods update all` only downloads. The packer still sees the
   old extracted folder until you run `mods extract` for the updated names.
2. **Packing against the wrong base.** If the mod declares a week that is not cached, a pack/merge
   cannot prove the base. Cache that build (`imc setup data`) or point `--data <dir>` at it;
   `imc data` lists what is available and `imc week` prints the current week.

### 6.6 Mods that do not declare a week

A pack/merge diffs against the data cache (or `--data <dir>`); `--week` only chooses the deploy
subfolder. Make sure the cache matches the build the mods were made for:

```powershell
imc setup data
imc MyOldMod --week 260 --deploy
```

`--force` on a pack bypasses merge safety errors (the later mod wins); it never invents missing
values. On `convert`, no base flag uses the installed build and a week mismatch only warns.

## 7. Packing, merging and deploying

### 7.1 One mod vs several

```powershell
imc Jimk_Teleporter --deploy
```

builds `<mod>_P.pak` and copies it into the game mods folder.

```powershell
imc Jimk_Teleporter laanp-RealLevels --deploy
```

merges both into `IMC_Merged_Mod_P.pak`. The merge is **ordered**: the first input is applied
first, later inputs win on conflicts.

A single mergepack is the predictable choice. Several loose paks that touch the same table can
override each other in ways the game does not show you.

### 7.2 Order matters

- Later mods win on a per-field basis.
- An EXMOD can declare `dependencies` (the mods it builds on). A dependency must be merged
  **before** the mod that needs it.
- `--force-reorder` sorts the inputs so dependencies come first. Config
  `auto_reorder_dependencies=true` makes that the default.
- A missing dependency or a cycle is never fixable by reordering; it stays an error unless
  `--force` is given.
- IMM Merge Options are meant to be applied **after** all normal mods. If a `MergeOption-*` input
  is not last, `imc` prints an advisory.

Example:

```powershell
# error: the fix needs the base mod first
imc SalJam_SuperTeslaCoil_fix SalJam_SuperTeslaCoil --deploy

# correct order
imc SalJam_SuperTeslaCoil SalJam_SuperTeslaCoil_fix --deploy

# or let imc sort it
imc SalJam_SuperTeslaCoil_fix SalJam_SuperTeslaCoil --force-reorder --deploy
```

### 7.3 Conflicts and the escape hatches

`imc` refuses to silently pick a winner. A cross-mod overwrite of the same target aborts with
exit `3`.

| situation | first choice | escape hatch |
| --- | --- | --- |
| two mods change the same table field | reorder, or drop one | `--force` (later mod wins) |
| two mods change the same cooked asset | `--merge-uassets` (if the changes are disjoint) | `--force-uassets` (later binary wins) |
| payload files collide | rename/repack one mod | `--force` |
| dependency order is wrong | `--force-reorder` | `--force` builds anyway |
| missing dependency / cycle | fix the mod set | `--force` builds anyway |

`--merge-uassets` diffs each mod's asset against the game base and stacks disjoint CDO properties
and SCS components. The same property or component in both mods still aborts. It is a merge tool,
not a crash fix. Set config `merge_uassets=true` to try it by default (the flag still works per run);
the default stays `false`, so an overlap aborts with a hint naming the flag.

### 7.4 Output and deployment

```powershell
imc ModA ModB --out D:\work\out --deploy
imc ModA ModB --out D:\work\IMC_Merged_Mod_P.pak --deploy
imc ModA ModB --deploy --week 260
imc ModA ModB --deploy --week        # current week
```

- `--out <dir>` writes into that directory with the default name.
- `--out <file>.pak` uses that exact path; the base name also names the merged EXMOD inside the
  pak and the alongside `<base>.md` list.
- `--deploy` copies the pak into the game mods folder.
- `--week` adds the `w<week>` subfolder under the game mods folder.
- A failed pack (exit `3`) never deploys.

### 7.5 Can a merged pak rebuild itself later?

Yes, for merges (2+ mods). The pak carries its own recipe at `Icarus/Content/.modpack.json` (build
metadata only — not a sidecar next to the pak):

- The default merge is **minimal**: the recipe records each constituent and its order, but a repack
  re-resolves those mods from the store against the current game dump. A mod that is no longer
  available is a hard failure (exit `1`), by design — `imc` never ships a wrong pak silently.
- `--recoverable exmod` writes the merged rows into the root EXMOD and each constituent's shipped
  EXMOD under `Icarus/Content/_imc/<rank> <mod>/`; a repack prefers the store and falls back per mod to
  those shipped rows (`--recover-data-only` forces the rows-only replay). Constituents that need the
  laanp-script or CrystalFerrai-patch channel are refused (exit `3`) — use `mixed` for those.
- `--recoverable mixed` stages a full self-contained folder per constituent (spec/script/patch/payload)
  under `Icarus/Content/_imc/<rank> <mod>/`, so `imc <merged.pak> --out <new.pak>` rebuilds it fully
  offline with no mod store and no original payload.
- `--recoverable patch` (explicit only) keeps the working merged pak and adds a flat CrystalFerrai
  patch set at the content root (`Character__D_X.patch`, `BP__Player__BP_X.uasset.patch`, `mod.info`,
  an info-only merged spec). The documents are inert in-game and replayed by `imc convert`/CF from a
  folder, so they describe the merge without double-applying; a repack re-resolves like `minimal`.
- `--recoverable false` (or `none`) writes no recipe at all: the IMM-identical build, rebuildable only
  from the original mods.
- Tables that only exist as *baked* payload are warned at pack time, marked `baked` in the recipe, and
  a repack warns (exit `0`, `degraded[]` in `--json`) instead of dropping them silently. What a repack
  can do is mode-aware: `mixed` also stages the payload copy under `_imc/`, so an offline repack
  reproduces it as-is (not re-derived from the game dump); `exmod` stages no payload, so without the
  mod store that table cannot be rebuilt. Use `imc convert <mod>` to ship a `.patch` if you want a
  table truly rebuilt (merge semantics).

`imc` never converts a pak for you and always regenerates the recipe from the actual build; a single
mod output carries none.

### 7.6 Lists, own mods and URLs

```powershell
imc --modlist mods.txt --deploy
Get-Content mods.txt | imc --modlist - --deploy
```

`--modlist` is added to the positional mods, in command-line order. Blank lines and `#` comments
are skipped. Each line can be a managed name, a path, or a URL:

```text
# managed names
Jimk_Teleporter
laanp-RealLevels
# own / manually downloaded content
D:\mods\MyOwnMod
D:\mods\My Own Mod.zip
https://example.com/mods/AnotherMod.EXMODZ
```

A custom download folder is not searched by name. Put the path in the list, or extract the
archive into the managed extracted folder first.

### 7.7 Pausing before the merge (`--edit`)

```powershell
imc ModA ModB --edit --deploy
imc ModA ModB --edit --editid 0123456789ab --deploy
```

`--edit` pauses before the merge and writes a handshake into the edits folder:

| file | meaning |
| --- | --- |
| `prompt.<id>` | the full prompt (mods, base, paths) |
| `prompt_data.json.<id>` | the same facts as JSON |
| `continue.<id>` | write it to continue; its text is printed as the change summary |
| `cancel.<id>` | write it to abort; the file is kept for inspection |

With no `--editid`, `<id>` is a random 12-hex id printed by the command. In an interactive
terminal, `e` launches a configured AI harness, `s` re-shows a hidden prompt, and ESC/Ctrl+C
cancels. `config.ai_agents` lists the configured harnesses. The prompt text is the `pack.prompt`
template in the packaged `prompts.json` (a Config-Location `prompts.json` overrides it); `imc help
--prompts` prints the whole catalog with each prompt's purpose and placeholders.

Each `ai_agents` entry is `{ name?, detect?, cmd }`. `cmd` is a command template with `{prompt}` (the full
multi-line prompt, passed as ONE argument - no shell) and `{prompt_file}`; a template without a
placeholder gets the prompt appended last. A string array (or a standalone `&&`) chains commands in
order and stops at the first failure, which is how a harness that only takes a prompt headlessly is
still started interactively: `"cmd": ["kimi -p {prompt}", "kimi --continue"]` seeds the Kimi session,
then attaches its TUI to that session.

`detect` decides whether the agent is installed: `true` = always passes (no check), `false` =
ignored/never detected, a command template string = run through the shell (exit `0` = installed;
cmd/PowerShell/bash-compatible quoting), and absent/`null` = default `<first cmd token> -v`. An
empty or invalid `detect` warns and falls back to the default. The seeded list is `OpenCode`,
`OpenCode mini`, `Baio`, `Claude`, `Codex`, `Agy`, `Aider`, `Goose`, `Pi`, `Freehand`, `Gemini`,
`Hermes`, `OpenClaw`, `Mini SWE Agent` and `Kimi` - every one launches interactively with the prompt
pre-loaded (FreeHand itself only runs on POSIX/WSL); `Mini SWE Agent` detects with `mini --help`.

The two OpenCode entries use the `<fix:opencode>` placeholder in `cmd`: it is replaced with the
resolved OpenCode CLI path and their `detect` is forced `true`. Resolution first checks the internal
instance installed by `imc setup opencode now` in `config.opencode_dir` (`opencode.exe` on Windows,
`opencode` elsewhere; existence only), then the Windows desktop bundle
`%LOCALAPPDATA%\Programs\ai.opencode.desktop\resources\opencode-cli.exe`, then `opencode-cli` on
PATH, then legacy `opencode` on PATH / `~/.bun/bin/opencode(.exe)` (verified by running `<path> -v`
through the shell: exit `0` + semver). Launching the internal binary forces `--standalone` (unless the template already has
`--standalone` or `--server`) and injects `OPENCODE_CONFIG_DIR=<opencode_dir>\config`, so its local
model/permissions apply to a private server instead of the shared background service. If the
desktop app folder exists but its CLI binary is missing, a warning is printed once and OpenCode
stays unresolved (`detect: false`) - the desktop GUI shim `opencode` is never probed or launched.
With no resolved CLI, those entries stay `detect: false`. Non-Windows platforms use the internal
instance and the PATH candidates.

To prepend one agent for a single run, set `IMC_AIAGENT_CMD` to a JSON object with the same shape:
`'{"name":"MyAgent","detect":"myagent --version","cmd":"myagent --prompt {prompt}"}'`. Invalid JSON
or a non-object is warned and ignored.

### 7.8 Copy or upload an already-built pak (`imc deploy`)

```powershell
imc deploy                                   # newest pak in pak_output_dir
imc deploy Alpha Beta                        # built paks for these mods
imc deploy Alpha --target D:\Icarus\Content\Paks\Mods
imc deploy Alpha --target sftp://user@host/mods --compress
imc deploy Alpha --target D:\backup --compress zip --withpath   # Icarus\Content\Paks\mods layout
imc deploy Alpha --target D:\backup --target s3:bucket/mods   # repeatable
imc deploy --compress 7z --withpath --name "Icarus server modpack - w<week>" --readme "<name>.md"
```

`imc deploy` never repacks. It resolves one `.pak` per mod (typed path → repacked → extracted →
downloads → online), pairs its readme, and copies/uploads it to every `--target`. No target means
the configured game mods folder. Local folders, `file://`, `ftp(s)`, `dav(s)` and `ssh`/`scp`/`sftp`
use native tools; other schemes need Cyberduck CLI (`duck`, see `imc setup duckcli`). `--compress`
uploads the pak + readme in one archive; the default name drops `.pak` and a trailing `_P`
(`IMC_Merged_Mod_P.pak` → `IMC_Merged_Mod.7z`). Add `--withpath` to nest them under
`Icarus\Content\Paks\mods\` so the archive can be extracted at the game/server root.

`--name <base>` renames the uploaded pak/archive (one artifact only). `--readme [<template>]` also
uploads the readme as a separate file; bare = `<basename>.md`, `--readme "<name>.md"` keeps the
full artifact name. Placeholders: `<week>`, `<version>` in both; `--name` also `<name>`/`<basename>`
(the default base, same resolver as `imc pack --name`), and `--readme` also `<name>` (file name with
extension), `<basename>` (without extension) and `<ext>` (with the dot). Credentials
in `--target` are redacted from human output, errors and `--json`, but still used for the upload.
Exit codes: `0` all uploaded, `1` none or a usage error, `2` partial.

### 7.9 Build a container instead of a pak (`imc pack`)

```powershell
imc pack Alpha --type exmod                    # Alpha.EXMODZ
imc pack Alpha Beta --type mixed               # IMC_Merged_Mod.MODPACKZ
imc pack Alpha --type patch --name "Alpha CF"  # Alpha_CF.patch.zip
imc pack Alpha --type none --with-data         # payload + merged table dumps
```

`imc pack` runs the same merge as a repack and serializes the result; it needs no pak tool and never
writes or deploys a `.pak`. `--type` is required:

- `exmod` → `.EXMODZ`: payload under `<name>/` plus `Extracted Mods/<name>.EXMOD`. The rows are
  **regenerated** by diffing the merged result against the current game base, so laanp-script and
  CrystalFerrai mods pack fine (their effect is baked in). IMM imports it like a downloaded mod.
- `mixed` → `.MODPACKZ`: payload + `.modpack.json` + `_imc/<rank> <mod>/`, fully rebuildable offline
  (`imc <file>.MODPACKZ`, or its unpacked tree). It is the only type that keeps `*_Script.txt`.
- `minimal` → `.MODPACKZ`: payload + recipe only; a repack re-resolves the mods from the store.
- `none` → `.MODPACKZ`: payload only. If the merge touched tables it exits `3` — `none` would lose
  them. `--with-data` ships the merged dumps instead.
- `patch` → `.patch.zip`: a CrystalFerrai `mod.info` + one `*.patch` per changed table/asset + an
  info-only spec (with the source spec's `imageURL`/`readmeURL` when present).

Rules worth knowing:

- By default **no** container ships `data/**/*.json`; the type's own channel carries the change.
  `--with-data` adds the merged dumps (IMM ignores payload dumps while the manifest is present, so
  nothing applies twice).
- A table the type cannot express (no game base, removed rows, `Defaults` change, self-check
  mismatch) aborts with exit `3`, naming the table and the alternatives; with `--with-data` the
  merged dump ships instead (warning, `delta.payloadOnly` in `--json`).
- `--name` renames the container and the inner identity (payload root, `Extracted Mods/<name>.EXMOD`,
  `mod.info`, recipe base); `<week>`/`<version>` work. `--id` sets the owner-qualified `id`
  independently of `--name` (see 7.10).
- **`--container <exmodz|zip|patchzip|modpackz|patch7z|modpack7z|7z>`** picks only the envelope;
  `--type` still decides the content/layout, and every token works with every type. Defaults are
  `exmod` → `.EXMODZ`, `patch` → `.patch.zip`, `none`/`minimal`/`mixed` → `.MODPACKZ`. The 7z
  envelopes (`.patch.7z`, `.MODPACK7z`, `.7z`) need 7-Zip (`imc setup 7zip`) and exit `3` without it
  - never a silent zip fallback. The same tokens are valid `modinfo.json` `files` keys, including
  `mir` inline payloads and `lrp` folder scanning.
- **`--out`**: a trailing `\` or `/` is a directory (created if missing) and gets
  `<name><container-ext>`. Anything else is a file kept verbatim; the container extension is appended
  only when its basename has no extension (trailing dots stripped). An explicit extension that
  disagrees with `--container` is allowed but warns (text and `--json.warnings[]`). So `--out D:\dist`
  now means file `D:\dist.<ext>`; use `D:\dist\` for a directory.
- `--recoverable`, `--recover-data-only`, `--deploy`, `--data` and the deploy-only flags are refused
  (exit `1`) — `pack` has its own mode and no deploy step.
- Zip envelopes (`.MODPACKZ`/`.EXMODZ`/`.zip`/`.patch.zip`) are ordinary zip archives; 7z envelopes
  use 7-Zip only. `imc unpack`, `imc mods extract`, name resolution and repacking work for every kind
  (a missing 7-Zip errors naming `imc setup 7zip`).
- `--json`: `{ok, type, name, container, containerType, ext, entries, bytes, withData, week, mods[],
  delta, warnings[]}`; `containerType` is the selected container token and `ext` is the actual output
  extension.

### 7.10 What identity does a merged build write (`type` and `id`)?

The merged `<base>.EXMOD` spec (every repack mode, including `none`) starts with `name`, `author`,
`version`, then `type`, then the rest. `type` is the mode the build actually produced (`none`,
`minimal`, `exmod`, `mixed`, `patch`); `false` writes `none` and auto writes its resolved choice.
`imc pack --type patch` also writes `type` in its info-only spec. The pack `exmod` spec and every
`imc convert` spec stay type-less.

The optional display links `imageURL` and `readmeURL` are copied from the single source spec into the
generated `.EXMOD` right after `description` (before `Level2`) when non-empty, so a re-packed or
converted mod keeps its icon and readme links. Absent fields omit the keys entirely; merged builds
(2+ mods) do not carry them.

`imc pack` (and `imc convert`) also bump the spec `version` and append a version-keyed `changed`
entry right after `type` (after `version` when the spec is type-less):

```json
"version": "2.2+2",
"changed": { "2.2+2": { "date": "2026-12-13", "log": ["packed \"Alpha\" as exmod"] } }
```

`2.2` -> `2.2+1`, `2.2+1` -> `2.2+2`, `2.2+exp` -> `2.2+exp.1`; the counter continues from the spec
the previous build left in the same output folder. Only numeric-core versions are bumped (`All`,
`beta`, empty are copied through), `changed` never goes into `mod.info`, and a plain repack
(`imc <mod>`, no `pack`) is prompt-only: the AI prompt asks for the same bump when it edits a spec.

`id` is written as `<owner>/<name>` to the merged spec and `mod.info` (and to convert/pack EXMODs and
`mod.info`). Control it with:

```powershell
imc ModA ModB --id "myteam/MergedMod"     # both parts
imc ModA ModB --id "myteam/"              # owner only, name stays derived
imc ModA ModB --id "MergedMod"            # name only, owner from the ladder
```

The owner comes from `--id` → env `IMC_MOD_ID_OWNER` → config `mod_id_owner` → OS user → `imc-convert`.
The name is derived (source `id`/`fileName` for a single mod, the output base for a merge). An id that
already carries an owner is kept verbatim unless `--id` overrides it. `--id` is refused on every other
command (only repack, `imc pack` and `imc convert` write these identities).

## 8. Authoring and fixing mods

### 8.1 Two kinds of fixes

| kind | ships | can fix |
| --- | --- | --- |
| **data fix** | EXMOD rows only | wrong or missing table rows, requirements, costs, references |
| **asset fix** | cooked `.uasset` / `.uexp` / `.ubulk` | blueprint and asset bugs; version-locked to a game build |

Start with a data fix. It is smaller, easier to review and usually survives game updates. Use an
asset fix only when the bug is in compiled logic or a cooked asset, and rebuild it for the
current build.

### 8.2 The EXMOD skeleton

```json
{
  "name": "MyFix",
  "author": "YourName",
  "version": "1.0",
  "compatibility": "All",
  "description": "What it fixes. Apply AFTER MyBaseMod.",
  "fileName": "MyFix",
  "readmeURL": "https://raw.githubusercontent.com/you/your-repo/main/MyFix.readme.md",
  "imageURL": "https://raw.githubusercontent.com/you/your-repo/main/MyFix.png",
  "Level2": "True",
  "Rows": [
    {
      "CurrentFile": "Talents-D_Talents.json",
      "File_Items": [
        { "Name": "SomeTalentRow", "Position": { "X": 7700, "Y": 20 } }
      ]
    },
    { "CurrentFile": "EndOfMod" }
  ]
}
```

Rules that matter:

- `CurrentFile` maps to `data\<Dir>\<File>.json`, written with dashes:
  `Items-Types-D_BuildingTypes.json` = `data/Items/Types/D_BuildingTypes.json`.
  **Every dash separates directories.**
- `File_Items[].Name` is the **row name** (the game tables call it `RowName`).
- Include only the fields you change. The merge is a shallow per-field assignment; nested objects
  and arrays are replaced **whole**.
- The last row must be `{ "CurrentFile": "EndOfMod" }`.
- Strict JSON: no comments, no trailing commas.
- `compatibility` is the content week the fix was tested against, or `All` for build-stable data.

### 8.3 Find the truth in the game data

```powershell
imc setup data
```

The cached tables are under the game-data folder shown by `imc config`. Find the row by
`RowName`, copy exact field names and types from a vanilla sibling, and never guess a field name.
`imc data` lists the cached builds and weeks.

### 8.4 Test before packaging

```powershell
imc "MyBaseMod" "MyFix" --out D:\work\fix_test\merged.pak
```

Then read the changed table back out of the pak and check:

- the row exists exactly once;
- only the intended fields changed;
- the log shows the expected override;
- the fix alone (without its base mod) is a harmless no-op or a clear dependency error.

### 8.5 Package the `.EXMODZ`

`.EXMODZ` is a ZIP with exactly one entry:

```text
Extracted Mods\<Name>.EXMOD
```

Keep the archive name equal to the mod name. Bump the version in the EXMOD, in `modinfo.json`
and in the readme together.

### 8.6 Publish metadata

A repository index is a `modinfo.json` with a top-level `mods` array. One entry per archive:

```json
{
  "mods": [
    {
      "name": "MyFix",
      "author": "YourName",
      "version": "1.0",
      "compatibility": "All",
      "description": "What it fixes. Apply AFTER MyBaseMod.",
      "imageURL": "https://raw.githubusercontent.com/you/your-repo/main/MyFix.png",
      "readmeURL": "https://raw.githubusercontent.com/you/your-repo/main/MyFix.readme.md",
      "files": {
        "exmodz": "https://raw.githubusercontent.com/you/your-repo/main/MyFix.EXMODZ"
      }
    }
  ]
}
```

| field | rule |
| --- | --- |
| `name` | equals the archive basename; used in the id `<owner>/<name>` |
| `author` | your name |
| `version` | string; bump on every release |
| `compatibility` | content week (`w260`) or `All` |
| `description` | one sentence; add "Apply AFTER <base>" when order matters |
| `imageURL` | raw PNG URL |
| `readmeURL` | raw URL of the per-mod readme |
| `files` | map of file kind to absolute raw URL (`exmodz`, `pak`, `zip`, ...) |

Validate the JSON before committing:

```powershell
Get-Content .\modinfo.json -Raw | ConvertFrom-Json | Out-Null
```

### 8.7 Convert an old whole-file mod

`imc convert` is for mods that ship **whole table dumps** or a changed cooked asset pair. It
reads the mod's files, diffs them against a provable base, and writes the smallest faithful
EXMOD-compatible mod (the default `--format auto`) or a CrystalFerrai `.patch` folder.

```powershell
imc convert laanp-RealLevels --week 260                 # auto: EXMOD if the whole mod allows it, else .patch
imc convert laanp-RealLevels --week 260 --format patch  # force the CrystalFerrai folder
imc convert laanp-RealLevels --week 260 --out D:\work\RealLevels
imc convert laanp-RealLevels --week 260 --format exmod
imc convert laanp-RealLevels --week 260 --diff forward
imc convert laanp-RealLevels --week 260 --verify D:\work\RealLevels
```

`auto` decides the table half once. A mod with only expressible table deltas becomes a real EXMOD
mod (one `<mod>.EXMOD` per source, no `.patch`, no `mod.info`). If a table needs a `.patch` (a
`--diff 2way` removal, a `Defaults` change, an unprovable table), the whole table half is the
CrystalFerrai folder: `mod.info` + `*.patch` + an info-only `<mod>.EXMOD`. `--format patch` always
writes that folder; `--format exmod` always writes EXMOD and refuses only a table it cannot express.
Either way, assets and every other non-table file are copied verbatim as payload, and the source
identity (spec → `mod.info` → `.modinfo.json` sidecar → name) is carried into the header/`mod.info`.
A synthesized `mod.info` is never overwritten. `--verify <dir>` re-checks an existing `patch`,
`exmod` or `auto` folder (tables and payload bytes) without writing.

Base selection:

1. `--depot <num|dir>` — an already-present depot (a 1-based listing number or a folder); wins over
   every cache and is used as given;
2. `--week <n>` — a cached content week (`depot_w<n>[-k]` first, then a `<buildid>` cache of that
   week); a miss warns loudly and falls back to the installed build;
3. no flag — the installed build (auto-prepared).

`--week` and `--depot` are mutually exclusive. `--manifest <id>` downloads the exact build with
steamcmd (needs an interactive terminal), stores it in `depots_dir` and keeps it for reuse; the run
prints the exact delete command afterwards.

`--diff` decides how aggressive the diff is. The default `auto` treats a base as **proven** only when
it is an explicit `--depot`/`--manifest` or its week matches the mod's declared week. Against an
unproven base (installed build, unmatched `--week`, unknown mod week) it uses `forward`: the author's
intent only - a row/field the mod dump does not carry is kept at the game value (never removed), and
if the mod ships its own `.EXMOD`, only the rows that spec names are emitted. `--diff 2way` forces the
historical diff (whole-field ops and row removals), and `--diff forward` forces the author-intent
policy even for a proven base.

In the default direct mode the cache is a marker plus only the tables already needed (extracted from
`data.pak` on demand), so `--fresh` prepares/refreshes it rather than dumping every table. For a
full dump run a plain `imc setup data` (it reuses a current dump, else unpacks one), or
`imc setup data --force` (always re-dumps, even in direct mode), or set `use_data_directly=false`
and run `imc setup data`, or unpack the game's `Data\data.pak` yourself and pass it with `--depot`.
`imc setup data --week <n>` / `--depot <num|dir>` caches a stored depot's tables only.

With no `--out`, the result lands in the temp `convert\<modname>` folder together with
`convert-report.md`. `--verify` exits `0` when everything verifies, `2` on a mismatch, and `3` when
the folder has no convertible output. `--force` never selects a base; it only lets a run continue
through clashes (skipped + warning) and never invents values.

The converted folder is a normal mod input:

```powershell
imc D:\work\RealLevels-patch --deploy
```

### 8.8 Review the converted output before shipping (`--edit`)

```powershell
imc convert laanp-RealLevels --week 260 --edit
```

The conversion runs first, then the command pauses **after the output and `convert-report.md` are
written**. The prompt carries the mod folder, output folder, report path and the per-target table, so
the AI can check that only this mod's related rows/fields are in the converted mod. Edits made during
the pause do not re-convert (the files exist already): fix the output and prove it with
`imc convert <mod> --verify <outDir>`, or fix the source and run the conversion again. Cancel keeps
the output and the conversion's exit code. Use `--editid` when an external watcher needs to know the
handshake name up front. Repacking has its own pause that still runs before the merge
(`imc <mod> --edit`).

### 8.9 Authoring mistakes that cause most failures

| mistake | result | fix |
| --- | --- | --- |
| wrong `CurrentFile` dash mapping | change lands in the wrong table or is skipped | verify against the cached game-data path |
| full row copied instead of a delta | unrelated fields overwritten or conflict | include only changed fields |
| missing `EndOfMod` | mod is incomplete | add the final row |
| comments or trailing commas | EXMOD cannot be parsed | strict JSON |
| nested object partially copied | whole object replaced, losing fields | copy the full nested object |
| version bumped in one place only | update checks miss the release | bump EXMOD + `modinfo.json` + readme |
| archive entry path wrong | `.EXMODZ` extracts empty | entry must be `Extracted Mods\<Name>.EXMOD` |

## 9. Repositories

A **repository** is a source of mod metadata. `imc` combines all configured sources into one
searchable list, then downloads from the URLs they declare.

### 9.1 Supported shapes

| shape | example | notes |
| --- | --- | --- |
| GitHub repository with `modinfo.json` | a repo containing archives + one index | the usual community shape |
| single release readme | one document that expands into many mods | CrystalFerrai style |
| gist registry | a gist listing repository links | a list of sources, not mods |
| local registry file | `registry.json` at the selected config base (next to `config.json`) | your own sources, including local folders |
| local mod folder (`lrp`) | `{"url":"<imc:converted>","type":"lrp"}` | indexes a folder of `<mod>/` dirs (`*.EXMOD`, `mod.info`, containers) plus loose containers; no `modinfo.json` needed |
| IMM merge options | generated by `imc setup mergeoptions` | ordinary EXMOD mods in a local source |
| NexusMods registry | the `nmr` entry in `config.registries` (game domain(s), default `icarus`) | anonymous search/metadata; only downloads need a key |

Which sources are active is the ordered `config.registries` array of `{type, url, name}` entries:

```json
{ "registries": [
  { "type": "rj",   "url": "https://firestore.googleapis.com/…", "name": "Project Daedalus Mods Database" },
  { "type": "gist", "url": "https://gist.github.com/…",          "name": "Gist Registry: Icarus Mod Repo List" },
  { "type": "lrf",  "url": "./registry.json",                     "name": "Local Registry File" },
  { "type": "cfr",  "url": "https://github.com/CrystalFerrai/IcarusMods/blob/main/Release/readme.md", "name": "CrystalFerrai Readme Repository" },
  { "type": "nmr",  "url": "icarus",                              "name": "NexusMods Registry" }
] }
```

Array order is the setup and display order, and a type may appear several times (e.g. two local
lists). `name` is the entry's unique identity and display label; an entry named like the built-in
source keeps the historical `repos_<type>.json` snapshot, any other name gets
`repos_<type>__<slug(name)>.json`. A store `registries` value REPLACES the bundled list wholesale —
delete an entry to remove a source, reorder the array to reorder setup, `[]` disables every registry.
An entry with an unknown `type`, a missing `url`/`name`, or the same identity as an earlier entry
warns and is skipped. An explicit `url: ""` disables that source (`rj` still uses its cached
document). A relative `lrf` url resolves against the config store folder first, then the app dir,
`~/.config/<name>` and the per-user data dir.

Registry cells may carry two placeholders, so the same file works on another machine:
`<imc:KEY>` is a config `*_dir` key (`downloads_dir` → `<imc:downloads>`, and `app_temp` for the temp
root); `<env:NAME>` is an environment variable. Both resolve like the keys themselves (relative
values under `app_temp_dir`, null = the shipped default) and work inside a longer URL, e.g. a signed
`https://host/<env:TOKEN>/…`. A token that cannot be resolved skips that source with a `Warning:`
line instead of pointing at a wrong folder. A relative path anchors on the folder `registry.json`
lives in.

NexusMods discovery is anonymous. Downloads use a key from `IMC_NEXUS_API_KEY` or
`credentials.json` (`{"nexus":{"apiKey":"…"}}`) — never `config.json`. Without a key (or on a free
account) the command prints the mod page and the manual / “Mod manager download” path, plus a
`Manual download:` line with the configured `downloads_dir` where the archive belongs.

### 9.1.1 Downloading with a Nexus link

`imc mods download` also accepts your stored marker and the site's own links:

```powershell
imc mods download "nexus://icarus/429"                                  # our marker
imc mods download "nxm://icarus/mods/429/files/3565?key=…&expires=…"    # official link
```

A full `nxm://` link names the exact file and carries the website-minted `key`/`expires` pair, so it
needs **no** API key and works on a free account (one request instead of two). Get it from the mod
page: **Files** tab → right-click **Mod manager download** → *Copy link address* → paste it quoted
(PowerShell splits on `&`). The pair is short-lived: if it is rejected, copy a fresh link. imc treats
it as a credential — it is never stored, cached, written to a sidecar or shown in output or `--json`.
The stored marker and the `file:` column stay `nexus://<domain>/<id>`; `nxm://` is only an input.

### 9.1.2 Downloading with an imc:// link

`imc setup imc-handler` registers `imc://` as a per-user protocol handler, so a click on
`imc://download/Some_Mod` (or the short `imc://Some_Mod`) runs `imc mods download "<uri>"` in a
console. The same forms work manually. `imc://docs/*` is reserved for the MCP resources and never
downloads. Registration is reversible with `imc setup imc-handler --unregister`; `--dry-run` shows
the exact registry key / `.desktop` file first.

The same handler also takes **one http(s) URL**, which is how a download site's "IMC" button links
straight to a file: `imc://https://host/file.zip`, or the form the browser rewrites it to
(`imc://https//host/file.zip` - the `https` becomes the authority and the port is dropped). Both
download the file exactly like `imc mods download "https://host/file.zip"`. Only `http`/`https` are
accepted; `file:`, `javascript:` and other schemes are refused with a grammar error, while **both
accepted schemes really download** (an `http://` link works too, and a redirect may switch between
`http` and `https`). Because the launched window would otherwise close instantly, an `imc://` run ends
with `Press any key to close this window...` (skipped in `--json` mode and when stdin/stdout are not a
real console, so scripts never block).

If a downloaded file looks like a **modpack / merged mod** (its name contains `modpack` or
`merged_mod`, or the archive carries `Icarus/Content/Paks/mods/*Merged_Mod_P.pak`), an interactive
terminal asks `Deploy it now? [y/N]` — default **No**. Non-TTY runs never prompt; they print the
exact `imc deploy "<archive>"` line. Saying yes runs deploy to the configured game mods dir; a
failed confirmed deploy exits `3`. A ready-made merged pack needs no merge - the deploy offer
unpacks and copies its `.pak` as-is.

When the archive **name** declares a compatibility week (`Icarus server modpack - w262.7z`,
`Name_w260_P.pak`), the notice also prints `compat week: w<n>` and, if that is not the current game
build, `caution: built for w<n>, the current content week is w<m> - it may not load in this game
build`. This is a warning only: nothing is blocked and nothing is merged.

Out of the box, `imc` combines a built-in community source list with the local registry.
`imc repos` shows exactly what is active; `imc repos --fresh` refetches the list. Each row reads
`<url> | repoType: <parser> | registry: <source list>`: `repoType` is how that repo's data is read,
`registry` is the list source that delivered it (all of them, joined ` + `, when several did).
`imc repos -s` (or `--simple`) prints just the URLs, one per line — handy for scripts; it is refused
together with `--json`.

### 9.2 Repository commands

```powershell
imc repos                 # list the configured sources
imc repos -s              # only the repo URLs
imc repos --fresh         # refetch the merged source list
imc setup repos           # update the source snapshots
imc setup mods            # reset the mod metadata cache and refetch
imc setup registry.json   # write a demo local registry
```

`imc setup repos` never aborts on one failed source. It reports the failure, keeps the previous
snapshot for that source, and continues with the rest; a failed source can still show a count from
its previous snapshot. One unavailable registry is tolerated as long as another configured entry
still provides repos — the step fails (exit `3`) only when the merged list ends up EMPTY. With no
registries configured (`[]`) it prints the header and exits `0`.

### 9.3 Hosting your own repository

1. Put the archives and a `modinfo.json` in the same directory.
2. Make every `files` URL a raw, directly downloadable URL.
3. Add the repository to a gist registry, or to your local `registry.json`.
4. Run `imc setup repos`, then `imc mods "<your mod>"` to confirm it is listed.
5. Download it once with `imc mods download <owner>/<name>` to verify the URL, the sidecar and the
   readme.

Keep `name` exactly equal to the archive basename. When two repositories list the same name, the
first configured source wins; use `owner/name` to disambiguate.

### 9.4 Per-mod readmes

A repository can point every entry at its own `readmeURL`. `imc` prefers that over the repository
README. A shared author document is narrowed to the section whose heading matches the mod name;
if no heading matches, the whole document is shown. A broken `readmeURL` falls back to the
repository README rather than leaving `--readme` empty.

### 9.5 IMM Merge Options

```powershell
imc setup mergeoptions
```

This turns IMM's 24 "Merge Options" into ordinary EXMOD mods, writes a single-file repository
document next to `imc`, and registers it locally. They then list and pack like any other mod:

```powershell
imc mods "MergeOption"                 # list the generated options
imc "<MergeOption name>" MyMod --deploy
```

Merge options are meant to be applied **after** normal mods. `imc` prints an advisory if one is
not last. Options carry a game-build stamp; after a game update, rerun
`imc setup mergeoptions` so the generated rows match the current tables.

### 9.6 Local mod folders (`lrp`)

An `lrp` source is a plain folder, indexed live on every read (no cache, no miss markers, no
network):

```json
{ "schemaVersion": 1,
  "repos": [
    { "url": "https://github.com/DonovanMods/Icarus-Mods", "type": "mij" },
    { "url": "<imc:converted>", "type": "lrp" },
    { "url": "<imc:packed>",    "type": "lrp" },
    { "url": "file:///D:/Mods/mine", "type": "lrp" }
  ] }
```

- Every `<name>/` folder that carries an `*.EXMOD`, a `mod.info` and/or a container
  (`.EXMODZ`/`.MODPACKZ`/`.zip`/`.pak`) becomes one mod. A folder without any of those is skipped,
  and so are `_imc` and dot-folders.
- Loose container files directly in the folder become mods too, which makes `packed/` searchable.
- Identity comes from the EXMOD header first, then `mod.info`, then the folder/file stem.
- `imc mods <term>` finds them and `imc mods download <name>` copies the file into `downloads_dir`
  (a `file://` payload is copied, never fetched).
- A folder that does not exist yet is an empty source, so the shipped `converted`/`packed` entries are
  harmless before the first convert/pack run.

## 10. Troubleshooting

### 10.1 How to read a failure

- **Exit code** is the reliable signal: `0` success, `1` total failure/usage, `2` partial batch,
  `3` setup or pack failure.
- **stdout** is the result; **stderr** carries warnings, conflicts and errors. A non-empty stderr
  is not automatically a failure; check the exit code. Pack/merge output is tagged
  (`[Mod  x/N] [ACTION]`, `[Pack] [ACTION]`, continuation lines indented to the tag width) and
  colored only on an interactive terminal or with `FORCE_COLOR`; `--json` stays plain.
- Add `--json` for a machine-readable document. A failed JSON run still prints
  `{"ok": false, "error": "..."}` unless a streamed document already started.
- Add `--no-progress` (or `IMC_NO_PROGRESS=1`) to remove the interactive activity line.

A good bug report contains: `imc -v`, the exact command, the exit code, the stderr text, the mod
name and version, the content week, and whether the problem happens with that mod alone.

### 10.2 Symptom -> cause -> fix

| symptom | likely cause | fix |
| --- | --- | --- |
| `imc` is not recognized | not on `PATH` | use the full path or add the install folder to `PATH` |
| game not found / wrong deploy folder | `icarus_content_path` is wrong | fix it in `config.json`; check `imc config --json` |
| setup exits `3` | a tool or download failed | read the step name in the output; rerun that step alone |
| `imc mods` is empty | repositories not fetched | `imc setup repos`, then `imc setup mods` |
| converted/packed mods are not in `imc mods` | no `lrp` source points at that folder, or `converted_dir`/`packed_dir` differ from where the files are | `imc repos` shows the resolved folders; set the dir key or point an `lrp` cell at the real folder |
| search finds nothing | too narrow a filter or a typo | drop filters, try `--fresh`, try the author or id |
| download fails | dead URL, HTML page instead of an archive | open the URL in a browser; report it to the repo owner |
| `No downloadable archive at URL` | the URL is a page, not a raw file, has no archive extension in its path, no sibling index and no `Content-Disposition` file name | download the archive manually and use its path |
| extract fails | corrupt or unsupported archive | re-download; try `--unpacker unrealpak`; check 7-Zip |
| `mods update` sees nothing | missing `.modinfo.json` sidecars | `imc mods meta all --fresh` |
| `MOD WEEK UNKNOWN` | the mod declares no week | pass `--week <n>`, `--depot` or `--manifest` (a mismatch only warns) |
| dependency error (exit `3`) | a required mod is missing or listed later | put the dependency first, or `--force-reorder` |
| merge conflict (exit `3`) | two mods change the same target | reorder, drop one, `--merge-uassets`, or `--force` |
| `REFUSED: not found in the game paks` | the mod ships a **new** asset, not a changed one | pack it as a payload; convert cannot create new assets |
| convert writes nothing | no base game data at all | set `icarus_content_path`, run `imc setup data`, or pass `--week`/`--depot`/`--manifest`; read `convert-report.md` |
| deploy went to the wrong place | wrong `icarus_content_mod_path`, or an unexpected `w<week>` | check `imc config --json` and `imc status --json` |
| game does not load the pak | wrong folder, wrong name, or a stale pak | deploy into `Paks\mods` (or its `w<week>` subfolder); keep the `_P.pak` name imc produces |
| game crashes on load | outdated cooked asset or a real mod bug | isolate the mod, check the build, remove the asset mod |
| mod does nothing | wrong base, overwritten by a later mod, or data changed | test alone, check order, reconvert against the current week |
| everything broke after a game update | base or asset mismatch | update the mods, rerun `setup data`, repack |
| merge options look stale | game tables changed | `imc setup mergeoptions` |

### 10.3 "MOD WEEK UNKNOWN" / base mismatch

`imc convert` prefers the base that matches the mod's declared week. Against a base it cannot prove is
the mod's build (installed build, unmatched `--week`, unknown mod week) it runs `forward` - author
intent: base-only rows/fields are kept, and a shipped `.EXMOD` filters the delta to the rows it names.
A week mismatch is said out loud once and the target is still converted (never `incomplete`). Pass
`--depot`/`--manifest` or match the mod week to make the base proven, or force the historical diff
with `--diff 2way`. When it does not know the week:

```powershell
imc data                         # cached builds + depots
imc week                         # the current week
imc convert MyMod --week 260
imc convert MyMod --depot 1
imc convert MyMod --depot "C:\depots\depot_w260"
imc convert MyMod --diff 2way    # historical two-way diff (removals)
```

`imc convert --force` never selects a base; it only skips clashing targets with a warning. These
base flags are convert-only (`--depot` is shared with `setup data`). A pack/merge always uses the
data cache (or `--data <dir>`); its `--week` selects only the deploy subfolder, and its `--force`
bypasses merge safety.

### 10.4 Merge conflicts

The message names the target and the two mods. Decide which mod should win:

```powershell
# later mod wins on conflicts
imc ModA ModB --force --deploy

# merge disjoint cooked-asset changes
imc ModA ModB --merge-uassets --deploy

# later asset binary wins
imc ModA ModB --force-uassets --deploy
```

Prefer reordering or removing a mod over `--force`. A forced pack can silently lose the part of
the earlier mod that clashed.

### 10.5 "The game crashes when my mod is installed"

Work from the outside in:

1. **Remove all mod paks** from the game mods folder and confirm the game starts.
2. **Add one mod at a time.** A crash with a single mod is that mod's problem; a crash only with
   two mods is a conflict.
3. **Check the week.** A mod built for an older build may load but crash.
4. **Check whether it is an asset mod.** Cooked `.uasset` / `.uexp` files are version-locked. A
   data-only fix cannot repair blueprint bytecode.
5. **Re-test alone**, without the mergepack, to rule out the merge.
6. **Ask the author** with the mod name, version, week, game build and the crash context.

A crash that appears only after a game update is almost always an outdated asset or a row that
changed shape. The fix is an updated mod, not a different merge flag.

### 10.6 "The mod is installed but nothing changed"

- Did you `--deploy`? A built pak in the output folder is not installed.
- Is it in the right folder? Check `icarus_content_mod_path` and the `w<week>` subfolder.
- Is another mod overriding the same row? Test it alone.
- Does the mod target a different table row than you think? Read its readme and EXMOD.
- Did the game update change the row? Reconvert or update the mod.
- Is it a data-only mod trying to fix compiled logic? It cannot.

### 10.7 "My mod works, but another mod stopped working"

That is a merge conflict or an order problem. The later mod wins. Reorder the inputs, or merge
the two changes into one mod. Use `--force` only when you accept losing the clashing part.

### 10.8 Convert refuses or mismatches

- `REFUSED: not found in the game paks` appears in the merge/pack path, not in `imc convert`. The
  asset is new: convert carries it verbatim as payload, and the pack keeps it as a payload file.
- `--verify` exit `2` — the existing output does not match a fresh conversion (a table or a payload
  byte). Reconvert into a clean folder; do not hand-edit generated files.
- "Nothing written" — no provable base. Read `convert-report.md`; pass a base explicitly.
- A mod with table removals cannot become a pure EXMOD table delta; use `--format patch` (or let the
  default `auto` put the whole table half into the CrystalFerrai folder). Assets never force this.

### 10.9 The scheduled run found no mods

`mods update` only sees downloaded mods with `.modinfo.json` sidecars. Run:

```powershell
imc mods meta all --fresh
```

once, or `imc setup migrate` if the store came from Icarus Mod Manager. Also check that the
scheduled task uses absolute paths and the same `config.json` as your interactive shell.

### 10.10 Deploy went to the wrong place

- `icarus_content_mod_path` is **relative to** `icarus_content_path`.
- A bare `--week` adds a `w<week>` subfolder.
- `imc config --json` shows the resolved `gameMods` deploy path (top-level key).
- `imc status --json` shows whether the newest built pak is actually deployed.

## 11. Automation and AI assistance

### 11.1 The contract

- Exit codes: `0` success, `1` total failure/usage, `2` partial batch, `3` setup/pack failure.
- `--json` on every command; stdout is machine-only, warnings go to stderr.
- `mods download` / `mods extract` / `mods update <names>` stream NDJSON: one object per item,
  then a final summary.
- `mods update` / `mods update all` skip pinned mods; `updateAll.pinned` / `updateAll.pinnedMods`
  report what was skipped. The bare compare labels pinned records (`pinned`, `pinnedVersion`) and
  ends with `- pinned:` / `- pinned (permanently):` name lines when the store is non-empty.
- `imc mods pin` / `imc mods unpin --json` return the pin store document (`pins`, or the
  added/removed/permanent/restored lists on a mutation; pinned rows carry `permanent: true`,
  `version`, `file`, `base`).
- `imc status --json` is the offline "needs repack / needs deploy" verdict.
- `imc mods update` (bare) is informational and always exits `0`; read `summary.updates`.

The full PowerShell and Bash recipes are in [`AUTOMATION.README.md`](AUTOMATION.README.md).

### 11.2 A safe weekly script

1. `imc game updates` and `imc status --json` — decide whether anything changed.
2. `imc setup data` when the game build changed.
3. `imc mods update all --json` — download; keep `updateAll.updatedMods`.
4. `imc mods extract @($res.updateAll.updatedMods)` (PowerShell) — re-extract exactly those names.
5. `imc --modlist mods.txt --deploy --week --json` — build and deploy.
6. `imc status --json` — confirm.

Never deploy after a failed pack. Never run `--force` in an unattended script unless you have
decided that losing the clashing change is acceptable.

### 11.3 Asking an AI for help

The quickest route is the AI help session:

```powershell
imc help          # or: imc ai
imc help "why does my pack crash when the server loads two mods?"
```

It resolves your paths, computes the current content week, writes
`<edits_dir>\prompt.<id>` + `prompt_data.json.<id>`, and pauses:

- an optional question after the keyword (quote it; bare words are joined) is answered first — no
  START menu;
- `e` launches the configured agent from `config.ai_agents` with that prompt;
- any other key closes the session (exit `0`); ESC/Ctrl+C cancels (exit `1`);
- `--no-wait` writes the files and exits (no pause, no signals, no AI);
- `--json` implies `--no-wait` and prints one session document (docs sources, paths, week,
  tools, agents, your question and the resolved `Icarus.log` locations) — no editing or launching;
- `--prompts` prints the prompt catalog (each prompt's purpose, placeholders and text, plus the
  override files it loaded) and exits; it never opens a session.

For a **crash or a mod that does not load**, the prompt lists the `Icarus.log` locations it found:
the configured client/server install (`<install>\Icarus\Saved\Logs\Icarus.log`), the UE per-user
default (`%LOCALAPPDATA%\Icarus\Saved\Logs\Icarus.log`) and the newest `Icarus-backup-*.log` files.
The AI is told what to look for (`LogPakFile`, missing rows/properties, asset and crash lines) and
to correlate the log with `imc status` / `imc mods list`. `imc` never reads the log body itself. If
your server moved its Saved folder (`-UserDir=`, `-saveddirsuffix=`) or log (`-LOG=`, `-ABSLOG=`),
give the AI that exact path; when no log is found it asks instead of guessing.

To **edit/debug a mod** with the same AI, the help prompt hands off to the repack pause:

```powershell
imc <mod> --edit          # writes prompt.<id>; press e to launch the agent
imc <mod> --out <dir> --json   # verify the edit before deploying
```

Press `e`, make the changes in the extracted folder (and its `*.EXMOD`), then write a summary into
`continue.<id>` (or a reason into `cancel.<id>`) and press any key. Never deploy a failed pack.

Every prompt — repack `--edit`, convert `--edit`, and `imc help` — is a template in the packaged
`prompts.json`; a `prompts.json` in a Config-Location is deep-merged over it, so you can override
the wording without touching code. The catalog (`imc help --prompts`) names each prompt, what it is
for and the placeholders it expects.

The prompt tells the AI to run `imc --help` for the command surface and `imc config --json` for
the effective settings, to read this FAQ first (and the repository wiki for binding contracts), and
to inspect before changing anything. Its `=== START ===` block tells the AI to use its question
tool (not plain text) for the a/b/c/d next-step choice and wait for the answer. It shows **local
document paths when they exist, GitHub URLs otherwise**; it never pastes the document bodies.

If no AI harness is detected, a TTY shows the OpenCode instructions and a menu: `1` opens the
OpenCode docs/install page, `2` repeats the instructions, `3` exits. The same text is available
any time with `imc setup opencode`. Default commands and `imc help` never install a harness (they
only show the commands); the explicit `imc setup opencode now` installs the pinned internal
OpenCode copy and verifies it with a headless model check. OpenCode detection uses the resolved CLI
described in [7.7](#77-pausing-before-the-merge---edit) (internal instance, desktop bundle,
`opencode-cli`, or legacy `opencode` verified with semver); a configured agent is installed when
its `detect` command exits `0` (default `<first cmd token> -v`) or `detect: true`.

If your AI client speaks MCP, `imc start mcp` exposes the whole CLI as MCP tools over Streamable
HTTP on `http://127.0.0.1:7331/mcp` (config `mcp_http_host`/`mcp_http_port`); `--host <ip>` /
`--port <n>` override the bind for one run (e.g. `imc start mcp --host 0.0.0.0 --port 8100`; `0.0.0.0`
has **no authentication**). `imc start mcp-stdio`
is the same surface over stdio. Register the server once, then ask the agent for commands — every
tool call is the real CLI with `--json`. See
[`COMMANDS.README.md`](COMMANDS.README.md#start-mcp-server).

When asking an AI manually (or if you use `--no-wait` to forward the prompt), the most reliable
context is still:

- this FAQ, `imc --help` and `imc config --json` (redact personal paths if you share it);
- the exact command, exit code and stderr;
- the mod name, version and content week.

Ask the assistant to **check the base week and the mod format first**, then propose the smallest
change. Do not let it guess a game-data path or a table field; both are verifiable with
`imc config`, `imc data` and the cached game data.

### 11.4 Safety rules

- Back up `config.json` and your `mods.txt` before a big change.
- Keep your own mod sources outside the managed extracted folder; `mods extract --force`
  overwrites edits there.
- Do not delete the game-data cache while a pack is running.
- Do not publish a pack built with `--force` without checking what was lost.
- Remove mod paks from the game folder to uninstall; do not delete game files.

## 12. Glossary and cheat sheet

### 12.1 Glossary

| term | meaning |
| --- | --- |
| **base** | the game-data snapshot used for a merge or conversion |
| **build id** | the game's internal build number (`required_version`), not a week |
| **content week** | the Friday update number, `w1` = 2021-12-10 |
| **deploy** | copy the built pak into the game's mods folder |
| **EXMOD** | JSON mod specification |
| **EXMODZ** | ZIP containing one EXMOD |
| **MODPACKZ** | ZIP mod container from `imc pack` (payload + recipe/rebuild sources) |
| **mergepack** | the single pak produced from several merged mods |
| **modbundle** | an archive containing several mods |
| **modinfo.json** | a repository's index of mods and download URLs |
| **`.modinfo.json`** | a sidecar next to one downloaded archive |
| **pak** | Unreal package file; the game's mod container |
| **patch** | a CrystalFerrai-style base-relative change document |
| **sidecar** | metadata stored next to a downloaded or extracted mod |

### 12.2 Command cheat sheet

```powershell
# setup and state
imc setup all
imc config --json
imc week
imc status
imc data
imc game updates
imc repos

# find, download, extract
imc mods "term"
imc mods -f "author:Name" -f "week:260"
imc mods download <name|id|url>
imc mods extract <name|path>
imc mods meta all --fresh

# update
imc mods update
imc mods update all
imc mods extract <updated names>

# pack and deploy
imc <mod> --deploy
imc <modA> <modB> --deploy
imc --modlist mods.txt --deploy --week
imc <modA> <modB> --merge-uassets --deploy

# container instead of a pak (no deploy)
imc pack <mod> --type exmod
imc pack <modA> <modB> --type mixed
imc pack <mod> --type patch --name "<base>"
imc pack <mod> --type none --with-data

# deploy an already-built pak (no repack)
imc deploy
imc deploy <mod> --target <folder|url>
imc deploy <mod> --compress
imc deploy <mod> --compress zip --withpath   # Icarus\Content\Paks\mods layout

# convert and author
imc convert <mod> --week <n>
imc convert <mod> --week <n> --verify <dir>
imc convert <mod> --week <n> --format exmod
imc convert <mod> --week <n> --format patch
imc convert <mod> --week <n> --diff 2way
imc convert <mod> --week <n> --edit
imc <mod> --edit --deploy

# self-update
imc update
imc update latest
```

### 12.3 The one rule to remember

**A mod is only as good as the game build it was made against.** When something behaves
strangely, check the week and the base before changing flags. `imc data` and `imc week` tell you
what you have; `imc status` tells you what is installed.

## License and third-party notices

`imc` is MIT-licensed. Third-party code and code ported or derived from a third-party source -
including the Apache-2.0 **CrystalFerrai/IcarusModManager** `cfp` patch channel - are listed with
their copyright notices and full license texts in
[THIRD-PARTY-NOTICES.md](https://github.com/BananaAcid/icarus-mod-cli/blob/main/THIRD-PARTY-NOTICES.md).
`LICENSE` and `THIRD-PARTY-NOTICES.md` ship with every release.
