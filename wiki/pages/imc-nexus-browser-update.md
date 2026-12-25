---
type: entity
area: repos
updated: 2026-12-24
sources: [2026-12-04-todo-download-nxm-nexus, app-changelog-2026-12-02, 2026-12-19-json-layout-spec, 2026-12-19-json-layout-spec-extension, 2026-12-19-todos-nexus-update, 2026-12-19-todos-repacking-with-nxm, 2026-12-24-test-cleanup]
as-of: 0.2.230
---

# NexusMods browser-assisted downloads (`--nexusmods-allow-open`)

Since 0.2.213, a free-account NexusMods download/update that the API refuses (HTTP 403 without a site-minted `nxm://` pair) can be completed with one visible browser click; since 0.2.214 the browser notices, debug diagnostics and final summary are shaped as below, and since 0.2.216 info notices are yellow and written with `process.stderr.write` (never Bun's red `console.error`): only error messages may use red/orange/reddish colors. Since 0.2.230 the same flag is also accepted on repack/pack with inputs, which additionally get an automatic online download fallback on a true local miss (see [repack/pack online fallback](#repackpack-online-fallback-02230)). This page is the home for `--nexusmods-allow-open` / `-n`, the browser capture contract, the dedicated profile and the `@file:` / `@type:` selectors. Operand grammar and credentials: [Nexus link operands](imc-nexus-links.md); selector grammar: [search and selectors](imc-search-selectors.md); module map: codemap (not published).

## Flag grammar and scope

| surface | flag |
| --- | --- |
| `imc mods download <mod> ... [--out <dir>] [-f <f> ...] [--nexusmods-allow-open\|-n] [--json]` | allowed (online operands only) |
| `imc mods update ["*"\|all\|<mod> ...] [--fresh] [-f <f> ...] [--nexusmods-allow-open\|-n] [--json]` | allowed |
| `imc mods update <mod> ... [-f <f> ...] [--nexusmods-allow-open\|-n] [--json]` | allowed |
| `imc <mod> ... [--out ...] [--nexusmods-allow-open\|-n] [--json]` (repack, >=1 input) | allowed |
| `imc pack <mod> ... --type <t> [...] [--nexusmods-allow-open\|-n] [--json]` (pack / pack container, >=1 input) | allowed |
| bare `imc mods update` (compare only), no-name `imc mods download` (local listing), `imc convert`, no-input `imc pack`, `imc deploy`, and every other command | rejected in `main()` |

The rejection is `ExpectedError: --nexusmods-allow-open is only valid with mods download <mod> ..., mods update <mod> .../all/*, or repack/pack with inputs (bare mods update only shows update info; see --help)` - never silently ignored. `--json` and non-TTY runs are allowed. **Off:** the free-account case fails with `this NexusMods download needs a browser click; pass --nexusmods-allow-open to open a visible browser`, launches no browser, counts that item as failed, lets the rest of the run continue and sets the normal exit code (`1` all failed / `2` partial for `mods download`, named update and `all`/`*`; repack/pack exit `1`); JSON never gets a `skipped` key. **On:** that one case gets the browser fallback; direct API/premium downloads never open a browser.

## Free-account browser flow

1. `createNexusOpenHook()` checks the API key first (`readNexusApiKey`): no key returns `NexusMods download needs a free API key from https://www.nexusmods.com/settings/api-keys (no browser was opened)` before any browser decision; a rejected key (401) never reaches the hook.
2. The hook is offered the fallback only when `resolveNmrFileUrl` returned `browserFallback: true` (the free-account 403 **without** a pair; 401s, pair 403s and other errors do not set it).
3. `openNexusUpdate` serializes sessions process-wide (`withNexusMutex`: one visible window at a time while a pooled batch continues around it), reads the anonymous `modFiles` pre-flight (`listNmrModFiles`, cached, `--fresh` forces) and builds the page URL from the entry marker: `https://www.nexusmods.com/<domain>/mods/<modId>`; a known/selected `fileId` (or the sole current file) adds `?tab=files&file_id=<fid>&nmm=1`; a multi-file mod without a selector, or a single-file list fetch failure, uses `?tab=files&nmm=1`; `nmm=1` is always present.
4. Browser choice (`config.nexusmods_browser`, read by `nexusmodsBrowserFrom`): missing/empty is a silent `auto`; `auto` picks the first installed of Chrome -> Edge -> Firefox; explicit `chrome`/`edge`/`firefox` (case-insensitive) only; an unknown value warns once per distinct raw value and falls back to `auto`.
5. The user logs in if needed and clicks Vortex (top button, single-file) or **Mod manager download** (Files tab); the nxm link is captured in-process, the browser closes, and `downloadModEntry` retries `resolveNmrFileUrl` once with `target = {fileId, key, expires}` on top of the required API key. The nxm `key`/`expires` pair and the API key are never logged, printed, cached, sidecarred or put in JSON.

## Headed browser drivers and capture

Both drivers run a real visible window, **never headless** (no launch plan carries a headless flag and a source-level test asserts the module contains no headless flag strings). No npm dependency: Node/Bun built-in `fetch` + `WebSocket` + `spawn`.

- **Chrome / Edge (CDP):** `--remote-debugging-port=<port> --user-data-dir=<profile> --no-first-run --no-default-browser-check --hide-crash-restore-bubble --disable-session-crashed-bubble --window-size=1280,800 --window-position=40,40 --lang=en-US <url>`; polls `http://127.0.0.1:<port>/json/list` for the page WebSocket target and speaks JSON-RPC.
- **Firefox (WebDriver BiDi):** `-no-remote -profile <profile> --remote-debugging-port <port> --width 1280 --height 800 <url>`; `user.js` sets `remote.active-protocols=1` plus welcome/telemetry/crash-restore/infobar-off prefs; polls `ws://127.0.0.1:<port>/session`, `session.new`, top-level `browsingContext.getTree`/`create`, viewport 1280x800.

Capture layers, in order (the first valid link wins; `parseGenerateDownloadUrlBody` only accepts a JSON `{url:"nxm://..."}` body <= 256 KiB):

1. **Download-endpoint response interception:** CDP `Fetch.enable` (`*GenerateDownloadUrl*`, `requestStage: 'Response'`) reads the body and fulfills it with `{}`; BiDi `network.addIntercept` (`responseStarted`) + `network.getData` + `network.provideResponse` `{}`. No OS `nxm://` handler is ever invoked.
2. **Injected click capture:** CDP `Runtime.addBinding('__imcNxmCapture')` + `Page.addScriptToEvaluateOnNewDocument` intercepts an `nxm://` click and reports the href; BiDi `script.addPreloadScript` with channel `imc-nxm`.
3. **Navigation fallback:** CDP `Network.requestWillBeSent` / `Page.frameRequestedNavigation` / `Page.frameScheduledNavigation` (+ `Page.stopLoading`); BiDi `browsingContext.navigationStarted`. The `Page.frame*` and `browsingContext.navigationStarted` events forward only `nxm://` URLs (`nxmSchemeUrl`), so normal page loads are never fed to validation.

`checkBrowserLink` wraps `validateCapturedNxm` for the driver: valid links are accepted; a link rejected for another reason (malformed nxm, wrong domain/mod, collection, non-numeric id, missing `key`/`expires`) is **silent unless debug mode is on** (`--debug` / `IMC_DEBUG`, passed down as `debug` from `makeNexusOpenHook`), in which case it prints `ignored browser link: <reason> - <link>` and keeps waiting. The displayed link goes through `browserLinkDisplay` (`nexusLinkDisplay` + `redactSensitiveUrl`), so a malformed or non-nxm URL shows with `key`/`expires`/`user_id`/tokens/signatures replaced by `***`. With an expected `fileId`, a click on another file **always** (even without debug) prints `clicked file <got>, expected file <want> - click the right file's "Mod manager download"` and keeps waiting. Without a selector, a multi-file mod accepts the first valid nxm click for that mod and downloads the clicked `fileId`.

## Dedicated profile and teardown

- Dedicated persistent profile per browser: `<app_temp_dir>/nexus_browser/<browser>/profile` (never the user's normal profile). The login and Turnstile/Cloudflare clearance persist there across runs (done once). The `nxm://` handler (`setup nxm-handler`) is not involved.
- **Windows and Linux only.** macOS returns `NexusMods browser downloads are supported on Windows and Linux only (macOS is not supported yet)`.
- Closing the window before capture fails with `the NexusMods browser window was closed before a download link was captured`. A profile already in use (or startup failure) returns `the NexusMods browser profile is already in use by another browser or imc process`; the exact-profile fallback is **not** run in that case, so the user's own browser or another imc process is never killed.
- Teardown kills only our process tree and only processes carrying **our exact profile argument**: Windows `taskkill /PID <pid> /T /F` plus a PowerShell `Win32_Process` scan matching `--user-data-dir` / `-profile` against the exact profile path; Linux process-group kill plus a `/proc/<pid>/cmdline` argv scan (`findLinuxProfilePids`).
- `SIGINT` (Ctrl+C) during the wait closes the browser through the same cleanup and exits `1`. The TTY progress block is cleared before the browser opens and resumes afterwards.

## Browser notices and JSON additions

Live, credential-free notices on stderr (only when the browser path runs):

- `Opening NexusMods in <Browser>: <url>`, then a blank line, the expected-action block
  (`nexusExpectedActionLines`: `What to do in the browser:`, `  1. Log in to NexusMods` if prompted
  (Cloudflare/Turnstile may ask for a check), `  2. Click "Mod manager download" for the file (or
  Vortex for a single-file mod).`, `The nxm link is captured automatically when you click; close
  the browser window to cancel.`) and another blank line. Info notices (`Opening ...`, debug
  `ignored browser link ...`, the captured-link line) are yellow; the expected-action block has a
  yellow heading, yellow numbering (`  1. ` / `  2. `), cyan key phrases, plain body text and a
  yellow hint (no dim, readable on dark terminals). Only error messages use red/orange/reddish
  colors. All of this is colored only when `isColorEnabled({ stream: process.stderr })` is true,
  and notice lines are written via `process.stderr.write` (`nexusNoticeLine`), never
  `console.error` (Bun paints `console.error` text red); the plain text is identical with or
  without ANSI.
- Debug-only: `ignored browser link: <reason> - <redacted link>`.
- `<id>: captured nxm link for file <fid> (<fileName>) - closing <browser>, downloading`.

A normal (non-`--json`, non-handler-URI) download/update run ends with a blank line then
`Downloaded mods: <names>` or `Downloaded mods: (none)`; green on full success, red when anything
failed or nothing was downloaded, through the shared `isColorEnabled()` gate (interactive stdout
TTY, `NO_COLOR` wins, `FORCE_COLOR` forces), so piped output is plain. `--json` and the
`imc://`/`nxm://` handler result line are unchanged.

Success JSON may add `browserOpened: true` and `fileId` (per-name `mods download` record, summary `mods` row, named `mods update` record). `mods update all --json` adds `summary.browserOpened: <n>` and `summary.browserOpenedMods: [<names>]` only when at least one update used the browser. Failed needs-flag/browser JSON records put the hook error text (naming the flag) in `error` instead of `'download failed'`. Without browser involvement every existing text/JSON/exit output (apart from the 0.2.214 blank-line/color summary above) stays byte-identical.

## Nexus file selector rules

Since 0.2.228 selectors also attach to a Nexus link operand (`nexus://<domain>/<id>@file:<glob>`,
short `nxm://<domain>/mods/<id>@type:<value>`; `parseNexusOperandLink` strips trailing qualifiers and
`resolveNmrOperand` applies `qualifiersMatch` + `resolveNexusSelector`); a selector cannot combine
with a full `nxm://.../files/<fid>` link that already names a file
(`NexusMods: @file:/@type: cannot be combined with an nxm link that already names file <fid>.`).
A link with no selector keeps the normal path below. Worked examples with each selector's effect:
[file selector examples](imc-nexus-links.md#file-selector-examples).

| selector | rule |
| --- | --- |
| `@file:<digits>` | exact Nexus file id pin (`@file:0` errors); archived/old rows allowed; membership is validated when the list is readable, otherwise still passed to the URL |
| `@file:<other>` | case-insensitive `*` filename glob over **current** files only (`category` not `ARCHIVED`/`OLD_VERSION`), first match in API order wins (no ambiguity error); no match errors listing current files |
| `@type:<value>` | exact, case-insensitive, **unique** match; two or more matches are an ambiguity error listing candidates, zero errors listing what is available; no glob |

`@type:` matches the modinfo/EXMOD `type` key, `files` keys (excluding `nexus`), the Nexus current file extension (`detectedFileExtension`, fallback name suffix), another registry's single-file URL extension, and on local sidecars the same modinfo rules; a sidecar-less local archive matches its own archive extension (`Foo.zip` -> `zip`). A `type`-only match uses the normal default pick only when unambiguous. `@type:` never selects GitHub release assets (`@release:`/`@asset:` unchanged).

`@file:` selects a NexusMods file only: on a non-Nexus entry `@file: selects a NexusMods mod file and needs a NexusMods entry`; local surfaces (`mods extract`/pack/`mods meta`) reject `@file:`.

Grammar: qualifier values are non-empty without whitespace, `/` or `#`; a space errors `spaces are not allowed in an id - use * to bridge filename parts`, `/` or `#` errors `@file:/@type: value cannot contain / or # (use * to bridge filename parts)`. One trailing `@` qualifier per token (`@file:` and `@type:` cannot combine; `@file:`/`@type:` are ignored by `qualifiersMatch` as match predicates and checked by the selector layer). Empty `@file:`/`@type:` falls back to the generic `@<version>` qualifier; a `#` tail after the qualifier starts the branch.

## Sidecar memory and update re-resolution

A downloaded Nexus `nmr` sidecar keeps `files.nexus: nexus://<domain>/<id>` and may add `nexusFileId` (number), `nexusFileName` (string), `nexusFileGlob` (string) and `nexusFileType` (string). `nexusFileId`/`nexusFileName` are informational; `nexusFileGlob`/`nexusFileType` are written when the operand used that selector. `mods update all` re-resolves the remembered selector against the **fresh** current file list - `nexusFileGlob` first, else `nexusFileType` (unique; ambiguity errors) - and never reuses a stale `nexusFileId` as the target. A remembered-selector list failure, unmatched glob/type, or ambiguous type fails that item without opening a browser (`... - no browser was opened`). Multi-file without a remembered selector uses the first valid click; single-file uses the sole current file and validates the click against it.

## Repack/pack online fallback (0.2.230)

`imc <mod> ...` (repack) and `imc pack ...` (pack / pack container) resolve through `resolveModSource(input, filters, { online: { allowOpen } })`; `runRepackCommand` always passes `{ allowOpen: args.nexusmodsAllowOpen }` so the fallback is automatic and `-n` only gates the browser click (premium / API-key downloads work without it). Rules:

- **True local miss only.** `resolveLocalMod` gets a `missSink` that captures the `Mod source not found` / `Did you mean` report as a thunk instead of printing it. Only a local miss falls through to `downloadOnlineModSource(input, filters, allowOpen)` (`resolveOnlineOperand` + `downloadModEntry` + `makeNexusOpenHook(allowOpen)`), which extracts the downloaded archive through the normal local auto-extract resolver and continues the existing expansion. On success only the online lines are printed; on failure the deferred local-miss report is flushed first, then the buffered online lines (`Mod not found in repos: <input>`, filter text, needs-flag error, ...) and exit `1`.
- **Never online.** Ambiguous local resolution (`Too many possibilities`), a typed non-container hard stop, a filter miss (`filters.length > 0` excluded every candidate), and path-shaped tokens (absolute, `.\`, `..\`, drive letter, or containing any `\`) never trigger a download.
- **Link operands.** `nexus://` / `nxm://` tokens (including appended `@file:` / `@type:` qualifiers) short-circuit local resolution and resolve online directly. A foreign-domain `nxm://` link (not `icarus`) errors `NexusMods: <display> is not an Icarus link - foreign-domain nxm links are not downloaded or forwarded by repack/pack.` and is never forwarded to the cached previous handler.
- **Merged-pack constituents.** `RepackExpansionContext.online` is carried through nested expansion (`expandRepackSource`) and `resolveConstituentHit`; unpinned constituents fall back online on a true miss (the exmod shipped-row fallback still applies when online fails), pinned constituents pass no online option and never auto-download a different version.
- **JSON.** Download lines go through the existing repack console capture: stdout stays the repack document, stderr carries progress/warnings, warnings still land in `summary.warnings`; a failed first input still closes with `PACK_FAILED`.

Retired plan (verbatim, 0.2.230): 2026-12-19-todos-repacking-with-nxm.

## Browser error messages

| condition | message |
| --- | --- |
| no API key | `NexusMods download needs a free API key from https://www.nexusmods.com/settings/api-keys (no browser was opened)` |
| flag off (free-account 403) | `this NexusMods download needs a browser click; pass --nexusmods-allow-open to open a visible browser` |
| no browser installed | `NexusMods: no supported browser found (install Chrome, Edge or Firefox, or set nexusmods_browser)` |
| macOS | `NexusMods browser downloads are supported on Windows and Linux only (macOS is not supported yet)` |
| profile busy | `the NexusMods browser profile is already in use by another browser or imc process` |
| window closed | `the NexusMods browser window was closed before a download link was captured` |
| no selector match | `NexusMods: @file:<glob> matches no current file (available: ...)` / `... @type:<value> matches no current file ...` |
| ambiguous `@type:` | `NexusMods: @type:<value> is ambiguous (<names>) - use @file:<fid> or @file:<glob> - no browser was opened` |

## Record and tests

Retired-plan divergences, the manual live-acceptance script/results and remaining gaps, the
test/probe counts and the sources: [NexusMods browser update record](imc-nexus-browser-update-record.md).

