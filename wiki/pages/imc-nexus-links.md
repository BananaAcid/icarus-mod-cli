---
type: entity
area: repos
updated: 2026-12-14
sources: [2026-12-04-todo-download-nxm-nexus, app-changelog-2026-12-02]
as-of: 0.2.187
---

# Nexus link operands (`nexus://` and `nxm://`)

Since 0.1.125, `imc mods download` (and `mods update`/`deploy`) accepts the stored `nmr` marker and
the official NexusMods "Mod manager download" link. This page is the one home for the operand,
credential and error rules; the registry/parser mechanics live in
[repos and mergeoptions](imc-repos-and-mergeoptions.md#nexusmods-registry-nmr).

## Operand grammar

| input | meaning |
| --- | --- |
| `nexus://<domain>/<id>` | the stored marker (also `nexus://<domain>/mods/<id>` tolerated) |
| `nxm://<domain>/mods/<id>` | short nxm handle — same as the marker |
| `nxm://<domain>/mods/<id>/files/<fid>` | exact file, no auth pair → needs a premium API key |
| `nxm://<domain>/mods/<id>/files/<fid>?key=…&expires=…` | **full link** → free-account path |
| `nxm://<domain>/collections/…` | rejected with a clear message |

Scheme is case-insensitive; the domain is lowercased; ids must be positive integers. `key` and
`expires` are opaque strings, decoded on parse and URL-encoded when sent, and must appear together.
`user_id` is parsed but never sent. Unknown query params are ignored. The operands bypass the
selector grammar ([search and selectors](imc-search-selectors.md#url-operands-explicit-https-only)).

## Why the marker stays `nexus://`

At listing time only `domain` + `modId` are known. A real nxm link is a **signed, per-user,
per-file, short-lived** token minted by the website:

```
POST https://www.nexusmods.com/Core/Libs/Common/Managers/Downloads?GenerateDownloadUrl
  fid=<fid>&game_id=<gameId>   Cookie: <site session>   X-Requested-With: XMLHttpRequest
→ { "url": "nxm://<domain>/mods/<id>/files/<fid>?key=…&expires=…&user_id=…" }
```

The public API does not mint these (the docs say the key "can only be generated on the website");
a logged-out page shows the same anchor with `&nmm=1` instead. `download_link.json` already returns
the CDN URL the link resolves to. So the marker, the `file:` column and `--json.file` stay
`nexus://<domain>/<id>`; `nxm://` is **input only** — never produced, stored or registered. No
Windows `nxm://` handler is installed; that remains a separate, opt-in decision.

How a user gets the link: mod page → **Files** tab → right-click **Mod manager download** → *Copy
link address* → paste it quoted (PowerShell splits on `&`). The key expires in minutes; copy a fresh
link on rejection.

## Resolution path

1. `parseNexusLink` (`app/mod_match.ts`) yields `{scheme, domain, modId, fileId?, key?, expires?,
   userId?}`; collections return null and are rejected by the caller.
2. The `nmr` entry is found by `id:nexusmods/<modId>` in the cached listing. A numeric id that belongs
   to another game is a hard error (the same id may exist per domain).
3. A mod missing from the listing is synthesized from two anonymous GraphQL calls (`game` + `mod`,
   which returns `name`/`version`/`author`); the link is self-sufficient, so no refresh is forced.
4. A full link pins `fileId`, **skips** `modFiles`, and calls
   `…/files/<fid>/download_link.json?key=&expires=` **once**. The marker/short form keeps the lazy
   path (`modFiles` → primary/`MAIN` → `download_link`). Both end in the normal download →
   verification → `.modinfo.json`/`.readme.md` pipeline.

Quota: full link = 1 request; marker/short = 2.

## Credentials and redaction

The pasted `key`/`expires` pair is a **credential** and is never persisted or echoed:

- Never written to `modinfo.json`, readmes, caches, sidecars, `download_link.json` files or logs.
- Every user-facing echo (download line, not-found/ambiguous errors, NDJSON `{name}`, the
  `Downloaded mods:` summary) goes through `nexusLinkDisplay` and then `redactSensitiveUrl`, which
  drops the nxm query and masks `key`/`expires`/`user_id` plus the CDN signature params
  (`h`, `signature`, `sig`, `x-amz-*`) in any other text.
- `net.ts`'s debug URL line and its non-200 `Download failed … from <url>` line go through
  `redactSensitiveUrl`, so `debug` cannot leak the pair.
- The returned URL is the CDN URL only; the raw token is never interpolated into errors.

A browser-copied CDN link is a different operand shape: its opaque path has no archive extension, so
it goes through the [URL operand](imc-search-selectors.md#url-operands-explicit-https-only) rule
(one `HEAD` probe + `Content-Disposition`) instead of the `nexus://`/`nxm://` grammar.

Test vector: a token containing `key=SECRET123` must produce no `SECRET123` in captured
stdout/stderr/JSON.

## Error matrix

| condition | short message | manual hint |
| --- | --- | --- |
| malformed link | `Not a usable Nexus link: <display>` | no |
| collections | `Nexus collections are not supported - use a mod file link.` | no |
| mod not in listing (short form) | `NexusMods: mod <id> is not in the "<domain>" listing - run …` | no |
| id belongs to another domain | `NexusMods: mod <id> belongs to "<actual>", not "<requested>".` | no |
| `key` xor `expires` | `NexusMods: the nxm link is incomplete (needs both key and expires).` | yes |
| no key and no pair | existing "needs an API key" message | yes |
| `401`/`403` **with** a pair | `the nxm link was rejected or expired - … copy a fresh link` | yes |
| `403` without a pair | existing free-account message | yes |
| `410`/`429`, or 200 with no URI | existing messages | yes |

A live check (0.1.125) showed a stale pair returns **401**, not 403; both statuses with a pair now
mean "rejected or expired", not "bad API key". The manual-download line from 0.1.124 still prints.

## Tests and verification

`test_repo_parsers.mjs` 93/93 (V63 full link skips `modFiles` and encodes the pair, V64 encoding,
V65 marker regression, V66 403-with-pair, V66b 401-with-pair, V67 incomplete pair, V68 no-key,
V69 synthesized entry, V70 redaction), `test_mod_match.mjs` 139/139 (parse/display vectors),
`test_net_transport.mjs` 43/43. `tsc` clean; help shows 0.1.125.

## Limits and open items

- A real successful full-link download and the premium API-key path are **not verified live** (no
  logged-in minted link / no key). Free/no-key messaging and the rejection path are verified.
- `.rar`/`.7z` archives may fail verification because only supported containers extract; report,
  never silently skip.
- A Windows `nxm://` handler stays out of scope; if revisited it must be opt-in and reversible.

## Source

2026-12-04-todo-download-nxm-nexus — the
implementation plan (grammar, code touchpoints, error matrix, test vectors) as shipped in
`d9cf11f`.
