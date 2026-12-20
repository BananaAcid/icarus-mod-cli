---
type: entity
area: repos
updated: 2026-12-19
sources: [2026-12-04-todo-download-nxm-nexus, app-changelog-2026-12-02]
as-of: 0.2.228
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
| `nxm://<domain>/mods/<id>/files/<fid>` | exact file, no auth pair — API key required; premium gets the direct URL |
| `nxm://<domain>/mods/<id>/files/<fid>?key=…&expires=…` | **full link** — API key required; the pair authorizes the free-account download |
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
`nexus://<domain>/<id>`; `nxm://` is **never produced or stored** - only accepted as input. Since
0.2.208 an opt-in per-user `nxm://` protocol handler exists (`imc setup nxm-handler`, **never**
run by `setup all`; `setup all` only prints what it is good for and the install hint). Once
registered it replaces Vortex/Mod Organizer as the current user's `nxm://` handler and runs
`imc mods download "<link>"`; `--unregister`/`--dry-run` behave like on `imc-handler`, and since
0.2.209 an optional `<token>` saves the NexusMods API key to config `nexusmods_apikey` (never backed
up; `--unregister` clears it), while a pre-existing foreign handler registration is snapshotted to
`<app_temp_dir>/nxm_handler_restore.json` and restored by `--unregister` - see
[url handler](imc-url-handler.md#platform-registration). The handler adds no grammar: only an
`nxm://` link for the `icarus` game domain goes through the normal parser below, while since
0.2.220 a valid non-Icarus `nxm://` link (another NexusMods game domain - even when configured as
an `nmr` registry - or a foreign host) is forwarded raw to the previous handler saved in
`nxm_handler_restore.json` (or fails with a forwarding error key) instead of resolving as a mod -
see [non-Icarus forwarding](imc-url-handler.md#non-icarus-nxm-forwarding-02220). Since 0.2.211
a handler-launched non-`--json` run also ends with one blank line then a green
`Downloaded mods: <operand>` / forwarded-success line or a red error line - see
[handler result line](imc-url-handler.md#handler-result-line-02211).

How a user gets the link: mod page → **Files** tab → right-click **Mod manager download** → *Copy
link address* → paste it quoted (PowerShell splits on `&`). The key expires in minutes; copy a fresh
link on rejection.

Since 0.2.213 a free-account download can skip the copy/paste: pass
`--nexusmods-allow-open` (`-n`) to `mods download <mod> ...` or online `mods update` and imc opens a
visible browser on the mod page, captures the user's Vortex / "Mod manager download" click
in-process and downloads with the captured pair - see
[browser-assisted downloads](imc-nexus-browser-update.md). A Nexus operand can name a specific file
with `@file:<fid-or-glob>` or `@type:<value>`
([selector rules](imc-nexus-browser-update.md#nexus-file-selector-rules)).

Since 0.2.228 a Nexus **link** operand carries trailing qualifiers too (`nexus://icarus/294@file:1987`,
`nexus://icarus/338@file:*icarus*manager*`, `nexus://icarus/338@type:zip`, short
`nxm://icarus/mods/338@file:<glob>`, `@w<n>`/`@all`/`@<version>`): `parseNexusOperandLink()` tries the
bare link directly first (so an `@` inside a credential query value is never treated as a qualifier),
otherwise strips the trailing qualifiers and requires the remaining base to still be a valid link;
invalid qualifier values throw `ModFilterError` (mapped to `ExpectedError`). The qualifiers are
applied in `resolveNmrOperand()` (`qualifiersMatch` mismatch reports not found; `@file:`/`@type:`
resolve against the live `modFiles` through `resolveNexusSelector()`). A `@file:`/`@type:` selector
cannot be combined with a full `nxm://.../files/<fid>` link that already names a file
(`NexusMods: @file:/@type: cannot be combined with an nxm link that already names file <fid>.`).
A link with no selector keeps the normal path (multi-file free account still opens the Files tab).

## File selector examples

Append one selector to a link operand to pick the file directly (`mods download` and online
`mods update` behave the same; quote the link in the shell):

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

A selector cannot be combined with a full `nxm://.../files/<fid>` link that already names a file; a
link with no selector on a multi-file mod opens the Files tab so you can click any file.

## Resolution path

1. `parseNexusOperandLink` (`app/mods/mod_match.ts`) parses the link and its trailing qualifiers
   (`{link, q}`); `parseNexusLink` yields `{scheme, domain, modId, fileId?, key?, expires?,
   userId?}`; collections return null and are rejected by the caller.
2. The `nmr` entry is found by `id:nexusmods/<modId>` in the cached listing. A numeric id that belongs
   to another game is a hard error (the same id may exist per domain).
3. A mod missing from the listing is synthesized from two anonymous GraphQL calls (`game` + `mod`,
   which returns `name`/`version`/`author`); the link is self-sufficient, so no refresh is forced.
4. A qualifier mismatch (`@w<n>`/`@all`/`@<version>`) reports the normal not-found result; a
   `@file:`/`@type:` selector on a link rejects a link already naming a file, else resolves via
   `resolveNexusSelector()` into `target: { fileId }`, the sidecar selector memory and the pin
   (0.2.228).
5. `resolveNmrFileUrl` reads the API key **before any request** and fails fast when none is
   configured - even for a full link with a valid-looking pair. Nexus requires API authentication
   (`apikey` header) on every `download_link` call; the pair alone only gets a 401.
5. A full link pins `fileId` and calls
   `…/files/<fid>/download_link.json?key=&expires=` **once** (the `modFiles` file-list query is not
   needed to pick the file); the marker/short form keeps the lazy path (`modFiles` → primary/`MAIN`
   → `download_link`). After a successful `200` on the full-link path, a best-effort cached
   anonymous `readNmrModFiles` lookup for the exact `fileId` supplies `fileName`/`fileExtension`
   metadata; a lookup failure is ignored (Content-Disposition and magic sniffing cover naming).
   Both end in the normal download → naming → verification → `.modinfo.json`/`.readme.md`
   pipeline.

Quota: marker/short = `modFiles` + `download_link` (2; a cached `modFiles` reduces it); full link
= 1 `download_link` call plus an optional best-effort cached anonymous `modFiles` metadata lookup
after the 200 (0 when cached or on failure). Both the anonymous GraphQL v2 calls (discovery,
`modFiles`, `mod`, readme) and the v1 `download_link` call send `Application-Name: icarus-mod-cli`
and `Application-Version: <package.json version>` as the Nexus API docs require (stable name,
current release version); GraphQL never sends `apikey`, only `download_link` does.

## Download filename and archive extension (0.2.209)

The CDN URL returned by `download_link.json` is opaque (often a bare UUID path with no archive
suffix), so the URL basename is not a usable filename. The saved archive gets a meaningful name
with a canonical archive extension:

- **Ordinary URL with a recognized archive suffix** (`.zip`/`.7z`/`.pak`/`.EXMOD`/...): the URL
  basename is kept unchanged (pre-0.2.209 behaviour).
- **Opaque URL (no recognized archive suffix)**, first match wins:
  1. the download response's `Content-Disposition` advertised filename (`downloadFile` returns the
     lowercased final-200 headers as `DownloadResult.headers`; `headerFileName` parses it);
  2. resolver metadata `fileName` + `fileExtension` (`nmrFileMetadata` from `modFiles.name` +
     `detectedFileExtension`; the marker path uses the picked file record, the full-link path the
     best-effort lookup above);
  3. the entry display name.
  `ensureArchiveExtension` appends the canonical extension (`canonicalArchiveSuffix`: `.7z`,
  `.zip`, `.EXMOD`, `.pak`, ... app archive kinds) when the chosen name lacks one (255-byte cap
  re-applied so the suffix survives).
- **Magic-byte last resort**: after verification an extensionless file whose kind was sniffed gets
  the sniffed canonical suffix; only supported app archive kinds are appended.
- **Verification** (`verifyArchiveFile`): the strict extension-matched mismatch rejection is
  unchanged. When the path has no recognized archive suffix it sniffs magic: 7z
  (`377abcaf271c`), ZIP (`PK\x03\x04`/`PK\x05\x06`/`PK\x07\x08`), or a bare EXMOD JSON object with a
  `Rows[]` array (≤16 MiB); anything else keeps the historical `{ok:true, kind:'unknown'}` pass.
- Verification, extraction routing (`archiveKindForPath`) and the `.modinfo.json`/`.readme.md`
  sidecars use the final name/base, so the renamed archive stays consistent with its sidecars and
  `mods extract`.

Live evidence (0.2.209, before the fix): a free-account full link for mod 433/file 3722 downloaded
`downloads/07d817d2-a84c-4221-b0e2-15d0f7639349` (1510 bytes, magic `377abcaf271c` = 7z) under
the opaque CDN UUID with no extension; anonymous `modFiles` metadata for that file is
`name: "DH'S Point Dumps 1.0"`, `detectedFileExtension: "7z"` (entry display name "DH's Talent
Point Dump"). That is the exact opaque-URL + `.7z` case the naming/sniffing fixes cover.

## Credentials and redaction

API key precedence (`app/credentials_nexusmods.ts` `readNexusApiKey`): env `IMC_NEXUSMODS_APIKEY` >
config `nexusmods_apikey` > legacy env `IMC_NEXUS_API_KEY` > `<app dir>/credentials.json`
(`nexus.apiKey`, flat `nexus_api_key`); empty/whitespace counts as absent. Get a free key from
`https://www.nexusmods.com/settings/api-keys`. Config is masked as `***` in `imc config` text and
`--json` ([config store](imc-config-store.md#imc-config)), user-owned and never rewritten.

Both the API key and the pasted `key`/`expires` pair are **credentials** and are never persisted or
echoed:

- Never written to `modinfo.json`, readmes, caches, sidecars, `download_link.json` files or logs.
- Every user-facing echo (download line, not-found/ambiguous errors, JSON row `{name}` + error triplet message, the `Downloaded mods:` summary) goes through `nexusLinkDisplay` and then `redactSensitiveUrl`, which drops the nxm query and masks `key`/`expires`/`user_id` plus the CDN signature params (`h`, `signature`, `sig`, `x-amz-*`) in any other text.
- `net.ts`'s debug URL line and its non-200 `Download failed … from <url>` line go through `redactSensitiveUrl`, so `debug` cannot leak the pair.
- Error strings are fixed text: raw Nexus response bodies/messages are only pattern-matched (`/valid api key/i`, `/authentication method/i`) and never interpolated; the pair is never echoed.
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
| **no API key** (with or without a pair) | `NexusMods download needs a free API key from https://www.nexusmods.com/settings/api-keys. Set nexusmods_apikey … or env IMC_NEXUSMODS_APIKEY …`; no request is made | yes |
| `401` message "valid API Key" | `NexusMods: API key rejected (401) - check nexusmods_apikey …` | yes |
| `401` message "authentication method" | `NexusMods: no API authentication was accepted (401) - set nexusmods_apikey …` | yes |
| `401` **with** a pair, other message | `the nxm link was rejected or expired - … copy a fresh link` | yes |
| `401` without a pair, other message | `API key rejected (401) - check nexusmods_apikey …` | yes |
| `403` **with** a pair | `the nxm link was rejected or expired - … copy a fresh link` | yes |
| `403` without a pair | free-account/premium message (mod page + "Mod manager download" / manual) | yes |
| `410`/`429`, or 200 with no URI | existing messages | yes |

The 401 message classification (0.2.209) distinguishes a missing authentication method from an
invalid API key; a stale/rejected pair is still "rejected or expired", never "bad API key". The
manual-download line from 0.1.124 still prints.

## Tests and verification

`test_repo_parsers.mjs` 137/137 at 0.2.209 (153/153 at 0.2.213 incl. `modFiles` pre-flight / `browserFallback`; V53b GraphQL Application headers, V63 full link, V64 encoding,
V65 marker regression, V66 403-with-pair, V66b 401-with-pair, V66c 401 bad key / V66d 401 no-auth,
V67 incomplete pair, V68 no-key, V68b no-key-with-pair fail-fast before any request, V69
synthesized entry, V70 redaction, opaque-URL metadata lookup / `fileName`+`fileExtension` on
`FileUrlResolution`), new `test_download_naming.mjs` 19/19 (Content-Disposition > resolver metadata
> entry name > sniffed suffix, ordinary-suffix URL unchanged, sidecar/verification consistency),
`test_net_transport.mjs` 51/51 (`DownloadResult.headers`), `test_pack_container.mjs` 132/132
(extensionless 7z/ZIP/bare-EXMOD magic verification), new `test_credentials_nexusmods.mjs` 14/14
(precedence/whitespace/credentials/fingerprint), new `test_config_masking.mjs` 7/7 (secret key
detection/masking), new `test_setup_nxm_handler.mjs` 146/146 (token validation, handler
snapshot/restore, dry-run; corrected in 0.2.210 so the API key is never backed up), new
`test_nxm_forward.mjs` 87/87 (0.2.220 non-Icarus `nxm://` forwarding: Windows `.reg`/quoting,
Linux `.desktop`/XDG, Icarus-only guard, cache error keys + redaction, real detached spawn,
download JSON/summary/exit/result-line), `probe_imc_handler.mjs` 41/41, `test_imc_handler.mjs`
127/127,
`probe_command_help.mjs` 136/136
(131 at 0.2.209; +5 Nexus browser/selector rows), `test_mcp_server.mjs` 175/175,
`test_config_descriptions.mjs` 117/117, `test_mod_match.mjs` 259/259 (0.2.228 adds V5v-V5ad for
`parseNexusOperandLink`: link operand + trailing `@file:`/`@type:`/qualifier parsing and errors),
`test_nexus_update.mjs`
285/285 (browser-assisted downloads + `@file:`/`@type:` selectors; +22 output/debug/summary checks
in 0.2.214, +1 non-error color check in 0.2.215, +2 yellow notice/stderr-write checks in 0.2.216);
`tsc` clean; help shows 0.2.213.

## Limits and open items

- Live download observed (0.2.209, free-account full link): the opaque CDN UUID download succeeded
  (1510 B, 7z magic) but was saved without a name/extension before the naming fix. The fixed
  naming path (Content-Disposition presence on a fresh signed CDN response, metadata + sniff
  fallback) is covered offline by `test_download_naming.mjs`; a fresh post-fix live download was
  not run.
- `.rar` stays unsupported/unverified; `.7z`/`.zip`/bare `.EXMOD` verify via suffix or magic sniff;
  extensionless unknown payloads pass as `unknown` (historical pass-through), never silently
  skipped.
- The `nxm://` handler is opt-in and reversible (`setup nxm-handler`, never `setup all`). Since
  0.2.220 a valid non-Icarus `nxm://` link (any game domain other than `icarus`, or a foreign host)
  is forwarded to the cached previous handler saved by `setup nxm-handler` (or errors with
  `NXM_FORWARD_NO_HANDLER` / `NXM_FORWARD_INVALID_CACHE` / `NXM_FORWARD_FAILED` when no usable cache
  exists); malformed links and collections still fail on the resolver side.

## Source

2026-12-04-todo-download-nxm-nexus — the
implementation plan (grammar, code touchpoints, error matrix, test vectors) as shipped in
`d9cf11f`. See also the 2026-12 changelog (archive not published).
