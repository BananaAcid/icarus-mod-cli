---
type: archive
area: repos
updated: 2026-12-24
sources: [2026-12-19-todos-nexus-update, 2026-12-04-todo-download-nxm-nexus, app-changelog-2026-12-02, 2026-12-24-test-cleanup]
---

# NexusMods browser update - design record and tests

Companion to [NexusMods browser-assisted downloads](imc-nexus-browser-update.md) (the living rules):
where the shipped feature diverges from its retired plan, which real-account acceptance items are
still open, the test/probe coverage, and the sources.

## Design record - retired plan (2026-12-19)

The 0.2.213 plan (`TODOS_nexus_update.md`, verbatim:
2026-12-19-todos-nexus-update) shipped; where the
code differs from it:

- **Short alias:** O11 resolved to `-n` (`-o` was already `--out`).
- **No-flag semantics:** O3 supersedes O4 - a free-account 403 without the flag is a **failed item**
  with exit `1`/`2`, not a silent skip with exit `0` (the run still continues).
- **Not in the plan (live-tested follow-ups, 0.2.214-0.2.216):** ignored browser links are
  debug-only with credential redaction; the blank line + expected-action block after
  `Opening NexusMods ...`; the blank-line `Downloaded mods:` summary; info notices are yellow and
  written with `process.stderr.write` because Bun paints `console.error` red (only errors may be
  red).
- **Not in the plan (later extensions):** 0.2.228 attaches `@file:`/`@type:` to `nexus://`/`nxm://`
  link operands; 0.2.230 adds the automatic repack/pack online fallback and accepts `-n` there (see
  the sections on the living page).
- **Phase 0 spike and the `RESEARCH_NXM_DL` prototypes** stayed outside the repo; only their
  browser launch / CDP / BiDi / event parts were ported (no headless, image-relay or console-UI
  code).

**Acceptance status.** Only the Windows free-account download core is verified on the real site
(`imc mods download "nexus://icarus/429" -n`: browser opened, Vortex click captured, download
completed). Still open (needs the user's account/API key and a Linux host): the needs-flag error
plus batch-continue/exit code, `mods update all`/named update, the multi-file Files-tab click with a
real `@file:`/`@type:`, the premium direct-API path opening no browser, window-close and Ctrl+C
teardown, `--json` mode, and one Linux run.

> [!warning] Superseded 2026-12-24 — manual acceptance run
> (2026-12-24-test-cleanup, 3/3 PASS)
> Verified live on the real site with a free account: needs-flag error + exit 1 without a browser;
> `mods update all -n` batch update (sidecar rewritten, follow-up bare compare clean); named
> `mods update "nexus://icarus/429"` and `{ok:true,...,browserOpened,fileId}` JSON rows/summaries
> with clean stdout and no key/expires leak; real `@file:*manager*` selector click on mod 338
> (files tab, current file 3732); and one Linux run (WSL Debian + WSLg Chrome 159, Linux
> `imc` v0.3.238) with profile/downloads under `/tmp` and full teardown (no browser process left
> after capture). Still not live-verified: the premium direct-API no-browser route (no premium
> account; routing unit-tested), explicit window-close/Ctrl+C teardown on the real site, and the
> optional WSL Firefox run.

## Manual live acceptance (2026-12-24)

Script + raw results: 2026-12-24-test-cleanup (retired
`app/TEST_CLEANUP.md`; 3/3 PASS, no code change). Run on the real site with a free account in
isolated sandboxes (Windows tests used the compiled `imc.exe` per user request; Test 3 used the
Linux cross-compiled `./imc`); test folders were deleted afterwards.

- **Test 1 — `mods update all -n`:** without `-n` the needs-flag error fired, no browser opened,
  exit 1; with `-n` Chrome opened the files tab, the file 3565 click was captured and the window
  closed, BigFont 429 sidecar v0.9 -> v1 rewritten; `--json` summary included `upToDate:2`,
  `updates:1`, `warnings:1`, `downloaded:1`, `browserOpened:1`,
  `browserOpenedMods:["Bigger Russian UI Font"]`; follow-up bare compare `No updates available`,
  exit 0.
- **Test 2 — named update + `--json`:** without `-n` exit 1, no browser, row
  `{ok:false, error:["error","NEXUS_NEEDS_FLAG",...]}`, summary `{updated:0, failed:1, total:1}`;
  `-n` and `-n --json` downloaded file 3565 (row `{ok:true, browserOpened:true, fileId:3565}`,
  summary `updated:1`); selector `nexus://icarus/338@file:*manager* -n --json` opened
  `file_id=3732&nmm=1` and captured current file 3732 (`Pickup And Move 1.2.0 - For Icarus Mod
  Manager`). Notices/progress stayed on stderr; stdout was one valid JSON document; no key/expires
  leak.
- **Test 3 — Linux via WSL (Debian bookworm + WSLg):** Linux `imc` v0.3.238
  `mods download "nexus://icarus/429" -n -c /tmp/imc-wsl/overlay.json` opened Linux Chrome 159
  with profile `/tmp/imc-wsl/nexus_browser/chrome/profile`, captured the file 3565 click, closed
  Chrome, downloaded `BigFont 429 1 2026-12-01T22-09Z Ls9CoJkXQ.zip` (116,269 B) + sidecars under
  `/tmp/imc-wsl/downloads`, exit 0; no `nexus_browser` process left, nothing under `/mnt/e`,
  Windows browser not launched. Non-root setup: Chrome + 66 Debian lib packages extracted into
  the test `chrome-root/` with a `bin/google-chrome` wrapper (`LD_LIBRARY_PATH`,
  `--password-store=basic`).
- **Findings:** a "Slow download" click works — imc captures the `GenerateDownloadUrl` response
  carrying the nxm link (the browser-saved file is denied, not needed); `-c` overlay
  `app_temp_dir` does not move pre-CFG `APP_TEMP` (profile location), so set it in the store
  `config.json` (see [config store](imc-config-store.md)); the overlay still merges CFG keys.

## Browser update test coverage

`test_nexus_update.mjs` 291/291 (pure/in-process fakes: headed-only source gate and launch plans, discovery/teardown/config, capture parsing/validation, debug-only ignored links + redaction + nxm-only navigation filter, expected-action block plain/color + yellow heading/numbering/cyan/no-red, `nexusNoticeLine` yellow info/blank/ANSI pass-through, stderr-write source gate (no `console.error` red), mutex, SIGINT cleanup, hook flag/key rules, download/update flows, non-JSON final summary blank-line/color gate, selectors, sidecar memory, JSON/exit codes, repack/pack `-n` flag acceptance/rejection matrix G1g/G1h). `probe_repack_online.mjs` 13/13 (offline fixture repo + local miss fallback: local hit wins, true miss by `id:` and plain name downloads+extracts+packs, pack-container fallback, `-n` accepted on repack, foreign nxm rejection, ambiguity/typed-path/path-shaped guards, pinned vs unpinned constituent, invalid-surface rejections). Extended: `test_mod_match.mjs` 259, `test_repo_parsers.mjs` 153, `test_mcp_server.mjs` 175, `test_config_descriptions.mjs` 117, `probe_command_help.mjs` 137, `probe_pack_by_id.mjs` 39, `test_download_naming.mjs` 19, golden `--check` 27/27 (re-pinned for the 0.2.230 help + deferred local-miss line).

## Source

2026-12-19-todos-nexus-update - the retired 0.2.213
plan (L1-L12, O1-O11, capture ladder, profiles/teardown, tests, manual acceptance).
2026-12-24-test-cleanup - the retired manual live
acceptance script + results log (three tests, findings, PASS evidence).
2026-12-04-todo-download-nxm-nexus - the
operand/credential foundation and the free-account route this feature automates. See also the
2026-12 changelog (archive not published).
