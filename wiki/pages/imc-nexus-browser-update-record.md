---
type: archive
area: repos
updated: 2026-12-20
sources: [2026-12-19-todos-nexus-update, 2026-12-04-todo-download-nxm-nexus, app-changelog-2026-12-02]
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

## Browser update test coverage

`test_nexus_update.mjs` 291/291 (pure/in-process fakes: headed-only source gate and launch plans, discovery/teardown/config, capture parsing/validation, debug-only ignored links + redaction + nxm-only navigation filter, expected-action block plain/color + yellow heading/numbering/cyan/no-red, `nexusNoticeLine` yellow info/blank/ANSI pass-through, stderr-write source gate (no `console.error` red), mutex, SIGINT cleanup, hook flag/key rules, download/update flows, non-JSON final summary blank-line/color gate, selectors, sidecar memory, JSON/exit codes, repack/pack `-n` flag acceptance/rejection matrix G1g/G1h). `probe_repack_online.mjs` 13/13 (offline fixture repo + local miss fallback: local hit wins, true miss by `id:` and plain name downloads+extracts+packs, pack-container fallback, `-n` accepted on repack, foreign nxm rejection, ambiguity/typed-path/path-shaped guards, pinned vs unpinned constituent, invalid-surface rejections). Extended: `test_mod_match.mjs` 259, `test_repo_parsers.mjs` 153, `test_mcp_server.mjs` 175, `test_config_descriptions.mjs` 117, `probe_command_help.mjs` 137, `probe_pack_by_id.mjs` 39, `test_download_naming.mjs` 19, golden `--check` 27/27 (re-pinned for the 0.2.230 help + deferred local-miss line).

## Source

2026-12-19-todos-nexus-update - the retired 0.2.213
plan (L1-L12, O1-O11, capture ladder, profiles/teardown, tests, manual acceptance).
2026-12-04-todo-download-nxm-nexus - the
operand/credential foundation and the free-account route this feature automates. See also the
2026-12 changelog (archive not published).
