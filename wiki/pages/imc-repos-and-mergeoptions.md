---
type: entity
area: repos
updated: 2027-01-02
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-04-todo-download-nxm-nexus, 2026-12-18-todos-ue4ss, 2027-01-01-user-handler-modpak-rework]
as-of: 0.3.248
---

# Repo sources, parsers, and IMM merge options

Two deliberately separate layers, so a new source or a new repo format is ONE table entry:

| layer | module | answers |
| --- | --- | --- |
| registries | `app/registries.ts` | **WHERE** the repo list comes from |
| parsers | `app/repo_parsers.ts` | **HOW** a repo's data is read |

The two ids are **different axes** even when they share a spelling (`nmr`, `cfr`): the registry
is the list source that DELIVERED the repo, the parser is how its data is READ. A registry can
deliver a repo parsed by any parser — `lrf` (local `registry.json`) commonly delivers `mij` and `lrp`
refs. `imc mods registry:<x>` selects the first axis (a registry type id OR a configured entry
name), `repotype:`/`repositoryType:` the second; the listing prints both (`repoType: … | registry: …`),
and a repo delivered by several registries lists all of them.

## Registries (`REGISTRIES`)

Each entry is `{ id, title, parse(input), load(ctx) }`: `parse` is pure over already-loaded text;
`load` fetches/reads the source itself.

| id | title | source |
| --- | --- | --- |
| `rj` | Project Daedalus Mods Database | Firestore `repos.json`, with the download ladder `url` -> cached raw document (`repos.json`) -> IcarusModManager's `repos.json` (no pastebin fallback) |
| `gist` | Gist Registry: Icarus Mod Repo List | GitHub gist comments, `REPO->[<parserid>->]<url>` markers |
| `lrf` | Local Registry File | local `registry.json`; relative `url` resolves config-store folder first, then the config-location ladder |
| `cfr` | CrystalFerrai Readme Repository | one whole-repo release readme, expanded into every mod |
| `nmr` | NexusMods Registry | configured game domain(s), e.g. `https://www.nexusmods.com/icarus` |

### Config list (`config.registries`)

The active sources are the ordered `config.registries` array of `{type, url, name}` entries
(0.2.187; replaces the five retired `dl_repo*` config keys): multiple entries per type allowed,
array order = setup/display order, `name` is the unique identity + display label. A store value
REPLACES the `package.json` default list wholesale (add/remove/reorder; `[]` = no registries); there
is no per-entry `enabled`.

- `resolveRegistryEntries()` validates the list: unknown `type`, missing `type`/`url` key/`name`, or a
  duplicate identity warns and skips that entry. An explicit `url: ""` is valid (source disabled; `rj`
  then serves its cached raw document).
- Entry key: `name === REGISTRIES[type].title` -> key = `type` (keeps `repos_rj.json` etc.);
  otherwise `<type>__<slug(name)>` (snapshot `repos_<key>.json`, raw cache `repos_<key>.raw.json`; the
  historical rj raw cache stays `repos.json`).
- Provenance stores entry KEYS; the JSON/text surfaces resolve them to `{type, name}` through the
  active entries. A legacy/unknown key falls back to its `<type>__` prefix.
- `lrf` entry `url`: absolute / `file://` as-is; a relative value resolves against the config store
  folder first, then app dir -> `~/.config/<name>` -> per-user data dir.
- `nmr` entry `url` accepts a domain, a comma list, or `https://www.nexusmods.com/<domain>`.
- `setup registry.json` / `registerLocalRepo` use the first configured `lrf` entry.
- `imc setup registry.json` seeds `registry.json` from the first `lrf` entry url and the top-level
  `package.json` key `registryTemplate` (not a config key); with no `lrf` entry it errors
  `no lrf registry configured`. It never clobbers an existing file — a second run prints
  `already exists - left untouched`.
- `cfr.load` and `nmr.load` do **zero** network work; the parser fetches the document later.
- `nmr` is config-derived: its entry `url` is the comma-separated game domain(s); its refs come from
  `readLocal`, so a domain change applies without `setup repos`.

## Parsers (`REPO_PARSERS`)

Each entry is `{ id, title, fetchModInfo, fetchReadme?, readmeUrl?, modReadme?, modFileData?, resolveFileUrl?, modinfoUrl }`.

- **`mij`** ("ModInfo JSON") carries the entire former GitHub machinery: `.src.json` hint-first
  refetch, the sequential 2×4 branch/filename ladder, `.miss.json` negative caches, the readme ladder.
- **`mir`** ("ModInfo Repository") reads ONE document carrying `files` names + `filesData` payloads.
- **`lrp`** ("Local Repository Path") indexes a LOCAL FOLDER live (see below).
- **`nmr`** ("NexusMods Registry") discovers mods over anonymous GraphQL v2 and resolves a real
  download URL lazily at download time (see the NexusMods section below).

## Local repo folders (`lrp`)

`{"url": "<folder or file:// URL>", "type": "lrp"}` makes a plain folder searchable. `app/repo_parsers.ts`
reads it on EVERY access: no cache, no `.miss.json`, no network, so a convert/pack run shows up on the
next `imc mods`.

- One mod per `<name>/` folder that carries an `*.EXMOD`, a `mod.info` and/or a container from the
  archive-kind table (`.EXMODZ`/`.zip`/`.patch.zip`/`.MODPACKZ`/`.MODPAK7z`/`.MODPAKZ`/`.patch.7z`/
  `.7z`/`.pak`; longest-suffix match so `.patch.zip` is not `.zip`). A folder with none of those is
  skipped, and so are `_imc` and dot-folders. Loose container files directly in the folder are mods
  too (this is what makes `packed_dir` searchable); each maps to its own `files` key (e.g.
  `patchzip`, `patch7z`, `modpak7z`, `modpakz`, `modpackz`, `7z`) and stem.
- Identity: EXMOD header first, then `mod.info`, then the folder/file stem. `files` values are
  `file://` URLs, so `mods download` COPIES them (the `copyLocalModFile` path) instead of fetching.
- A missing folder (ENOENT) is an EMPTY repo - the shipped `<imc:converted>`/`<imc:packed>` entries
  exist before the first convert/pack run. A file where a folder is expected, or an unreadable
  folder, is an error for that ref.

## URL placeholders (`registry.json`)

`app/repo_placeholders.ts` (`expandRepoUrl`, pure; env/config/path helpers injected) expands two tokens
in a LOCAL registry cell, then normalizes the result:

- `<imc:KEY>` - a config `*_dir` key without the suffix (`downloads_dir` -> `<imc:downloads>`; the full
  spelling works too). `app_temp`/`app_temp_dir` is the resolved temp root. The value resolves exactly
  like the key itself: relative under `app_temp_dir`, null/absent = the shipped `package.json` default.
  An unknown key skips the cell.
- `<env:NAME>` - an environment variable; unset or empty skips the cell.
- Both may sit inside a longer URL (`https://host/<env:TOKEN>/x`), which is the point: no secret and no
  machine path in the file.
- A failed token drops that ONE ref and reports `Warning: Repo source <token> is ... - entry skipped`
  (through `printRepoWarnings`); a token left in a path would silently point nowhere.
- Normalization: a scheme URL stays verbatim; `file://` is canonicalized (a drive path or a relative
  tail both work); an absolute path becomes a `file://` URL; anything else resolves against the folder
  `registry.json` lives in. One helper (`resolveLocalRegistryRefs`) serves both the fresh-cache overlay
  and the rebuild, so the two paths cannot disagree - local rows print as `file:///...` either way.

## Per-mod readmes (`readmeURL`)

A `mij` entry may declare its own `readmeURL` (top-level; `readmeUrl` accepted). It **wins over the
repo-level README ladder** — a repo README is a whole-repo changelog, so using it for `--readme`
showed the wrong text for multi-mod repos (SalJam55's modinfo points `SalJam_SuperTeslaCoil` at
`SalJam_Individual_Mod_ReadMe.md`, not at the repo README). Resolution:

- absolute http(s) is normalized (GitHub `blob`/`raw` → raw); an extensionless URL that 404s is
  retried with `.md`/`.txt` (authors publish `.../ReadMe` for `ReadMe.md`);
- relative values anchor on the DECLARING document (a local `file://` repo's directory or the
  remote modinfo URL);
- a shared document is narrowed to the section whose `#`…`######` heading matches the entry name
  (exact normalized match first, then containment); no matching heading returns the whole document;
- no `readmeURL`, an unresolvable one, or a failed fetch falls back to the repo-level README (the
  declared readmeURL is preferred, but a broken one never leaves `--readme` empty).

`--readme`, `--json --readme`, `mods download`'s saved `.readme.md` and `mods meta`'s sidecar all
use this one rule (`readmeForMod` → parser `modReadme`). Cached per URL under
`readme_cache/<owner>__<repo>.url.<name>.<sha1>.md`; `--fresh` refetches.

## Mod dependencies (`dependencies`)

An EXMOD manifest (not `modinfo.json`) may declare `dependencies` — the mods it builds on. A repo
does not need to model this: `imc` reads each authored spec and enforces the order at pack time,
using the same ID/name matching as a `<mod>` positional. The rules (D1-D3: present + merged first,
`--force-reorder`/`auto_reorder_dependencies`, `--force` continues) live in
[merge rules](imc-merge-rules.md#exmod-dependency-ordering-d1-d3-01111). A `modinfo.json` entry
keeps its own `readmeURL`/`imageURL`/`files` shape; `dependencies` is author metadata the repo index
passes through untouched.

**Ids are short and stable; the long form is a display title only.** `resolveRepoId()`: empty id =
`mij` silently; a registered id matches case-insensitively; **any other non-empty string is kept
verbatim** as a forward-compatible type tag — no warning, no `mij` fallback. `repoParserFor(unknown)`
returns `null` and every dispatcher skips that repo (no parser, no network).

## Reference shape — the pair is the identity

In memory every repo is `{ url, repoid, registries? }`; the **pair** `(url, repoid)` is the identity
everywhere (dedupe, memo keys `repoKey` = `url + '\n' + repoid`, caches). The same URL under two
parsers is two different sources on purpose. `registries` is **provenance**: the registry ids that
delivered the ref, UNIONed when the same pair arrives from several registries (a repo listed in both
`repos.json` and `registry.json` names both), so `imc mods registry:<x>` matches any delivering
source and the listing names all of them.

- Naming shorthands: gist comments and JSON string cells use `[<parserid>->]<url>`; JSON object cells
  use `{url, type}`.
- **Only persisted files spell the field `type`.** `repo_parsers.ts` owns `StoredRepoRef` /
  `isStoredRepoRefArray` / `toStoredRepoRefs` / `fromStoredRepoRefs`; `main.ts` converts at the
  `readJson`/`writeFileAtomic` boundary, so no registry or dispatcher learns the disk spelling.
- The retired `{url, repoid}` spelling is still READ from a user registry document (with a warning) so
  existing files keep working; it is never written again. Snapshots and caches stay STRICT: a
  `repoid` cell there fails the shape guard and is ignored (users rerun `imc setup repos`).

## Caches (`<APP_TEMP>`)

| file | meaning |
| --- | --- |
| `repos_<key>.json` | parsed refs snapshot of ONE active entry (`[{url, type}]`; the file name IS the entry key, so no provenance field) |
| `repos.json` / `repos_<key>.raw.json` | raw `rj` source document cache (`repos.json` for key `rj`, the per-entry name otherwise) |
| `repos_cache.json` | merged, pair-deduped list `{repos: [{url, type, registries}], fetchedAt}` (window: `repo_cache_timeout`); `registries` holds entry keys; a cache missing an active key is rebuilt from the live sources |
| `modinfo_cache/<owner>__<repo>.json` | per-repo modinfo (other parsers: `<base>.<repoid>.json`) |
| `files_cache/nmr/<gameId>-<modId>.json` | one Nexus mod's file list (lazy, only at download) |
| `readme_cache/nmr/<gameId>-<modId>.txt` | one Nexus mod's description converted to Markdown (lazy, only at `--readme`) |
| `readme_cache/...` | per-repo readme; `cfr` also writes one slice per release |

`<APP_TEMP>` is the store-resolved `app_temp_dir` (package default `.\.cache` next to the app;
explicit `null` = `.temp`), pushed into the parser context by the CLI; the bare module's `REPO_CTX`
derives the same package defaults (`app_temp_dir` resolved against the app dir, `info_cache_timeout`,
`debug`) until `setRepoParserContext()` runs.

`readLocal` (`lrf`, `cfr`, `nmr`) means a LIVE registry is re-read by the merged-list builder instead
of being served from its snapshot. A FRESH `repos_cache.json` is still overlaid with the live refs
(and every cached ref those entries delivered is dropped, matched through its `registries`
provenance), so editing `registry.json` or the `nmr`/`cfr` entry url applies on the next command — an
unconfigured source contributes none, so its stale cached ref disappears.

## `setup repos` output contract

Line 1 is exactly `[Setup] [repos] sources:` (human mode; `--json` stderr keeps the raw
`Setup repos sources:`), then one `[Setup] [repos] <entry name> (<count>) <configured source> ->
<snapshot>` line per ACTIVE entry in config order, then `[Setup] [repos] Repos cache updated:
<bool> => <...>/repos_cache.json` and `[Setup] [repos] Total unique repos: <n>`.

**Failures are a report, never an abort.** The registry layer records the reason in
`RegistryLoadResult.error` and never prints network errors itself; the command prints
`FAILED Repo download: <error>[ - kept the previous repos_<key>.json]`. A failed source still shows a
count from its previous snapshot; a 0-ref result never overwrites a snapshot (live registries are
exempt). The walk always continues, then rebuilds the merged cache. An unavailable registry is
tolerated while another configured entry still provides repos; the step fails (exit 3) only when the
configured registries yield an EMPTY merged list (no entries configured -> exit 0). Snapshots of
entries no longer configured are pruned (never `repos_cache.json` or `*.raw.json`).

## `imc repos`

The text output is one mods-listing row per repo (same palette/gate as `imc mods`):
`<url> | repoType: <parser title> | registry: <delivering entry names>`. The URL is the `name`
anchor (bold), both keywords are underlined `registry` fields with blue values (`printModRow`), so
colors appear only on an interactive stdout or under `FORCE_COLOR` and a piped run stays plain. An
unknown parser id keeps its own id as the `repoType:` title; `registry:` joins several delivering
entries with ` + `. `imc mods list` shares the handler and therefore the row.

`-s` / `--simple` prints only the repo URLs, one per line, plain text (no columns, never colored even
under `FORCE_COLOR`); it works on `imc repos` and `imc mods list` and is refused together with
`--json` (`--simple/-s only hides text columns - --json always carries every field`), like a mods
listing. The MCP tool `imc_repos` exposes the flag as `simple` (text only).

`--json` prints `{repos: [{url, type, typetitle, registries}], total}` — the JSON surface renames the
in-memory `repoid` to `type`, and `registries` lists the delivering list source(s) as `[{type, name}]`
(`type` = lowercase registry type id, `name` = the configured entry name; also the shape
`imc mods --json` uses). A local cell prints its resolved `file:///...` URL (`lrp` rows say
`Local Repository Path`), never the raw `<imc:…>` token.

## NexusMods Registry (`nmr`)

Discovery is **anonymous** (verified live 2026-12-03); every download link still needs a key.
Nexus requests send `Application-Name: icarus-mod-cli` + `Application-Version: <package.json
version>` (Nexus API docs: stable name, current release version).

- `fetchModInfo` asks GraphQL v2 (`POST https://api.nexusmods.com/v2/graphql`) for the game id, then
  pages `mods(filter: {gameDomainName: [{value, op: EQUALS}]})`. The observed server page cap is
  **80** nodes even when `count: 100` is requested, so `NMR_PAGE_SIZE = 80`; one listing is capped at
  2000 mods. Adult-content rows are **included** and flagged `nexusAdultContent`; the listing never
  drops them. Result is cached like every parser (stale-on-failure).
- A listing entry stores `files: { nexus: "nexus://<domain>/<modId>" }` plus `nexusDomain` /
  `nexusGameId` / `nexusModId` and the `nexusAdultContent` flag. **No per-mod request happens while
  listing.**
- `--readme` is lazy and per mod: `modReadme` asks the anonymous `mod(modId, gameId)` query for the
  full `description` (not the short `summary`), normalizes it to Markdown with
  `nmrDescriptionToReadme` and caches the result under `readme_cache/nmr/<gameId>-<modId>.txt`.
  Nexus serves descriptions as BBCode (`[b]`/`[i]`/`[s]`/`[u]`, `[url=…]`, `[img]`, `[youtube]`,
  `[list]`/`[list=1]`/`[*]…[/*]`, `[quote]`, `[heading]`, `[line]`, `[code]`, `[spoiler]`,
  `[size]`/`[color]`/`[font]`/`[center]`) mixed with `<br />`, HTML block tags and entities. The
  converter maps emphasis to `**`/`*`/`~~`, lists to bullets/numbers (nested lists indented,
  `[list=N]` starting at N), links/images to `[](…)`, quotes to `>`, headings to `##`, `[line]` to
  `---`, `[code]` to a fenced block (content literal; `<br />`/entities inside decoded), drops
  cosmetic wrappers while keeping their text, turns HTML `<li>` into bullets, strips leftover tags,
  decodes entities AFTER stripping (an escaped `&lt;b&gt;` stays literal), preserves unknown
  bracketed text and collapses blank runs. When the description is empty or unreadable it falls back
  to the listing `description` (summary).
- An `nmr` entry's primary mod id is `nexusmods/<modId>` (e.g. `nexusmods/429`); the bare numeric id
  stays a secondary match spelling, so `id:429` keeps working.
- `resolveFileUrl` runs only at download. Marker/short link: one anonymous `modFiles(modId, gameId)`
  query (primary file first, then `MAIN`) cached under `files_cache/nmr/`, then the v1
  `…/v1/games/<domain>/mods/<id>/files/<fileId>/download_link.json` call with the `apikey` header
  plus the Application headers.
- **Link operands (0.1.125, 0.2.209)**: `mods download`/`update`/`deploy` also accept the site's
  `nxm://<domain>/mods/<id>/files/<fid>?key=&expires=` link (and the marker). A full link pins the
  file: one `download_link` call plus, on 200 only, a best-effort cached anonymous `modFiles(modId, gameId)`
  lookup for the exact `fileId` (failures ignored) supplying download filename/extension metadata. The pair
  authorizes the free-account download **on top of** the required API key, never instead of it. Without a
  key the resolver stops before any request (even with a pair) and names the free-key URL. The pair is a
  credential and the marker/`file:`/`--json.file` stay `nexus://<domain>/<id>`. Opaque CDN URLs save under
  a meaningful name with the canonical archive extension (Content-Disposition > metadata > entry name,
  post-verify magic sniff last; see [Nexus link operands](imc-nexus-links.md#download-filename-and-archive-extension-02209)).
  Rules, 401 classification and redaction sinks live in [Nexus link operands](imc-nexus-links.md).
- Key resolution (`app/repos/credentials_nexusmods.ts` `readNexusApiKey`): env
  `IMC_NEXUSMODS_APIKEY` > config `nexusmods_apikey` > legacy env `IMC_NEXUS_API_KEY` >
  `<app dir>/credentials.json` (`{"nexus":{"apiKey":"…"}}`, flat `nexus_api_key` alias);
  empty/whitespace is absent. Free key: `https://www.nexusmods.com/settings/api-keys`. `imc config`
  masks secret-like values as `***`; the key is never logged or echoed.
- No key: fail fast before any request with the free-key URL, the mod page and the manual /
  “Mod manager download” path, then a `Manual download:` line naming the configured `downloads_dir`
  where the browser archive belongs. `401` JSON `message` is pattern-matched: "valid API Key" = bad
  key, "authentication method" = missing auth, else a pair means rejected/expired; raw response
  text is never echoed. Free account `403`: the page + manual message, not a raw HTTP error.
  `410` (expired link), `429` (quota) and a failed transfer/verification each get a specific line;
  the manual line is repeated because the browser route still works.
- `modinfoUrl` is the repo-level catalogue page; every listed mod's `modinfo` is its own page
  (`.../mods/<id>`, via `entryModinfoUrl`), and that same page is its `readmeURL`.
- Config: the `nmr` entry(s) in `config.registries` (default entry url `icarus`; url accepts a domain,
  a comma list or `https://www.nexusmods.com/<domain>`; `""` = disabled). The registry id and parser id
  are both lowercase `nmr` (`source: 'nmr'`, cache dirs `*_cache/nmr`).

## IMM Merge Options + the `mir` repo

**The problem**: IMM applies its 24 "Merge Options" as an internal post-merge pass. Those edits exist
only inside IMM — nothing is re-importable and nothing of ours can re-apply them.

**Option A (user decision): enumerate them as REAL EXMODs.** IMM re-import compatibility is a hard
requirement, so each option is an ordinary `Rows: [{CurrentFile, File_Items}]` EXMOD generated from the
CURRENT game tables — it merges through the normal F1/F6 delta channel. No new merge channel, no rule
channel; F1/F6/F7/F10 untouched. Rejected: a CLI merge-option flag set, a `bundle` parser with a
separate map, EXMOD-as-the-repo-document.

- **Generator**: `app/merge_options.ts` is PURE. `MERGE_OPTIONS` holds the 24 defs
  `{id, title, description, experimental?, targets, build(tables)}`. `buildMergeOptionSpecs()` throws
  when a target table is missing — a stale cache is a setup failure, never a silent partial bundle.
- **Readmes are IMM's own text (v0.1.92)**: `IMM_OPTION_READMES` holds the 21 readmes IMM ships,
  verbatim. Only the three extra crafting options (Player Crafting, Workshop Crafting, No Requirements)
  keep generated markdown.
- **Identity is IMM's verbatim id**, including `MergeOption-Reduced Crafting %25` / `%50`. `name` stays
  verbatim (re-import matches on it) while the on-disk FILE name drops the URL-escape marker
  (`%25` → `25`). The generator strips `%` before sanitizing so the escape's digits survive.
- **`Object.assign` consequence**: the merge replaces a nested field wholesale, so `StatsGranted` and
  `Inputs` are emitted IN FULL.
- **`imc setup mergeoptions`** (last in `setup all`) produces two artifacts from one pass:
  1. `<app dir>/mergeoptions_repo.json` — a single-file `mir` document with `files` names and
     `filesData` payloads (`base64,...` and `data:plaintext,...`), uploadable to GitHub as-is;
  2. the same document registered in the local `registry.json`, with `<APP_TEMP>/repos_cache.json`
     deleted so the next repo read sees it. **Nothing is unpacked** — payloads stay inline.
  `week` is `All`, `author` is `icarus-mod-cli`.
- **Staleness**: every spec carries a `gameBuildId` stamp; the pack flow warns per option whose stamp
  differs from the installed buildid (`run "imc setup mergeoptions"`).
- **Ordering advisory (not an abort)**: IMM applies options AFTER all mods, so a `MergeOption-*` input
  that is not LAST prints a stderr advisory. The merge order stays the user's (F6).
- **Three rules have no ground truth** (undocumented IMM behaviour) and ship best effort, marked `experimental`:
  Reduced Crafting rounding, the Slots cap (`SLOT_CAP = 100`), and Creative Mode's exact rewrite.

### `mir` document shape

```json
{ "mods": [ { "name": "...",
              "files":     { "exmod": "My Mod.EXMOD", "readme": "My Mod.md" },
              "filesData": { "exmod": "base64,ewogICJu...",
                             "readme": "data:plaintext,# My%20Mod%0A..." } } ] }
```

- **Value rule**: `filesData[key]` present and non-empty → bytes are inline and `files[key]` is the
  FILE NAME. Otherwise a `files[key]` carrying a URL scheme IS a URL (`file://` made absolute against
  the document's own directory); any other non-empty value is a path relative to the document. Without
  a declared name the extension comes from the KEY via the archive-kind table (`exmod` → `.EXMOD`,
  `pak` → `.pak`, `exmodz` → `.EXMODZ`, `zip` → `.zip`, `patchzip` → `.patch.zip`, `modpackz` →
  `.MODPACKZ`, `modpak7z` → `.MODPAK7z`, `modpakz` → `.MODPAKZ`, `patch7z` → `.patch.7z`, `7z` →
  `.7z`; unknown keys → `.<sanitized-key>`).
- **Readme keys are metadata, never a mod file**: `resolveMirDoc` drops every key matching `/readme/i`
  from `files`, so `pickModFile` can never pick a readme as the download container.
- **Nothing is materialized (v0.1.91)**: `resolveMirDoc()` keeps the declared name and strips
  `filesData`; bytes are handed out on demand by `unpackMirPayload()`. A parse/listing run writes
  nothing.
- **Hard error**: a REMOTE document declaring `file://` references is rejected — a remote repo cannot
  point at local files.
- **`.EXMOD` is a mod FILE now**: `pickModFile` keeps `exmod` behind all archive containers in the
  current ladder (`exmodz > bundlezip > zip > modpackz > patchzip > patch7z > 7z > exmod > pak >
  nexus > …`) because an archive beside it is always the richer choice. See
  [mod resolution](imc-mod-resolution.md#pickmodfile-multi-file-mods).

## Source

app-agents-md-2026-12-02 — sections
`## Repo sources` and `## IMM Merge Options + the mir repo type`.
