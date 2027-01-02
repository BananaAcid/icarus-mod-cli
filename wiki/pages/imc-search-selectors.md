---
type: entity
area: search
updated: 2027-01-02
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-04-todo-download-nxm-nexus, 2026-11-28-todos-filters, 2026-12-17-todo-image, 2026-12-18-todos-ue4ss, 2027-01-01-user-handler-modpak-rework]
as-of: 0.3.248
---

# Mod search, filters and selectors (v0.1.83)

One matcher module plus one selector layer.

- **`app/mod_match.ts` = the pure matcher** (filters, qualifiers, week normalization, file list, id
  derivation, fuzzy scorer). It imports NOTHING from `main.ts` — a cycle would break the source run and
  every text-extraction test.
- **`main.ts` = the orchestration** (parse, candidate scan, ambiguity report, file pick, URL fetching,
  output).
- The matcher's `cleanIdStem` deliberately DUPLICATES `stripImmNameSuffixes` for the same cycle reason.
  **If one changes, the other must change with it.**

## Filter model

`-f/--filter <f>` is repeatable. Every filter is ANDed with the others and with the positional
`<search term>`; a filter never needs a term (`imc mods -f author:jim` is a full query). An empty value
(`-f author:`) is a literal no-op and does not even count as "a filter is active".

**Grammar**: `field:value`, field ∈
`name|author|version|week|compatibility|imageURL|readmeURL|description|files|filetype|id|modinfo|repo|registry|source|repositoryType|repositoryTypeName|repotype|any|all|*`.

- A comma inside ONE filter is OR across fields (`-f "name,readme:cave"`); separate `-f` flags are AND.
- A value with no known field prefix is just ANOTHER search term over name + description (fuzzy).
- Values are case-insensitive SUBSTRING matches, UNLESS the value contains `*`: then it is an anchored
  GLOB over the whole value (0.2.179) — `modinfo:*272*`, `files:*CaveMap.zip`, `name:Cave*`,
  `filetype:p*`. Only `*` is special (regex characters stay literal). Regex form (`/source/flags`)
  switches that value to a regex and wins over a glob.
- **Regex form is STRICT**: an unterminated literal (`/abc`) or a flag outside `i m s u` (`g`/`y` are
  stateful) is a USER ERROR (`ModFilterError` → exit 1, message-only). It is NEVER silently demoted to
  a plain/fuzzy term.
- `files:` matches the WHOLE file URL; `filetype:` matches the `files{}` KEY; `week`/`compatibility`
  share one normalized value; `readmeURL` also accepts a `readme` that is a URL.
- `modinfo:` is the resolved `modinfo:` URL (the repo search computes it per entry) and `repo:` the
  serving repo URL. Both also read a value an entry carries itself; without either they miss.
- `registry:` (`source:` alias) names the repo **LIST SOURCE** that delivered the repo, by type id
  or configured entry name (`registry:lrf`, `registry:"Local Registry File"`, `registry:nmr`; the
  `nmr` id is always lowercase since 0.2.187). A repo delivered by several registries matches EACH of them. `repositoryType:` /
  `repositoryTypeName:` name the repository **parser** (`repositoryType:lrp`,
  `repositoryTypeName:"Local Repository Path"`); `repotype:` matches the id or the title. Local
  candidates with no repo context miss all of these.
- The listing tail is `| repoType: <parser title> | registry: <entry name(s), joined " + ">`;
  `--json` records carry `registries` (`[{type, name}]`, `type` = lowercase registry type id, `name` = configured entry name) and NOT the
  parser: `repositoryType`/`repositoryTypeName` were dropped in 0.2.181 (0.2.180 had already replaced
  the scalar `registry`/`registryType`).

**The positional term is different**: it is regex ONLY behind a known field prefix (`readme:/x/`,
`name:/re/i`, `id:/re/i`). A BARE `/re/` on an operand is a PATH first, then an id, then a fuzzy term.

**Week normalization**: `w259`, `W259`, `259` and `All`/`""` all compare equal to `@w259`; `All`/empty
entries match EVERY `@w<n>` (an all-week mod is available for any week).

### Qualifiers (trailing, `@` must come last)

| tail | meaning |
| --- | --- |
| `@w<n>` | content week `<n>` (All/empty entries satisfy it) |
| `@week:<n>` / `@week<n>` | alias of `@w<n>` (added 0.1.146) |
| `@all` | entry week is All/empty OR equals `cachedContentWeek()` |
| `@release:<tag>` | **download pin**: resolve that GitHub release's asset at download time |
| `@asset:<id>` | **download pin**: resolve that GitHub release-asset id at download time |
| `@file:<fid>` | **NexusMods selector**: exact Nexus file id pin (archived rows allowed; `@file:0` errors) |
| `@file:<glob>` | **NexusMods selector**: `*` filename glob over CURRENT files only, first in API order wins |
| `@type:<value>` | **selector**: exact, case-insensitive, must match ONE candidate (type / files key / Nexus or URL extension / local archive extension) |
| `@<version>` | entry VERSION (trimmed, ci, one leading `v` ignored on both sides); exact, glob or `^` (0.2.172) |
| `@` (empty) or no `@` | no predicate |

A tail containing `#` is NOT a qualifier — the `#<branch>` part is stripped afterwards and never
re-parsed, so `X@w259#main` keeps `w259` and takes `main` as the branch. `@259` is therefore version
`"259"`, NOT a week — a deliberate v0.1.83 break.

### Version patterns (0.2.172)

`@<version>` is exact by default. The version is compared as one string (one leading `v` ignored),
so the build metadata is part of it: `@2.2` does **not** match a locally rebuilt `2.2+1`; use
`@2.2*` or `@2.2+*` for that.

| pattern | meaning | matches |
| --- | --- | --- |
| `2.2` | exact string | `2.2`, `v2.2` |
| `2.*` | glob: starts `2.` | `2.2`, `2.2+1`, `2.10` |
| `2*` | glob: starts `2` | `2.2`, `2.0`, `20` |
| `2.2*` | glob: starts `2.2` | `2.2`, `2.2+1`, `2.20` |
| `2.2+*` | glob: rebuilt `2.2` | `2.2+1`, `2.2+exp.1` |
| `2.*.2` | glob: middle run | `2.2.2`, `2.0.2`, `2.9.2` |
| `^2.2` | numeric compare: `2.2` **and above** | `2.2`, `2.2.0`, `2.3`, `2.2+1` |

`*` matches any run of characters (empty included); everything else is literal, anchored to the
whole string. `^` uses the numeric comparator (pre-release sorts below its base, `2.2+Z` above it).
A caret whose remainder is a glob or not a version (`@^2.*`, `@^beta`) falls back to literal string
matching instead of half-parsing. This is the one predicate that is not a case-insensitive
substring match; the `-f version:<v>` filter is still a substring match and still hits `2.2+1`.

`@release` / `@asset` are **not match predicates**: `qualifiersMatch` ignores them (a repo entry's
metadata cannot prove an asset id), and local surfaces (`mods extract`, pack operands, `mods meta`)
reject them with an error instead of silently packing a different mod. Named forms are parsed before
the generic `@<version>` branch, so `release:...`/`asset:...` never become a version string. See
[download pins](imc-mod-pins.md).

`@file:` / `@type:` (0.2.213) are download-time selectors too: `qualifiersMatch` ignores `@file:`
and defers Nexus `@type:` to `modFiles` resolution, while ordinary entries check `entryTypeMatches`
(`type` key, non-`nexus` `files` keys, URL extension). `@type:` is unique-only (2+ matches are an
ambiguity error listing candidates; it never globs and never selects GitHub release assets);
`@file:` is Nexus-only (local surfaces reject it); a sidecar-less local archive matches its own
archive extension. Values allow no whitespace, `/` or `#` (use `*` to bridge filename parts); only
one trailing `@` qualifier is parsed per token, and an empty `@file:`/`@type:` falls back to the
generic `@<version>` qualifier. Full rules and the browser flow:
[NexusMods browser-assisted downloads](imc-nexus-browser-update.md#nexus-file-selector-rules).

## Ids and per-file ids

`entryIds(entry)` returns every spelling in MATCH PRIORITY order:

1. constructed `<owner>/<file-stem>`;
2. long `<owner>/<repo>/<file-stem>`;
3. the file URL's own subfolders `<owner>/<repo>/<dirs...>/<file-stem>` (v0.1.85);
4. `nexusmods/<modId>` for an `nmr` `nexus://<domain>/<id>` marker (v0.1.122);
5. bare `<stem>`;
6. `entry.id` (the CFR author namespace, e.g. `Crystal/CaveMap`);
7. `entry.name`.

`<owner>/<dirs...>/<file-stem>` (no repo segment) is deliberately NOT an id spelling — it is
indistinguishable from the long form and would make `owner/Release/Mod` ambiguous.

The stem is CLEANED by `cleanIdStem` (`_P` first, then `_w<n>`, then `_v<n>`), which keeps an id stable
across a version/week bump and makes a mod's `.pak` and `.EXMODZ` share ONE id. `--files` rows are
`<primary>/<files-key>` (`.../pak`, `.../exmodz`). `id:` without `/` matches the LAST segment of every
candidate id, so an `nmr` entry's bare numeric id (`429`) still matches its primary `nexusmods/429`.
An archive extension on the operand's last segment is stripped.

`id:` is otherwise **exact and case-insensitive** — never a prefix/substring, never fuzzy.
`id:olympus` misses an entry whose id is `olympus_ore_overhaul` (start from the listing's `id:`
column, not from the mod's name). One caveat: `entry.name` is itself the LAST id spelling in
`entryIds`, so an operand that exactly equals (or globs) a mod's display name can hit by name —
`id:OLYMPUS*` matches the mod literally called "OLYMPUS - PLUS ULTRA". `*` in the operand is a GLOB
over the whole id (0.2.178): only `*` is special, everything else is literal and regex characters are
escaped, so `id:olympus*`, `id:*olympus*` and `id:owner/*` work while `id:Mod+Bonus(x)` still means
those exact characters. Use `id:/re/i` for an arbitrary pattern. The glob is anchored, so `*olympus`
does NOT match `olympus_ore_overhaul`.

> [!warning] Breaking change (0.2.178)
> Before the glob, a `*` in an `id:` operand was a LITERAL character. An id that really contains `*`
> is now matched as a pattern instead; spell such an id with `id:/re/` (e.g. `id:/Bonus\(\*\)/`) if it
> ever occurs. No repo in the survey carries one.

## Selector policy — the fixed resolution order

EVERY operand (search term, download/extract/unpack/meta name, pack input) resolves in this order:

0. **Nexus link** (`mods download`/`update`/`deploy` only) - a `nexus://<domain>/<id>` marker or an
   official `nxm://<domain>/mods/<id>[/files/<fid>?key=&expires=]` link is parsed by
   `parseNexusOperandLink` (link + trailing `@file:`/`@type:`/qualifiers since 0.2.228) and resolves
   by that numeric mod id, bypassing the selector grammar (0.1.125; rules in
   [Nexus link operands](imc-nexus-links.md)).

1. **URL** — an explicit `http(s)://` scheme (never a guessed dot-domain).
2. **Regex** — only in PREFIXED form (`name:/re/`, `id:/re/i`). Compiled once; a bad regex is a user
   error at that point.
3. **PATH** — an existing file, per-command folders, the downloads ladder. A hit WINS over every later
   step, which is exactly what keeps a bare `/re/` a path.
4. **id** — the `id:`/`gh:`/`git+` prefix, or an ID-SHAPED token
   `[<prefix>]<owner>[/<repo>][/<optional_other_dirs>]/<modfile>[<ext>][#<branch>][@<qualifier>]`,
   minimum 2 segments. Drive paths (`^[a-z]:[\\/]`) and UNC are never id-shaped.
5. **fuzzy** — the historical exact-first scorer.

`id:`-prefixed and not found is a HARD error (no fuzzy retry). A bare id-shaped token that misses falls
through to fuzzy.

The candidate scan + ambiguity path engages for the selector kinds (`id`, `idregex`, prefixed `regex`,
`idshaped`) and for ANY `-f`. **More than one hit is reported as a candidate list and exits non-zero —
never a silent first hit.** File-scoped filters also PICK the container (`-f filetype:pak` downloads
the pak); without one, the `pickModFile` ladder decides
(`exmodz > bundlezip > zip > modpackz > patchzip > patch7z > 7z > exmod > pak > nexus > …`, see
[mod resolution](imc-mod-resolution.md#pickmodfile-multi-file-mods)).

## Bulk surfaces and messaging

`-f` is a selector on bulk surfaces too: bare `mods update` and `mods update all|'*'` filter the
installed sidecar set; `mods meta all|'*'` filters the downloads archives; repack operands are filtered
the same way. **No filter = byte-identical output to the pre-v0.1.82 behaviour.** A filter selecting
nothing is a non-zero "no candidates" exit with the diagnostic on STDERR in every mode — including
`--json`, so a JSON consumer still gets it and the document never carries a human line.

A miss WITH filters on a named operand says
`No repo entry matches <name> with filter(s): <a + b>`; without filters the historical
`Mod not found in repos: <name>` stays byte-identical.

## Pack operands — selectors + filters, extracted-first (v0.1.84)

A pack operand is a full selector: bare name, `id:`/`gh:`/`git+`, id-shaped `owner[/repo]/Mod[.pak]`, a
field-prefixed regex, and trailing qualifiers.

- **Local identity is the operand's LAST segment.** A local folder has no owner, so `owner/Mod` and
  `owner/repo/Mod` both name the folder `Mod`. A trailing per-file key (`pak`/`exmodz`/`zip`/`exmod`/
  `modpackz`/`modpak7z`/`modpakz`/`patchzip`/`patch7z`/`7z`/`file` — every archive-kind token) is dropped only
  at 3+ segments, so a 2-segment `owner/Mod` is never hijacked by a mod literally named `pak`.
- **Relative paths stay silent.** Only an explicit EXISTING path carrying `-f` prints
  `Filters ignored: the operand is an existing path (<p>)`.
- **Filters narrow every tier.** A filter the extracted copy does not satisfy falls through to
  downloads; if nothing matches:
  `No local mod matches <input> with filter(s): <a + b>`.

## URL operands (explicit `http(s)://` only)

An operand is a URL only with an explicit scheme — `host/x.pak` stays a NAME. A URL is ALWAYS online and
resolves against the online source even when the command otherwise prefers local copies.

- With an archive extension (any `ARCHIVE_KINDS` suffix — `.pak`/`.exmodz`/`.zip`/`.patch.zip`/
  `.MODPACKZ`/`.MODPAK7z`/`.MODPAKZ`/`.patch.7z`/`.7z`/`.exmod`, query/hash stripped) the URL IS
  the file.
- Without one it NAMES a mod and the SIBLING `<dir>/modinfo.json` names the entry + container. When
  there is no sibling, ONE redirect-following `HEAD` probe (`headRequest`) may still accept it: if
  `Content-Disposition` advertises a supported archive name (`headerFileName` → any archive kind),
  that sanitized name is the local file name. This is the browser-copied Nexus/CDN
  link case — its opaque UUID path carries no extension, so the downloader falls back to
  `Content-Disposition`, then Nexus `modFiles` metadata (name + `detectedFileExtension`), then the
  entry display name, always appending the canonical archive extension; `verifyArchiveFile` accepts
  an extensionless path by sniffing magic bytes (7z, ZIP, bare EXMOD JSON) so the file still
  verifies. No sibling and no advertised archive is the hard error
  `No downloadable archive at URL (no sibling modinfo.json): <url>`.
- No entry anywhere → `synthesizedUrlEntry` builds one from the file name (`_v<n>_w<n>_P` stripped).
- The archive goes through the normal `downloadFile` (non-200 → the usual
  `Download failed: HTTP <n> <hint> from <url>`), is verified by `verifyArchiveFile`, and gets a
  `.modinfo.json` sidecar beside it exactly like a repo download.
- In the pack flow, URL inputs are replaced by the resolved EXTRACTED dir AFTER the prerequisite gate,
  so the rest of the ladder (duplicate guard, merge order, gather) is unchanged. A URL operand never
  enters the repo resolver.

**Nexus link operands** (`nexus://<domain>/<id>`, `nxm://…`, v0.1.125) bypass this grammar entirely:
`resolveOnlineOperand` parses them first (domain + mod id, optionally an exact file + auth pair) and
routes to the `nmr` operand resolver. `isUrlToken` stays `http(s)`-only, so a Nexus link is never
mistaken for a raw file URL. Rules: [Nexus link operands](imc-nexus-links.md).

## `--files`

Valid only on `imc mods` list and search. JSON keeps the primary `id` and gains
`files: [{id, key, url}]`. Text keeps the historical row and appends `   | file-id: <id>` lines (no
URLs in text form). The pinned golden help carries the option line + the `Filters (...)` info block.

**Help-text split (0.1.112).** The `-f, --filter <f>` row in `imc --help` is a one-liner pointer at
the `Filters (imc mods / repack / unpack)` block; the field list, regex rule, `id:`/qualifier grammar
and the no-op rule (`-f ""`, `<field>:`) live ONLY there. The six-line row duplicated that section.

**Synopsis (docs, 2026-12-03).** The `Usage:` block spells the flag `[-f <f> ...]` on repack,
unpack and every `imc mods` subcommand, so the repeatable AND semantics are visible in the synopsis
itself; the option row and the `Filters (...)` block remain the grammar home.
`COMMANDS.README.md` mirrors the synopsis. No behaviour changed — `-f` has been repeatable/ANDed
since 0.1.82 (repack since 0.1.84).

## Inline images for mod search

`--image` (alias `-i`) is an opt-in, text-only flag valid only on `imc mods "<search term>"`. It is
refused with `--json` (standard JSON failure document), on bare `imc mods`, `mods update`, every
other command, and `imc help`/`ai`. Under each matched row whose entry has an `imageURL` (fallback
`image`, http(s) only) it prints an inline preview before `--files`/`--description`/`--readme`:

- **Protocols**: Kitty sends PNG straight through (`a=T,f=100,q=2,C=1`, 4096-char base64 chunks);
  JPEG is decoded (`jpeg-js`) and re-encoded to PNG (`pngjs`); WebP (what the Nexus CDN returns even
  for `.jpg`/`.png` URLs) is decoded by Bun's built-in `Bun.Image` static codec and re-encoded to
  PNG. Sixel uses a fixed 6x6x6 palette over a bilinear resize to `cols*8` x `rows*16` px. Box cap
  24x8 cells (2:1 cell aspect), shrunk to `columns - 2`; PNG/JPEG/WebP accepted (max 4096 px, 8 MiB,
  30 s fetch timeout so slow CDN DNS/first-byte doesn't drop the preview).
- **Detection**: environment + `process.stdout.isTTY` only (no terminal queries, no stdin).
  `TERM`/`TERM_PROGRAM` hints; Windows Terminal (`WT_SESSION` / `TERM_PROGRAM=Windows_Terminal`) is
  detected as Sixel (1.22+); `TERM=dumb`, non-TTY and `tmux`/`screen`/Zellij disable it.
  `IMC_IMAGE_PROTOCOL=kitty|sixel|off` forces a protocol (bypasses TTY/multiplexer detection) or
  disables images.
- **Silence**: an unsupported terminal is a byte-identical no-op (same output/exit code, zero
  fetches); every fetch/decode/render failure is swallowed and never cached.
- **Cache**: `<app_temp_dir>\image_cache\<sha256(url)[0..31]>.bin` raw bytes, TTL =
  `info_cache_timeout` (`--fresh` refetches).
- **Alias**: `-i` is the short form of `--image` (same placement and validation; `imc mods "<term>" -i`).
- **MCP**: the typed `imc_mods_list` tool always passes `--json`, so `--image`/`-i` is not exposed there
  (noted in its description); `imc_run` is the raw escape hatch.

## Design record — retired plan (2026-12-17)

The inline images shipped from the retired plan `TODO_image.md` (verbatim:
2026-12-17-todo-image); the rules above win where they differ.
Shipped as 0.2.202 (`0129bdb`), `-i` alias in 0.2.203 (`17c02e7`).

- **Formats**: the plan accepted PNG/JPEG only and skipped WebP. The live Nexus CDN serves WebP even
  for `.png`/`.jpg` URLs, so WebP is decoded by Bun's built-in `Bun.Image` static codec and
  re-encoded to PNG; the compiled binary keeps the `image` feature (`TRIM_REMOVE`, see
  [build and versioning](imc-build-and-versioning.md)).
- **Detection**: the plan did not guess Windows Terminal. Live runs showed it renders Sixel, so
  `WT_SESSION` / `TERM_PROGRAM=Windows_Terminal` is detected as Sixel.
- **Limits**: fetch timeout is 30 s (the plan's 10 s aborted a slow first CDN DNS lookup), max
  dimension 4096 px, 8 MiB body cap.
- **Alias**: the plan had `--image` only; `-i` was added in 0.2.203, and `parse_args.ts` rewinds a
  `-i` directly after `mods` so it is never taken as the search term.
- **Code map**: `app/platform/terminal_image.ts` (`detectImageProtocol`, `imageUrlOf`,
  `fitImageBox`, `imageBoxFor`, `decodeImageBytes`/`decodeImageBytesAsync`, `buildKittyImage`,
  `resizeRgba`, `buildSixelImage`, `imageCachePath`, `buildModImageOutput`,
  `writeModImageOutput`, `IMAGE_MAX_BYTES`/`IMAGE_TIMEOUT_MS`/`IMAGE_MAX_DIM`,
  `DEFAULT_MAX_COLS` 24 / `DEFAULT_MAX_ROWS` 8), `app/platform/net.ts` (`httpsGetBytes`,
  `HttpBytesResult`), `app/commands/mods_list.ts`, `app/core/parse_args.ts`, `app/main.ts`.
- **Tests**: `tests/test_terminal_image.mjs` (116) and `tests/probe_mods_image.mjs` (110, incl. the
  `-i` alias and refusals).

## Design record — retired plan (2026-11-28)

The selector layer shipped from a plan file (`ref/FILTERS.md`, written against v0.1.81 when nothing
was implemented, retired 2026-12-14; verbatim in
2026-11-28-todos-filters). Its stages landed as 0.1.82
(`-f`, `--files`, URL operands), 0.1.83 (strict regex, the fixed resolution order, reworked `@`
qualifiers), 0.1.84 (repack ids + filters) and 0.1.85 (the full id grammar). Where the shipped
grammar differs from the plan, the sections above win:

- the matcher lives in `app/mods/mod_match.ts` (the C″ move), not the planned `app/mod_match.ts`;
- the plan had no globs and did not make regex strict — both came in 0.2.178/0.2.179;
- version patterns (`@<version>` glob, `^`) came in 0.2.172;
- the plan's open items O1–O5 are settled: prefixed filters are substring (O1), a slashless `id:`
  matches the last segment (O2), the per-file id is `<mod-id>/<key>` (O3), an empty selection is a
  non-zero exit (O4), repack `url` may write into `downloads`/`extracted` (O5).

## Source

app-agents-md-2026-12-02 — section
`## Mod search & selectors`.
