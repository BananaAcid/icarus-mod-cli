---
type: entity
area: resolution
updated: 2027-01-02
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-04-todo-download-nxm-nexus, 2026-12-18-todos-ue4ss, 2026-12-19-todos-repacking-with-nxm, 2027-01-01-user-handler-modpak-rework]
as-of: 0.3.248
---

# Local mod resolution, naming, and the mods surfaces

## The central resolver

`resolveLocalMod()` is the single entry point for turning a user-typed name into a local mod. Tier
functions are pure fs lookups taking the folder path as a first param, with ext ladders derived from
the ONE archive-kind table in `app/mods/mod_files.ts` (`ARCHIVE_KINDS`, `PACK_CONTAINER_KINDS` →
`ARCHIVE_PROBE_EXTS`, `DOWNLOADS_PROBE_SUFFIXES`, `ARCHIVE_SUFFIX_RE`, `archiveKindForPath()`,
`stripArchiveSuffix()`) — no hardcoded ext lists at call sites. Results are `PathHit`
(`{kind:'dir'|'file', path, ext?, sidecar?}`); the extract-as-needed side effect lives in the
orchestrator, never in the resolvers.

**`mods extract <names>` policy**: `verbatim:true, downloadsTier:'safeLiterals', sidecarLookup:true,
autoExtract:false, onMiss:'suggest'`:

1. direct file path (any file, deliberate reference; a typed directory falls through);
2. **literal forms** in `downloads/`: `<name>`, `.pak`, `_P.pak`, and every recognized archive suffix
   (`.exmodz`, `.bundle.zip`, `.zip`, `.MODPACKZ`, `.MODPAK7z`, `.MODPAKZ`, `.patch.zip`,
   `.patch.7z`, `.7z`, `.exmod`; probe order in `ARCHIVE_PROBE_EXTS`);
3. **download-convention sidecars** via the SHARED `resolveByModinfoIn()` (the pack flow's tier 4 uses
   the same function — no drift): exact `<name>.modinfo.json`, or `mods[0].name == input` (ci);
4. **MISS** = stderr `No downloaded file found for: <name>` + `Did you mean: ...` — archive names
   ranked by the `mods search` fuzzy scorer, top 6, advisory only.

There is no substring/`includes` auto-pick tier anymore, so an alphabetical first hit can never prefer
a `fix_` re-download twin.

Debug: every resolver hit traces `DEBUG: Resolved <functionname>: "<input>" -> "<path>"`.

## Pack gather mode — extracted-first (2026-10-25)

The pack resolves through `resolveLocalMod` with `opts.gather`. First tier with exactly one hit
resolves; `>1` → `Too many possibilities for "<input>" (N):` + `extracted:`/`downloaded:` lines and
abort; `0` → next tier. Downloads tiers only run when the extracted tiers found nothing.

| tier | probe |
| --- | --- |
| 2a | extracted dir name (exact + ci) |
| 2b | extracted `*.EXMOD` `.name` identity (exact + ci, shallowest-first) |
| 2c | selector (id / regex / qualifiers) |
| 3 | downloads verbatim suffix file |
| 4 | downloads sidecars (`listMatchesByModinfoIn`) |

**Extracted always beats downloads** — and when both match, no downloads-side notice is printed.

**Per-dir main-spec rule** (`extractedMainSpecName`): 1 `*.EXMOD` → its `.name`; multiple → the IMM
merged spec (`Level2:"True"` + non-empty `Mods[]`, shape-detected, file name irrelevant) is the
folder's main identity, else the folder is IGNORED for identity. A merged dir never claims its
constituents' names.

**MISS** → exit 1 + `Mod source not found:` + a multi-line `Did you mean:` block: deduped advisory
pool (extracted first, then downloads), every row
`- <name> (<src>) - <copy-pastable path>`. Orphan sidecars (no archive beside) are skipped.

**Online fallback step (repack/pack, 0.2.230).** `resolveModSource(input, filters, { online })`
passes `missSink` into `resolveLocalMod`, so the local MISS report is deferred as a thunk. Only a
true local miss (not an ambiguity, not a typed non-container hard stop, not a filter miss and not a
path-shaped token) then resolves the operand against the repos, downloads + auto-extracts it and
continues with the extracted directory; if the online attempt also fails the local-miss report is
flushed first, then the online lines. `nexus://`/`nxm://` operands skip the local ladder entirely
(a foreign-domain `nxm://` link errors without forwarding). Details and the `-n` browser gate:
[NexusMods browser-assisted downloads](imc-nexus-browser-update.md#repackpack-online-fallback-02230);
retired plan (verbatim): 2026-12-19-todos-repacking-with-nxm.

## `pickModFile()` — multi-file mods

A modinfo entry's `files` object can list ALTERNATIVE containers of the same mod. Picked by key ladder:

**`exmodz > bundlezip > zip > modpackz > patchzip > patch7z > 7z > exmod > pak > nexus >
any other key whose URL basename is a recognized archive container (all `ARCHIVE_KINDS` suffixes, ci) >
legacy flat `file` string`**

The order changed on 2026-12-16 with the `imc pack --container` kinds: `zip` moved ahead of
`modpackz`/`patchzip`, the 7z containers sit after `patchzip`, and `.pak` moved behind `.exmod`.
`bundlezip` joined right after `exmodz` in 0.2.206 (the `--type bundle` / `.bundle.zip` container).
`modpack7z` was removed in 0.3.248 (`.MODPACKZ` is the 7z modpack container; `.MODPAK7z`/`.MODPAKZ`
are input-only handler archives, not ladder keys).
A bare `.EXMOD` IS a mod file (the mergeoptions bundle ships one per option), but an archive beside
it is always the richer choice. Empty values (`pak: ""`) are skipped.
`nexus` (v0.1.119) is an `nmr` marker (`nexus://…`), resolved to a real URL by the parser's
`resolveFileUrl` immediately before the download. `mods download` also accepts the official
`nxm://<domain>/mods/<id>[/files/<fid>?key=&expires=]` operand directly (0.1.125; an API key is
required for every download, see 0.2.209): a full link pins the file and carries the site-minted
auth pair, so `resolveFileUrl` makes one `download_link` call then a best-effort cached anonymous
`modFiles` metadata lookup for the exact file id; the pair never replaces API authentication, and
opaque CDN URLs are saved under a meaningful filename + canonical archive extension
([details](imc-nexus-links.md#download-filename-and-archive-extension-02209)).
Grammar and credential rules: [Nexus link operands](imc-nexus-links.md).

Since 0.2.213 a free-account Nexus `403` (no auth pair) is flagged `browserFallback: true` by
`resolveNmrFileUrl`; `mods download <mod> ...` and the online `mods update` forms pass the entry
through the `nexusOpen` hook (`--nexusmods-allow-open`/`-n`): flag off returns the needs-flag error
and no browser; flag on opens a visible headed Chrome/Edge/Firefox window on the mod page (dedicated
profile `<app_temp_dir>/nexus_browser/<browser>/profile`), captures the Vortex / "Mod manager
download" click as an `nxm://` link, closes the browser and retries `resolveNmrFileUrl` once with
`target = {fileId, key, expires}`. The `modFiles` default pick uses CURRENT files only
(`primary` -> `MAIN` -> first current; `ARCHIVED`/`OLD_VERSION` rows are skipped). `@file:<fid>` /
`@file:<glob>` / `@type:<value>` select a specific file before the download; the sidecar remembers
`nexusFileId`/`nexusFileName` (+ `nexusFileGlob`/`nexusFileType`), and `mods update all`
re-resolves the remembered glob/type against the fresh file list instead of reusing a stale file id.
Rules, errors, JSON fields and teardown: [NexusMods browser-assisted downloads](imc-nexus-browser-update.md).
Per-branch URLs need no special handling: `normalizeGithubRawUrl` carries everything between `/raw/`
and the file name verbatim.

One helper, all consumers use it (download, repo URL derivation, `mods list`/`search` JSON & text,
dedupe key, `mods update` sidecar derivation). The download line announces the pick:
`Downloading "<name>" (exmodz) from <url> to <file>`.

## Local filename sanitizer (one shared pipeline)

Every local name the CLI computes passes `sanitizeLocalFileName()` — both saved files and the probe
strings built from user input, so the conventions can never drift. **Order matters:**

1. strip query (`split('?')[0]`) BEFORE decoding (an encoded `%3F` must not become a real `?`);
2. URL-decode (malformed `%` falls back to the raw string);
3. cut ALL path elements (split on `/` and `\` explicitly — identical on Windows/Linux hosts);
4. strip preceding dots (no `..`, no hidden dotfiles);
5. wipe dangerous/invisible Unicode: bidi controls (RLO U+202E), zero-width, BOM, C0/C1 controls;
6. strip Windows-forbidden punctuation `< > : " | ? *` and `%` (also kills `C:evil`);
7. strip trailing dots/spaces (Windows cannot address them);
8. prefix Windows reserved device names (CON PRN AUX NUL COM1-9 LPT1-9) with `_`;
9. cap at **255 UTF-8 bytes** (`capFileNameBytes`: shortens the STEM, keeps the extension, whole code
   points, never splitting surrogate pairs) — the safe intersection of NTFS and ext4.

`path.basename` alone is NOT used for the cut because it doesn't strip `\` on POSIX hosts. Empty
result → the caller's fallback.

## `mods update` — three forms, one compare engine (v0.1.78)

| form | behaviour |
| --- | --- |
| bare `imc mods update` | informational: compare every sidecar in `downloads_dir`, stream one block per mod, **exit 0 always** (no `--nexusmods-allow-open`) |
| `imc mods update <name> ...` | re-download by name, historical 0/1/2 exits; `--nexusmods-allow-open`/`-n` allows the visible NexusMods browser click |
| `imc mods update all` / `'*'` | batch: compare every installed mod silently (no comparison list) and re-download available updates in one run; `--nexusmods-allow-open`/`-n` allows the visible NexusMods browser click; a remembered `nexusFileGlob`/`nexusFileType` sidecar selector is re-resolved against the new file list |

Binding decisions for the batch form:

- `all`/`*` follow the `mods meta` pattern and may be **MIXED** with explicit names; the whole target
  list is deduped case-insensitively (first spelling wins). A named mod without a sidecar is still
  checked (`downloadedVersion: null`).
- **Only the `downloaded` verdict `update` re-downloads.** A warning never downloads, and the
  `null → null` pair is excluded explicitly (`compareModVersions(null, null)` reports `update`, which is
  meaningless for a mod with no downloaded version).
- **No second resolution pass** — the `RepoHit` from the compare pass is reused by the download task.
- Output: the comparison list is NOT printed on the batch form - the compare pass runs silently
  (`compareInstalledMods(..., { silent: true })`); text output is the buffered download lines in
  target order, each candidate's lines prefixed `[Update] [Mod  i/N]` (`N` = download candidates,
  via `modCounter`), then (when there was at least one compare candidate) a blank line and exactly
  one summary line `[Update] N checked, C update(s), D downloaded, F failed[, W warning(s)]`
  (human mode; `--json` stays raw). Named `mods update <name> ...` likewise prefixes every line
  of each operand (installed version, download block, repo version; `N` = operand count) with
  `[Update] [Mod  i/N]` through `name_batch.ts` `itemScope`; per-item errors become
  `[Update] [Mod  i/N] [ERROR] rest`.
  Warnings are only counted in the summary, never listed.
- `--json` keeps the streamed compare document (`mods` rows, `checkedAt`, `ok`/`error`); the
  update-all counts flatten into `summary` (no `updateAll` key).
- `--names` (compare header shows the mod NAME instead of the repo id) is valid only on bare
  `imc mods update`; it is rejected on `all`/`*` and named updates because that comparison list is
  not printed there.
- `--simple`/`-s` on the bare update suppresses blocks whose kind is `equal` (warnings still show).
  On the mods listings (`mods`, `mods <term>`, bare `mods download`/`mods extract`) the same flag
  hides the `file:`/`modinfo:`/`repo:` columns instead, and on `imc repos` / `imc mods list` it
  prints only the repo URLs; named/update-all flows and `--json` listings refuse it
  (see [overview](imc-overview.md#command-surface)).

## `mods meta` — sidecar back-fill (v1.0.60)

Repairs archives whose `.modinfo.json`/`.readme.md` sidecars are missing, from the CACHED repo
modinfos.

- **bare `mods meta`** = local listing only: one block per archive + a summary; exit 0, no network, no
  writes.
- **`mods meta all`/`'*'`** selects every archive and may be mixed with names. Archives already
  carrying both sidecars are not rewritten (`would require --force`).
- **Named mode**: path → exact filename in downloads → `resolveBaseNameIn` literal forms → an existing
  sidecar's `mods[0].name`. The probed path is canonicalized against the real dir entry so a lowercase
  probe prints the file's real `.EXMODZ` name.
- **Matching** (`indexRepoFiles` → `repoHitForArchive`): every repo `files` value whose URL basename
  ends in a recognized archive suffix (`ARCHIVE_KINDS`) is indexed under three keys — decoded basename
  (ci), sanitized spelling
  (ci), and `metaKeyForName` (stem minus archive ext, minus trailing `_P`, lowercased, non-alphanumerics
  collapsed to spaces). Lookup tiers: exact decoded basename (first repo-order hit + advisory) →
  sanitized key (must be UNIQUE) → name fallback (must be UNIQUE). Ambiguous hits never select.
- Writes reuse the download sidecar convention (`{mods:[<entry>]}` + readme), landing BESIDE the
  archive. Readme fetching is lazy.
- **`setup migrate`** runs the same matcher once after `copyTree` (modinfo only, never a readme) and
  prints `Migrate sidecars: N written, M present, K unmatched`; it never changes the setup exit code.

## `mods meta` — Windows download-origin fallback (v0.1.119)

When no repo entry matches an archive, both the write mode and the `setup migrate` sidecar pass make
one last attempt from the Windows **NTFS `Zone.Identifier`** alternate data stream. A browser
download records `HostUrl=...` there (`Get-Content -Path <file> -Stream Zone.Identifier`); `imc`'s
own HTTP downloads do **not** get the stream, so this targets archives downloaded manually into
`downloads_dir`.

- **Read**: `fs.readFileSync(<file> + ':Zone.Identifier')` (verified in Bun; missing stream =
  `ENOENT`), with PowerShell `Get-Content -Stream Zone.Identifier` only as the fallback when the
  direct read fails for a non-ENOENT reason. Only `http(s)` `HostUrl` values are used
  (`about:internet`, `file:`, `blob:` are ignored).
- **Ladder**: GitHub origin -> the repo-root `modinfo.json` through the normal parser (cached,
  branch/filename ladder; matched by file basename, then normalized name) -> non-GitHub origin ->
  the sibling `modinfo.json` in the URL's directory -> synthesized entry.
- **Synthesized entry**: name/version/week from the local file name, `files.<key>` = the origin URL
  (the archive-kind token for the extension, e.g. `.exmodz`/`.pak`/`.zip`/`.exmod`, and the new
  container suffixes), so `mods update` can derive the origin repo later
  (`repoUrlFromEntry()` accepts `raw.githubusercontent.com` too). No readme is attempted without a
  repo ref.
- **Output**: human blocks add `Origin:  <HostUrl>` and origin-only shows
  `Readme:  (none - download origin only)`; `--json` records add `origin` and use
  `matchedBy: "origin-modinfo"` / `"origin"` (repo = derived GitHub root or `null`).
- **Listing mode stays offline**: `imc mods meta` with no names performs no ADS reads, network or
  writes.
- **Durability**: the ADS survives a normal move on the same NTFS volume; it is lost on FAT/exFAT,
  some network shares, and through archivers that rewrite the file (move the archive, do not
  re-copy it through such tools).
- **Stored verbatim**: `HostUrl` is kept with its query/token intact in the local sidecar, because a
  later `mods download` may need it. Do not share sidecars that may carry tokens.

## Local listings — `mods download` / `mods extract` with no operands (v0.1.88)

Both commands are dual-mode like `mods meta`: with operands they keep their historical action; with
ONLY flags they print a local listing and exit 0.

- `mods download` lists `downloads_dir` (archive + its sidecar entry), sorted by name. `--out` and
  `--fresh` are silently ignored.
- `mods extract` lists every direct subdirectory of the extracted root (`--out` = that root). A hidden
  folder is skipped.
- **`-f`/`--filter` is the ONLY narrowing mechanism**: positional operands are action operands, never
  list filters. A filter that selects nothing is a SUCCESSFUL listing (exit 0) with the diagnostic on
  stderr.
- Output mirrors `mods search`: header with dir + filters, one row per mod, `--description` and
  `--readme` blocks, then a summary. JSON is `{dir, filters, mods, total}` — key `dir` (not search's
  `search`) and `filters` always present.
- **"Locally rebuilt" = the `*.EXMOD` `version` `+<n>` build counter ONLY** (`splitVersionPatch`,
  `isModifiedVersion`), exactly the predicate `mods update` renders as `(local patched)`. A build
  marker is appended below any SemVer pre-release (`2.2-beta` -> `2.2-beta+1`), and `+Z` orders above
  the plain base (`2.2+1` > `2.2`).
  > [!warning] Superseded marker
  > Before 0.2.172 the marker was a `-<n>` suffix (`2.2-1`). That is now read as a SemVer
  > **pre-release** (`2.2-1` < `2.2`), so an old `-N` folder is no longer detected as locally rebuilt
  > and `mods extract` will not protect it. Re-extract or re-bump it to `+<n>` before relying on the
  > guard.
- Version-syntax and `@<version>` matching (glob/caret) rules live in
  [search and selectors](imc-search-selectors.md#version-patterns-02172).
- A deferred idea (NOT implemented): an extraction-time `<mod dir>/.imc-extract.json` manifest. User
  decision 2026-11-29: keep the version marker.

## Patched-destination extract guard (v0.1.93)

Before `extractModArchive` runs, the action form checks the destination via
`extractedPatchVersion()`. A patched destination is REFUSED with a stderr line naming the version and
the fix (`Extract blocked: ... Use --force to overwrite.`), counted as a failed name, and **nothing is
written**.

**Why**: extraction is a plain `mkdir -p` + overwrite, and `synthesizeModinfoExmod` deliberately never
replaces an existing spec — an unguarded re-extract would replace the user's patched payload while the
surviving spec kept claiming the patch.

`extractModArchive(filePath, outDir, forcedUnpacker?, nameHint?)` names the synthesized spec after
`nameHint` — the **final** mod name — when `outDir` is a temporary staging folder. Otherwise the spec
would be named after the mkdtemp folder, and a retried pack would see `<staging>.EXMOD` plus
`<mod>.EXMOD`: two readable specs, no unambiguous merged one, and the pack aborts as ambiguous.

## Source

app-agents-md-2026-12-02 — sections
`## Layout & main flows`, `## Local filename sanitizer`.
