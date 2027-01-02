---
type: entity
area: mods
updated: 2027-01-02
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-19-json-layout-spec, 2026-12-19-json-layout-spec-extension, 2027-01-01-user-handler-modpak-rework]
as-of: 0.3.248
---

# Pinning mods (update protection + download pins)

Two independent mechanisms keep a mod off a moving target. They answer different questions:

| mechanism | surface | answers |
| --- | --- | --- |
| **persistent pin** | `imc mods pin` / `imc mods unpin` | "never update this downloaded mod" |
| **download pin** | `@release:<tag>` / `@asset:<id>` qualifier | "fetch *these exact bytes* once" |

## Persistent pins (`mods pin` / `mods unpin`)

- The store is **`<downloads_dir>\.imc-pins.json`** (`app/mod_pins.ts`), not the repo-supplied
  `.modinfo.json`. That keeps it portable with a copied downloads folder (the sandbox case) and out
  of reach of a re-download that rewrites the sidecar.
- Names are matched **case-insensitively**; the first spelling wins. The stored document is
  `{version:1, pins:[{name, pinnedAt, permanent?, version?, file?, base?}]}`. A legacy bare array of
  names still reads.
- `mods pin <name>` resolves to the installed `.modinfo.json` spelling when one exists, so the pin
  keeps matching after a re-download. An id-shaped operand (`owner/Mod`, `id:owner/Mod`, an archive
  path) resolves through its last segment for both `pin` and `unpin`, so the `mods update` hint
  (`run "imc mods unpin <operand>"`) always names something that works.
- A **corrupt** store is a hard error. Silently treating it as empty would let `mods update`
  overwrite a mod the user believed pinned.
- **JSON unpin mutation** (top-level lists): `removed` holds the full former pin objects, same
  shape as the `pins[]` rows (`{name, pinnedAt, permanent?, version?, file?, base?}`); `restored`
  holds those former permanent pin objects plus `files` (the files moved back from `_pinned/`);
  `notPinned` the operands that were not in the store; the
  `summary` keeps only `total`, `action:"unpin"`, `file`. Pin mutation summary:
  `{total, action:"pin", file, added, alreadyPinned, permanent}`.
- **Plain `mods pin <name>` does not require the mod to be downloaded**: an unknown name is
  recorded verbatim (exit `0`, no warning); `--permanent` requires a downloaded mod with a
  `.modinfo.json` sidecar and archive.
- Bare `mods pin` / `mods unpin` list the store with each row's tier (`update-only` or
  `permanent vX -> _pinned\<file>`). `--json`: see the JSON bullet above.

### Permanent pins (`mods pin --permanent|-p`)

A permanent pin is the "vault" tier: the same update protection **plus** ownership of the exact
files.

- It moves the archive and its `.modinfo.json` / `.readme.md` sidecars from the flat downloads dir
  into `<downloads_dir>\_pinned\`, renaming them `<name>_v<version>.<ext>`. A name collision gets a
  `_2` (then `_3`, …) suffix rather than overwriting.
- The pin row records `permanent: true`, `version`, `file` (basename inside `_pinned`) and `base`
  (original basename), which is what makes `unpin` reversible.
- `mods unpin` moves the triplet back under the original base name. It **refuses and keeps the pin**
  when the flat destination already exists, so neither copy is lost.
- Why a subdirectory and a version suffix: the flat downloads dir is the resolver's scan space, so
  leaving two versions of one mod there is ambiguous (and a later normal download would clobber the
  protected one). The suffix also lets several versions of one mod coexist in `_pinned`.
- Both `mods search` and the local `mods download` listing mark pins: JSON rows add
  `pinned: "update"|"permanent"` (plus `pinnedVersion`), text appends `| pinned` or
  `| pinned permanently (vX)`. Permanent rows are enumerated from `_pinned`, so they appear even
  though no flat archive exists.
- A permanent pin without a downloaded sidecar is an error (`mods download` the mod first): the
  version suffix needs real metadata.

### Where pins are honoured

- `mods update all|'*'` skips pinned mods and reports them under `summary.pinned` /
  `summary.pinnedMods`; the human summary appends `, N pinned (skipped)` and then prints
  `- pinned:` / `- pinned (permanently):` (store-wide, so permanent vault rows that are not in the
  flat scan still appear). An all-pinned run says so instead of claiming "no downloaded mods found".
- Bare `mods update` still compares pinned mods (so an available update is visibly blocked), renders
  each compare as a `- pinned` / `- pinned (permanently)` version row in the fixed-column layout,
  and ends with the same two summary lines when the store is non-empty. It scans the flat downloads
  dir **and** `_pinned`, so a vault-only mod still gets a block. JSON records carry `pinned` /
  `pinnedVersion` plus a `{source:"pinned",kind:"pinned"}` compare entry.
- A plain named `mods update <name>` skips a pinned mod with a hint to `mods unpin`.
- An explicit `@release:`/`@asset:` operand on that named update is a deliberate one-shot override
  and is allowed through.

## Download pins (`@release` / `@asset`)

Download pins are **qualifiers** (parse in [`imc-search-selectors`](imc-search-selectors.md)) but
**not match predicates**: `qualifiersMatch` ignores them because a repo entry's metadata cannot
prove an asset id. Local surfaces (`mods extract`, pack operands, `mods meta`) reject them with an
error instead of silently packing a different mod.

Resolution (`resolveGithubPinUrl` in `app/main.ts`, GitHub-only by design):

- `@release:<tag>` → `GET /repos/<owner>/<repo>/releases/tags/<tag>`, then pick an asset:
  1. exact file-name match against the container the entry would have downloaded;
  2. else the only archive-looking asset (any `ARCHIVE_KINDS` suffix: `.exmodz`/`.zip`/`.MODPACKZ`/`.MODPAK7z`/`.MODPAKZ`/`.patch.zip`/`.patch.7z`/`.7z`/`.exmod`/`.pak`);
  3. else the only asset at all.
  Ambiguity is an **error that lists the asset ids and names `@asset:<id>`** — never a silent first
  pick.
- `@asset:<id>` → `GET /repos/<owner>/<repo>/releases/assets/<id>` directly.
- The resolved `browser_download_url` replaces the entry's rolling file URL for that download; all
  other download behavior (sidecars, merge-pack offer) is unchanged.
- `@release` combined with `@asset` requires the asset to belong to that release (an id from another
  release errors).

Why it exists: a single rolling release tag (e.g. SalJam's `IcarusExmodz`) can swap an asset under a
fixed URL, so the only stable handle on an older file is its asset id. Pinning the old
`modinfo.json` does not help — the file URL is unchanged.

## Pin edge cases

- `@week:<n>` / `@week<n>` are aliases of `@w<n>` and are match predicates, not pins.
- `@asset:` with a non-numeric value stays a generic `@<version>` (no silent half-parse).
- `@release:` with an empty tag is a version, not a pin.
- A `#<branch>` tail is stripped after `@`, so `X@release:t#main` is not a pin (the `#` disqualifies
  the qualifier).
- `--permanent`/`-p` without a name, or combined with `unpin`, is a usage error (exit `1`) — the
  tier can only be raised on a concrete pin operation.
- A permanent pin's archive/sidecars must exist in the flat store; otherwise `mods pin -p` errors
  instead of recording a vault row that points at nothing.
- Restoring a permanent pin refuses to overwrite a flat file of the same base name; delete/rename
  that file first, then `unpin` again.
