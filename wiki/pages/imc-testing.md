---
type: entity
area: testing
updated: 2027-01-02
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-18-todos-ue4ss, 2026-12-19-json-layout-spec, 2026-12-19-json-layout-spec-extension, 2026-12-23-todos-ue4ss-rework, 2026-12-24-test-cleanup, 2027-01-01-user-handler-modpak-rework]
as-of: 0.3.248
---

# Testing and environment cheat sheet

## Gates

```powershell
cd app
bun imc.ts -h                        # real parse + run
bunx tsc --noEmit -p tsconfig.json   # error set must not grow vs baseline
bun tests\<name>.mjs                 # individual test / probe
```

- **Run the SOURCE, not `imc.exe`** - see [build and versioning](imc-build-and-versioning.md).
- Live manual acceptance (real free account, Windows + WSL Linux browser flow, 3/3 PASS
  2026-12-24): script, results and findings on
  [browser update record](imc-nexus-browser-update-record.md#manual-live-acceptance-2026-12-24).
- `tsconfig.json` is generated (gitignored) from `package.json`'s `tsconfig` section, which turns on
  `noUnusedLocals`: a dead import, type, constant, local or unread host binding fails the `tsc` gate.
  Delete the dead code instead of silencing it; when a declaration exists only so other modules may
  use it, it belongs in a module, not in `main.ts`.
- A probe needing an isolated app dir copies `app/**/*.ts` (plus `package.json` and the backend
  payload it uses) into its sandbox; it never copies the exe.
- **A probe that needs local data prints `SKIP`, it does not fail.** Fixture-bound tests (a
  `game_data` dump, a `test_runs/` bucket, `build/.cache`, a machine-specific doc) print
  `SKIP: <what is missing>` and exit 0 when the fixture is absent, so a clean clone's sweep is
  green-but-honest. Probes that compare against a frozen reference artifact (a v1.0.50 build tree, an
  IMM pak, a timestamped run bucket) are **manual**: they print `SKIP: manual probe ...` and exit 0
  unless `IMC_MANUAL_PROBES=1` is set. Never "fix" a red probe by deleting its assertion - give it a
  fixture-independent contract, a `SKIP` guard, or a manual gate.
- **When behaviour changes on purpose, the probe expectation changes in the same commit.** A probe
  that still asserts the retired contract (a bare-integer `imc week`, EXMOD rows in a payload-mode
  merge, a fake `0.1.x` release feed below the installed version) is a false alarm that hides the
  next real regression.
- Backend-specific probes live under `tests/ue4/` (the Rust wasm backend) and `tests/ue5/` (the
  embedded UAssetAPI bundle); the shared engine-gate/fingerprint/pak gates stay at `tests/`.
- UE4SS assets (components, bundles, extraction normalization, repack side carry, deploy + core
  auto-install, `--with-ue4ss` placement, write-path aliases, loader filter/extraction drop,
  copy-as-is/contiguous numbering/pure-UE4SS contributor, no-merge bundle children, mirror prune,
  skipped inner archives, layout matrix, readme notice) have unit gates
  (`tests/test_ue4ss_units.mjs`, 112 checks; `tests/test_ue4ss_core.mjs`, 194; `tests/test_setup_steps.mjs`,
  46; `tests/test_pack_container.mjs`, 213) and offline CLI e2e probes
  (`tests/probe_ue4ss_pack_e2e.mjs`, 267 checks S1-S12; `tests/probe_setup_ue4ss.mjs`, 101;
  `tests/probe_data_assets_survive.mjs`, 41) running under `temp/` with a sandbox repak and the real
  dump read-only; never the real game folder. Deploy e2e is `tests/probe_deploy.mjs` (78 checks);
  the deploy grammar unit gate `tests/test_deploy_command.mjs` is 18, the upload meter gate is
  `tests/test_deploy_upload_progress.mjs` (28). `tests/test_deploy_upload_transport.mjs` (83:
  rclone-first/duck/curl args, mapped cloud schemes `s3`/`b2`/`azure`/`smb`/`swift`/`gcs`/... and
  query-param passthrough, policy, retries, local WebDAV-server E2E, real rclone E2E incl.
  skip-equal and cached `rclone_dir` resolution) is **SLOW** - only run it when something changed
  fundamentally with upload (transport, retries, rclone/duck/curl args, credential redaction), not
  in routine sweeps. The rclone setup installer has
  `tests/test_setup_rclone.mjs` (94: core URL/cache helpers, info mode, `now` download/extract/
  verify/reuse/failure paths with a fake SetupHost) and is pinned in `probe_command_help`,
  `test_command_help`, `test_mcp_server`, `test_config_descriptions`, `test_autocomplete`, and
  `probe_command_golden --check`. Rules:
  [UE4SS assets](imc-ue4ss-assets.md).
- Archive backends (`config.archive_backend`, 0.2.233) have a unit/round-trip gate
  (`tests/test_archive_backend.mjs`, 56 checks: config grammar, native-first 7z + wasm fallback
  round trips, `Bun.Archive` zip round trips, AES/wrong-password/corrupt terminal failures,
  injected native ladders, unsupported-codec handling, backend + `durationMs` timing on
  extract/list/write/error reports);
  `tests/probe_zip_extract_e2e.mjs` pins the `extractZip()` wasm branch plus the native calls, and
  `tests/probe_pack_command_e2e.mjs` V14 uses `sevenzWasmAvailable()`. Rules:
  [archive backend](imc-archive-backend.md).
- Bare-start `DO_SETUP` flow: `tests/test_start_up.mjs` (65 checks: parser/gates, trigger extras +
  warnings, `run.json` read/write/retry, first-start/refresh host flows, `*_setup.zip` exclusion,
  CLI bare/`--help`/`setup` exit codes). Rules: [DO_SETUP start-up](imc-do-setup.md).
- Release packaging (`builder/build_bun.mjs --release`, `builder/release_zip.mjs`,
  `builder/release_assets.mjs`): `tests/test_release_zip.mjs` (45 checks: CRC vector, entry
  names/order, payload round-trip, CRC, compression method, Unix create-system 3 + modes
  0755/0644, traversal rejection, atomic replace, release/payload/setup-variant naming, default
  `DO_SETUP` content, normal ZIP without `DO_SETUP` vs setup ZIP with root marker);
  `tests/test_update_version.mjs` (88 checks, incl. `updatePayloadName()` vectors and the legacy
  dashed single-magic fallback) and `tests/probe_update_self.mjs` (101: plain `imc.exe` ZIP install
  plus legacy dashed payload); `tests/test_start_up.mjs` V9 excludes `*_setup.zip` (incl.
  `imc-windows-x64_setup.zip`) from self-update assets. Rules:
  [build and versioning](imc-build-and-versioning.md), [DO_SETUP start-up](imc-do-setup.md).
- Linux/Wine install discovery (`engine/game_discovery.ts`) has a unit gate
  `tests/test_linux_discovery.mjs` (65 checks: VDF/ACF parsers, Linux Steam roots + manifests,
  manifest-less fallback, Lutris native/Flatpak SQLite + YAML + YAML-only fallback, SteamCMD/server
  dirs, native/Flatpak Bottles incl. uppercase Wine paths, Heroic Epic/GOG/Nile/sideload libraries,
  `GamesConfig` prefixes/targetExe, standalone legendary, custom default install/prefix folders,
  UMU `~/Games/umu/<GAMEID>` + `~/Games/<store>` prefixes, mixed-case drive paths, corrupt JSON,
  dedupe, empty-home/no-install, client-before-server precedence) and an offline CLI e2e
  `tests/probe_linux_discovery_e2e.mjs` (13 checks: sandbox `imc config` with a Lutris client +
  Steam/Bottles/Heroic GOG servers + Heroic Epic client + UMU prefix client fixture home,
  `process.platform` patched to `linux` via `--preload`; Lutris client wins, then Heroic Epic client
  after Lutris is removed, then UMU prefix client after Heroic is removed). Rules:
  [config store](imc-config-store.md#discovery).
- Spawning probes use `process.execPath` (== `bun`), never a literal runtime name.
- The AI help session has a unit gate (`tests/test_command_help.mjs`), the `harnesses` launcher
  unit gate (`tests/test_harness_cmd.mjs`: tokenizer, placeholders, `cmd`-array/`&&` chains) and an
  offline e2e gate (`tests/probe_command_help.mjs`) - contract on
  [help session](imc-help-session.md). The e2e `--config` overlay must override **every** seeded
  `harnesses` name with a missing command: the overlay's array is key-merged by `name`, so one fake
  entry does not remove the installed opencode entries. The seeded names are derived from
  `package.json` `config.harnesses`, so a new default harness is covered automatically.
  `probe_command_json_v0109.mjs` also covers `help --json` / `help --no-wait`. The internal OpenCode
  installer has its own offline gates: `tests/test_opencode_setup.mjs` (pinned asset map/config),
  `tests/test_setup_opencode.mjs` (info vs `now` flow with a fake SetupHost: external + local
  install listed once each with the used one marked - internal wins - and the full block hidden +
  new `Then set it up:` steps; `stdin: 'ignore'`) and
  `tests/probe_opencode_cli_e2e.mjs` (internal `opencode_dir` binary wins over desktop; sandboxed
  `opencode_dir` in the overlay so a host install never leaks in; external-only / both / local-only
  status + short steps). `setup rclone [now]` has its own offline gates: `tests/test_setup_rclone.mjs`
  (core helpers, info never downloads, `now` download/extract/move/verify, cached reuse, failures).
- **Offline sandbox probes pin the repo source.** A probe that fabricates caches writes a sandbox
  `config.json` with `app_temp_dir` plus
  `registries: [{type:'rj', url:'', name:'Project Daedalus Mods Database'}]` (empty url = no network;
  `rj` serves its cached raw document) and every `repos_cache.json` ref carries `registries: ['rj']`.
  Add `{type:'lrf', url:'./registry.json', name:'Local Registry File'}` when the probe needs the local
  registry. A store `registries` array REPLACES the package defaults wholesale, so no live
  gist/cfr/nmr row leaks in. `getMergedRepos()` rejects a fresh cache whose provenance names an
  unknown/removed entry and silently rebuilds from the live entries (network + real rows). Reference
  fixture: `tests/probe_repo_registries.mjs`.
- `probe_command_golden` is a **same-checkout** check: the captured bytes embed the app root
  (`Store in use`, default output dirs, the `-c` overlay path) and the config store's
  `downloads`/`extracted` paths. Pin it with `--golden` in the canonical checkout (`app/` under the
  repo parent, where `temp/` and `downloads/` live), never from a linked worktree or another
  machine - a worktree pin false-fails 13/26 vectors here. After a pin, run `--check` in the same
  checkout and commit `tests/golden/probe_command_golden.json` (the only artifact a clone needs).
  The capture, the generated `-c` overlays and the fabricated data-cache sandbox live under
  `temp/`, which is gitignored - never commit them.

## Exit codes

| code | meaning |
| --- | --- |
| `0` | all requested names/steps succeeded (including by-design degraded states) |
| `1` | every requested name failed; usage errors; uncaught errors; failed `unpack` |
| `2` | partial batch (some names succeeded, some failed) |
| `3` | setup or pack failure — "never deploy after a failed pack"; also the merge order-clash exit |

**Expected errors print message-only** (`class ExpectedError`): the top-level `main().catch` prints
`e.message` ONLY on stderr for them, while unexpected errors keep the full `Main error:` report with a
stack. The class covers user-input validation: `Unknown flag: <arg>`, `--config` errors, the discovery
fallback, `--editid`/`--out`/`--unpacker`/`--week` validation, and the cross-flag guards.

The same contract applies at **bootstrap**: `discoverConfig()` runs at module scope, so `createCfg()`
prints `e.message` only and exits 1 for `ExpectedError`, and rethrows anything else.

`mods search` misses print to stderr but intentionally keep **exit 0**.

Bare `imc mods update` is also informational and **always exits 0**; scripts must read
`summary.updates` from `--json`, not the exit code. `mods update all` uses the normal `0/1/2`
batch codes.

## Automation contract (0.1.109)

- **Exit code is the control-flow signal.** Warnings, conflicts and expected user errors also go
  to stderr, so a non-empty stderr is not a failure signal.
- **Every command accepts `--json`**, and `--json` is never silently ignored. stdout stays
  machine-only: progress, warnings and errors go to stderr.
- **Streamed layout** ([json layout](imc-json-layout.md), 0.2.219): every multi-item command
  (`mods download/extract/update <names>`, bare `mods update`, `mods update all`, `deploy`,
  `convert`/`convert --verify`, `pack`/`repack`, every `setup <target>` incl. `setup all`, `mods`
  list/search and local `mods download`/`mods extract` listings) prints **one valid JSON
  document** on stdout: opening `{"mods": [` / `{"deployed": [` / `{"targets": [` / `{"steps": [`,
  one compact row per finished item (`{ok, error, name, ...payload}` with the error triplet
  `[kind, "SOME_MSG_KEY", "msg"]` for actions; compare records or informational rows for
  listings; pack/repack object rows `{ok, error, name, dir, originInput, sourcePakPath?}`;
  `setup` step rows carrying `details[]`, the human lines logged while the step ran), a line
  containing only `,` between rows,
  optional top-level extras (e.g. ISO `checkedAt`), then closing `"ok": <bool>, "error":
  <null|triplet>, "summary":` followed by the compact summary object alone on its own line.
  Every list summary carries `total` (the number of rows/targets/steps/operands).
  Summary `error` is `["abort", key, msg]` only where the non-`--json` path aborts/exits on an
  operation error and `null` otherwise, including `ok:false` from per-item failures. The summary
  never repeats the item list or messages, and its standalone line is independently parseable
  JSON.
- **Single-document summary commands**: `repos` (compact), `mods meta` (list/write), `mods
  pin`/`unpin` and `unpack` emit one pretty document with nested `summary` (`repos`/`mods meta`/
  `mods pin` add no `ok`/`error`; `unpack` and convert early aborts keep `ok`/`error`).
  `config`, `week`, `status`, `data`, `game updates` and `update` keep their own whole-document
  shapes; `help --json` drops constant fields and `help --prompts --json` keeps
  `{schemaVersion, sources, prompts}`.
- **Setup summary extras**: `engine` only on `setup all`; rich target fields stay in the nested
  summary (`repak --check` `check/installed/pinned/matches`; direct `ue4ss` status,
  install/uninstall or failure `action`/`code`; `--pin`/`--unpin` add `pin`/`pinned`). Human
  progress/warnings stay on stderr and
  warnings only reach `summary.warnings`.
- **Pack/repack `--json`** streams `mods` (object rows `{ok, error, name, dir, originInput,
  sourcePakPath?}` in merge order) with closing `ok`/`error` and
  a nested summary (`{pak, deployed, week, engine, modpack?, total, warnings}` for repack;
  container fields plus `total` for `pack`); a failure closes the open stream with
  `["abort","PACK_FAILED",msg]` and failure summary metadata, exit `3`.
- **`imc config --json`** carries the effective config plus two resolved runtime keys, top-level:
  `gameMods` (deploy folder) and `permissiblePath` (Config-Location base). The other directories stay
  relative config values, so scripts resolve that ladder once (the `AUTOMATION.README.md` helpers do).
  `--descriptions` / `--initial` switch to a description map / bundled package.json defaults.
  A search term (`imc config "<term>" --json`) filters keys/displayed values only; no match prints
  `{}` + stderr hint (exit 0). `imc config set <key> <json> --json` returns
  `{action:"set", key, value, changed}` (stored explicitly, even equal to the default) and
  `imc config reset <key> --json` returns
  `{action:"reset", key, value, alreadyDefault, changed}` (secret values masked; errors use the
  normal `ok:false` abort document, exit 1).
- **`imc status --json`** is the offline "needs repack / needs deploy" verdict; it never fetches.
- **TTY progress** is a throttled stderr activity display (never stdout), shown only on an
  interactive console: stdin, stdout and stderr all real non-dumb terminals (`isInteractiveTTY` on
  stderr, `TERM=dumb` off) and `--json` off. Piped/redirected streams, non-TTY stdin or `--json`
  never get it; `--no-progress` / `IMC_NO_PROGRESS=1` disable it. JSON is unaffected.
- Runnable PowerShell/Bash recipes live in `app/AUTOMATION.README.md`; per-command examples are in
  `app/EXAMPLES.README.md`; the flag/value reference is `app/COMMANDS.README.md`; the completed
  command-output design record is [the command backlog](imc-command-backlog.md).

## Output-stream convention

- human results → `console.log` (stdout)
- negative outcomes, degraded states, conflicts → `console.error` (stderr)
- under `--json`, ALL human lines (including `console.log` progress) are routed to stderr, so
  stdout stays a pure JSON document/stream.

**Live progress is INTERACTIVE-ONLY**: the activity display is throttled and written to **stderr**
only when the run is a real interactive console - stdin, stdout and stderr all TTYs, `TERM` not
`dumb`, and `--json` off (`progressAllowed()` in `core/cli_output.ts`, shared by
`liveDownloadProgress`/`progressTick`/`progressNote`); each block update is ONE stderr write that
moves the cursor back to the block's first row and overwrites in place (no erase-first blank frame),
and it is erased only right before real stderr output (never after a step finishes). Streaming downloads
(and the `setup` installers, `imc update` and `setup wiki`) show a two-row pip/uv-style block
through `liveDownloadProgress(what)` in `app/core/cli_output.ts`:

```text
Downloading "<name>" (140.0 MB)
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ 12.0/140.0 MB  3.0 MB/s  0:00:04
```

The first row starts as `Downloading <what>` before any byte arrives; once known it adds
` (<total> MB)`. The bar is 30 cells (`━` filled, `─` unfilled) and colored only through
`isColorEnabled({stream: process.stderr})` (green fill, dim track, `NO_COLOR`/`FORCE_COLOR`
honored); without color it is plain glyphs. The byte count shows `written/total MB` (or
`written MB` when the total is unknown), speed `MB/s` and elapsed `h:mm:ss`; updates are
throttled to 250 ms. The block is erased with cursor-up + erase-line (a single-row activity line
is blanked the same way) so no scrollback residue remains; `progressDone()` leaves the block and
adds a newline. Callers: repo mod downloads, the `setup` tool installers (`opencode now`,
`rclone now`, `7zip`, `repak`, `unrealpak`, `ue4ss now`/`--force`), `imc update` self-update downloads and
`setup wiki`. Non-interactive runs (non-TTY stdin/stdout/stderr, `TERM=dumb`) and `--json` never
get it (stdout or stderr). `--no-progress` / `IMC_NO_PROGRESS=1` opt out.

## Logging

Test runners live in `app/tests` (`test_*.mjs` / `probe_*.mjs` / `run_*.mjs`). Logs go to
`temp/*.sx*.log` and **must end with `# exit=<n>`**; failures are logged as `[ERROR]` and appended to
`temp/.ERROR.log`.

### Structured pack/merge log (0.2.190)

`imc pack`/repack output goes through `app/core/pack_log.ts` (set the run's mod count once with
`setPackLogModTotal(n)`):

- Mod lines are `[Mod  x/N] [ACTION] text`, right-padded to the widest mod number in `N`
  (`[Mod  1/30]`, `[Mod 12/30]`; no total = `[Mod 7]`).
- Mod continuation lines print only indentation spaces plus `[ACTION] text`, indented to the tag
  width (`12` cols for 30 mods, `10` for 4, `14` for 100; default `12`).
- Pack lines are `[Pack] [ACTION] text`; pack continuation lines are `7` spaces + `[ACTION] text`.
- The plain-text layout is ALWAYS the same. ANSI colors come from the ONE `isColorEnabled()` gate
  (`NO_COLOR` wins, `FORCE_COLOR` overrides, interactive stdout only, `TERM=dumb` off) and are never
  emitted under `--json` (`JSON_MODE`); stripping SGR codes reproduces the plain line exactly.
- Known action keywords use the preview palette (`PROCESS`, `SCRIPT`, `PATCH`, `PAYLOAD`, `DATA`,
  `TABLE`, `CONFLICT`, `WRITE`, `MERGE`, `PAK`, `DEPLOY`, `RECIPE`, `EXMOD`, `GATE`, `INFO`, `MODS`,
  `STAGE`, `ASSET`, `PATCHMODE`, `RECOVER`, `WARN`, `ERROR`, `SKIP`, `CHECK`, `NOTE`); unknown keywords
  stay plain. `plBold()`/`plDim()` tint names/authors/paths only when color is on.
- `logMod`/`logModInfo`/`logPack`/`logPackInfo` take a per-line stream (`log`/`error`/`warn`); under
  `--json` warnings are collected from stderr.

Unit gate: `tests/test_pack_log.mjs` (101 checks: gate precedence, padding/indents, palette,
colored/plain strip parity, bold/dim, streams, JSON-mode plain). Pack-flow regression probes pin
the structured tags on stdout/stderr.

### Human output markers (0.3.246, warnings/info 0.3.247)

The approved action commands (repack/merge, `pack`, `deploy`, named `mods extract`/`download`/
`update`, `convert`/`--verify`, `setup <target>`/`all`) prefix every non-empty human output line
with one leading marker through `app/core/cmd_log.ts`: `[Tag]` or composite `[Tag] [Sub]`
(`[Convert] [Verify]`, `[Setup] [<subcommand>]` incl. `[Setup] [all]`, and per-item
`[Download] [Mod  i/N]` / `[Update] [Mod  i/N]` via `name_batch.ts` `itemScope` /
`mods_update.ts` per-candidate scope). `withCmdScope(scope, fn)` patches
console log/info/warn/error for the command duration, maps the historical `Deploy:`/
`convert ...:`/`Setup ...:` prefixes to the active scope, and leaves `--json` untouched. Error
lines written to stderr carry `[Tag] [ERROR] rest` or `[Tag] [Sub] [ERROR] rest` with `[ERROR]`
and the message in bold bright red (`cmdErrorLine`/`cmdErrorFormat`); warning lines
(`console.warn` or a `Warning:`/`WARNING:` line on the error stream) carry `[Tag] [WARNING] rest`
in bold yellow with the redundant prefix dropped (`cmdWarningLine`/`cmdWarningFormat`; Pack scope
keeps `[Pack] [WARN]`); top-level errors use the recorded root scope (`lastCmdScope`). Setup
info-only blocks (hints/instruction/status texts) print through `logInfoLines`: message text bold
cyan, `ℹ️` after the tags on the first non-empty line, raw legacy lines unchanged outside a
command scope or under `--json`. Colors are gated per stream (stdout for logs, stderr for
warnings/errors). The live download progress block is written directly to stderr (outside the
console patch), so its transient rows stay unprefixed and are cleared (`progressClear`) before
the buffered `[Tag] [Mod  i/N]` lines flush. Grammar, palette, eligible list and probes:
[output markers](imc-output-markers.md). Unit gate: `tests/test_cmd_log.mjs` (172 checks); the
color-preserved before/after captures live in `COMPARE.md` at the repo root.

`runCapture` in `tests/test_workflow/lib.mjs` supports `tee`/`teePrefix`: stdout/stderr are written to
the console in real time (with a step prefix) while still being captured for the step log.

## Download hardening

`downloadFile` fails BEFORE saving on any non-2xx. Redirects are capped at 5 hops; a request aborts
after 30 s of socket inactivity. `downloadFile` streams to disk (no RAM buffering) and renames only
after HTTP 200 + complete body.

`normalizeGithubRawUrl` rewrites GitHub file-view URLs to raw form **at request time only** — repos.json,
gist lists, caches, `imc repos` echo and sidecar URLs stay byte-verbatim. It handles `/blob/` and legacy
`/raw/`, strips a stray `/raw/` segment on the raw host, and collapses `raw.raw.githubusercontent.com`.
`/releases/download/` and non-GitHub URLs are untouched.

`verifyArchiveFile` gates every extraction:

| kind | check |
| --- | --- |
| `.pak` | structured check via the backend's info/list exit — a pak's backing store STARTS WITH zero bytes (the index is in the file tail), so never check offset 0 for a magic |
| zip-shaped (`.exmodz` / `.zip` / `.patch.zip` / `.bundle.zip` / `.MODPAKZ`) | `PK` signature at offset 0 |
| 7z-shaped (`.7z` / `.patch.7z` / `.MODPACKZ` / `.MODPAK7z`) | 7z signature `37 7A BC AF 27 1C` at offset 0 |
| legacy zip `.MODPACKZ` | either signature accepted (dual-format slot) and read as zip by magic sniffing (same repack + deploy route as 7z); new `.MODPACKZ` is 7z |

Failure → `File verification failed: <path> - <reason>` on stderr, no unpacking. Sidecars are
deliberately not signature-checked.

## Spec doc

`EXMOD_SPECS_MD` embedded in `main.ts` is the source of truth; `setup specs` exports it verbatim to
`<app artifact dir>/exmod-specs.md`. Keep them in sync only via the app's own embed/export steps —
never hand-edit either, and never write into `app/`.

## Environment pitfalls

- **PowerShell**: never `head`/`tail`/`wc`; `Select-Object -First N` in a pipeline may kill the node
  process early (useful anti-hang trick); PowerShell JSON mangles backslashes — always use node helpers
  for `package.json`.
- **PTY**: use `tools.pty_spawn/pty_read/pty_write`; non-TTY `--edit` pauses are released by writing
  `continue.<id>`/`cancel.<id>` (ESC ⇒ exit 1 `Edit cancelled.` = expected).
- **Comparison helper pattern**: `repak list/unpack` both paks, SHA-256 per file, `JSON.parse`-compare
  tables (formatting-independent), then per-`Name` row diff for real deltas.
- Helpers live in `%TEMP%\opencode\` (the harness temp dir; e.g. `colcheck.cjs`, a usage-column
  checker that expects a literal ` # ` in source).

## Source

app-agents-md-2026-12-02 — section
`## Testing / environment cheat sheet`.
