---
type: entity
area: transport
updated: 2026-12-29
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-23-todos-ue4ss-rework]
as-of: 0.3.247
---

# HTTP transport and self-update

## `app/net.ts` — one transport

All HTTP(S) traffic goes through ONE module; nothing else opens a socket. Imports are node builtins +
`./utils.ts` only (no config coupling), which is what lets the test suite load the REAL text.

**One core, two wrappers**: `requestWithRedirects(rawUrl, opts)` returns
`{exchange, error}` and **never rejects or throws synchronously** (an invalid URL inside a response
callback used to crash the whole CLI). `httpsGet()` is the JSON/API wrapper (`{status, body}` sentinel,
`User-Agent`, GitHub `Accept` header); `downloadFile()` is the streaming wrapper.

**Timer ownership is split deliberately** — this is the contract, not an implementation detail:

- the CORE arms the socket-inactivity timer at request creation (so a server that never sends headers
  is covered) and clears it on a redirect hop and on every failure;
- once a final response arrives the timer BELONGS TO THE CALLER: `exchange.refresh()` on every received
  byte (slow-but-alive transfers complete), `exchange.stop()` on EVERY terminal path.

Every caller must `stop()` — an armed timer outliving its request kept the event loop alive (the CLI
hung after the work was done) and could later destroy a pooled keep-alive socket.

**Redirects**: relative `Location` values resolve against the CURRENT URL; 303 and other 3xx behave like
any redirect; the hop counter is capped at 5 → `'too many redirects'`. Unresolvable/absent Location or
any non-`http(s)` scheme → `'bad redirect'`.

**Schemes**: `http:` and `https:` both work. The core module is chosen PER HOP from that hop's own
scheme (`node:http` / `node:https`), so a redirect may switch between them; a plain-`http` download
that 301s to `https` (or the reverse) completes. Every other scheme is rejected before a socket is
opened. (0.2.193 replaced the old https-only rule, which had made `http://` URLs pass the operand
grammar and then die in the transport.)

**Failure sentinels, not exceptions**: `httpsGet` returns `{status: 0, body: ''}` on transport
failure/timeout; `downloadFile` returns `{ok: false, error}`. A body that closes before `'end'` and a
clean end whose byte count disagrees with `Content-Length` are BOTH failures — a partial archive is
never renamed into place.

**`downloadFile` streaming**: bytes go to `<outPath>.download`; the rename happens only after HTTP 200
+ a complete body; the temp is cleaned on every failure path. Its optional 4th argument
`onProgress(written, total)` reports bytes for an interactive-TTY activity block. The repo downloads,
the setup installers (`setup opencode now`, `setup 7zip`, `setup repak`, `setup unrealpak`,
`setup ue4ss` without `now`), `imc update` downloads and `setup wiki` pass the shared
`liveDownloadProgress(what)` from `app/core/cli_output.ts` (`Downloading <what> (<total> MB)` over
a 30-cell `━`/`─` bar with `written/total MB`, `speed MB/s`, `elapsed h:mm:ss`, 250 ms throttle;
colored through the shared color gate on stderr, erased with cursor-up/erase-line before real
output; see [testing](imc-testing.md#output-stream-convention)). `net.ts` imports only
`progressClear` from that module. Wording is preserved byte-for-byte from the pre-extraction code
(`'timeout'` → `'download timeout'`, redirect loop stays SILENT because the caller reports it).

**`httpStatusHint()`** is per-status: 401 `(unauthorized)`, 403 `(forbidden)`, 404
`(not found - broken/removed link)`, 410 `(gone)`, 429 `(rate limited)`, other 4xx
`(request rejected by the server)`, 5xx `(server error - try again later)`. **A 4xx is not
automatically a dead link** — the live Firestore endpoint answers 403.

## `imc update` — self-update

`app/update.ts` owns the WHOLE process (release discovery, asset pick, download, ZIP extraction, magic
verify, swap, leftover cleanup). `main.ts` owns only the CLI grammar + `UpdateError` → `ExpectedError`
mapping, so a failure is message-only exit 1.

**Grammar**: `imc update [<latest|version>] [--pre-release] [--json]`. Bare `update` is the READ-ONLY
status report. Dispatched on the RAW `process.argv[2] === 'update'` before the usage gate and the pack
fall-through — otherwise bare `imc update` would be packed as a mod named "update".

### Pre-release policy

Two releases exist: `v0.1.60` and `v0.1.100`, both published as **pre-releases** — so
`/releases/latest` 404s on this repo even though releases exist. That 404 means "no stable release",
never "nothing was published".

| invocation | installs |
| --- | --- |
| `imc update latest` | newest STABLE release only |
| `imc update latest --pre-release` | newest release overall |
| `imc update 0.1.60` | exactly that release, pre-release or not |

When only pre-releases exist, `latest` fails with a pre-release-aware message naming the tag and
suggesting `--pre-release` — never "nothing was published".

The status listing shows EVERY published release, newest first by publish date, one line each:
`  * 0.5.96  2026-11-22 pre-release (current)`. Local facts never enter the list.

### Asset naming — ONE contract

`package.json` `releaseAssets` is consumed by BOTH the updater and `build_bun.mjs --release`, so an
uploaded asset can never drift from what the updater looks for:

```
windows-x64 → imc-windows-x64.exe     linux-x64 → imc-linux-x64     darwin-arm64 → imc-darwin-arm64
```

Platform names normalize `win32`/`win` → `windows`; arch normalizes `amd64` → `x64`. Lookup is exact
first, then ASCII case-insensitive.

**Outer vs inner names**: the outer release asset / ZIP keeps the dashed `releaseAssets` name
(`imc-windows-x64.zip`, `imc-linux-x64.zip`, `imc-linux-arm64.zip`). Inside the ZIP the payload is
the plain `binName` from `package.json` (`imc.exe` on Windows, `imc` elsewhere) next to the license
files and version readme; `updatePayloadName()` returns that expected payload name. The desktop
first-run variant adds `_setup` to the ZIP stem (`imc-windows-x64_setup.zip`; Windows/Linux only,
never a self-update candidate).

**The container may differ**: per platform the ladder is the BARE executable, then `<stem>.zip`, then
`<name>.zip`. Dashed names remain the outer asset/ZIP contract - only the packaging changed.

### Install pipeline

normalize current → fetch release → numeric dotted compare → already-current / installed-is-newer are
no-op success (NO download) → pick download (bare or zip) → remove stale temps → download → bare:
verify magic + swap; zip: download to `<exe>.new.zip`, extract via the native backend ladder, find the
binary, move to `<exe>.new`, verify + swap. Any failure removes temps and leaves the target untouched.
Both the ZIP and the bare download stream through `liveDownloadProgress('imc ' + release.version)`
and clear the block before continuing.

- **ZIP payload discovery**: the plain payload basename first (`updatePayloadName()`: `imc.exe` on
  Windows, `imc` elsewhere), else the SINGLE file carrying the platform's executable magic (older
  zips whose payload used the dashed asset name still install). Zero or 2+ magic candidates is a
  hard error - the updater never guesses.
- **Magic check**: PE `MZ` on windows, `\x7fELF` on linux, Mach-O magics on darwin. This is what keeps
  a GitHub HTML error page from landing as `imc.exe`.
- **Self-replace**: Windows locks a running exe but allows rename, so `<exe>` → `<exe>.old`,
  `<exe>.new` → `<exe>`, delete `.old` best-effort (rolled back if the second rename fails; a still
  mapped `.old` is deleted by the NEXT invocation). POSIX: chmod 0755 + atomic `rename(2)`.
- **Startup cleanup** (`cleanupUpdateLeftovers`, called FIRST in `main()`) removes `<exe>.old`,
  `.new`, `.new.download`, `.new.zip`, `.new.zip.download` and `.new.extract`.
- **Source-run refusal**: `process.execPath` is bun under `bun imc.ts`, so install mode refuses it
  (replacing bun itself would be wrong). `IMC_UPDATE_EXE` is the explicit override every probe uses.
- **Exit codes**: status 0 whenever the listing was fetched; install 0 on installed/already-current/
  newer-installed, every failure 1.
- **Setup variant assets**: `*_setup.zip` (e.g. `imc-windows-x64_setup.zip`,
  `imc-linux-x64_setup.zip`; built by `builder/build_bun.mjs --release` on Windows/Linux) is the
  desktop first-run release variant (see [DO_SETUP start-up](imc-do-setup.md));
  `isSetupVariantAsset()` excludes it from `findReleaseDownload` / `pickReleaseDownload` /
  `downloadInfoFor`, so `imc update` never picks or offers it as a self-update asset.
- **`--json`** emits ONE document with human lines suppressed. Status rows carry `version, title,
  releaseNotes, prerelease, publishedAt, tag, url, asset, downloadUrl, downloadType, downloadSHA,
  current`.

## Source

app-agents-md-2026-12-02 — sections
`## HTTP transport` and `## Self-update`.
