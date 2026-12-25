---
type: entity
area: help
updated: 2026-12-19
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-19-json-layout-spec, 2026-12-19-json-layout-spec-extension]
as-of: 0.2.236
---

# AI help session internals

Engineering record for [`imc help` / `imc ai`](imc-help-session.md): prompt-data/JSON shape,
implementation map, tests, decisions and open follow-ups.

## Machine-readable output

`prompt_data.json` carries `kind:"help"`, `imc {invocation, version, sourceRun}`, `docs` (aggregate
`local`/`url`/`mixed` + per-doc source/path/url for all five docs, including `wiki`), `week {live,
target, date, targetFriday}`, every resolved path (game content/mods, config store/dir, app temp,
downloads, extracted, edits, pak output, game data/cache, EXMOD spec, game assets), `pakTools`
(`preferred`, `pakTool`, `repak`, `unrealpak`), `question` (joined operand or `null`), `logs`
(`detected`, `note`, `files[]` with `kind`, `origin`, `installRoot`, `appid`, `path`, `exists`,
`size`, `modified`, `backups[]`) and `harnesses[]`, plus the shared session fields (`editId`,
`editIdEnforced`, `createdAt`, `promptFile`, `controlFiles`).

`imc help --json` emits one final document with the same core fields (`imc`, `docs`, `week`,
`paths`, `pakTools`, `question`, `logs`, `harnesses`) plus `editId`, `promptFile`,
`promptDataFile` - no `ok`, `kind`, `command`, `mode` or `waited` (`kind:"help"` stays only in
`prompt_data.json`). It does **not** inline the
prompt text (read `promptFile`); a failure emits `{ok:false, error}` through the normal handler.

`imc help --prompts --json` emits a different document: `{schemaVersion, sources,
prompts:[{key, what, placeholders, text}]}` (no `ok`/`command`/`mode`). `sources[0]` is
`"<packaged prompts.json>"` and each merged user file follows in order. The human form prints the
same catalog compactly (first line + character count).

## Implementation map

| file | role |
| --- | --- |
| `app/commands/help.ts` | `HELP_DOC_URLS`/`HELP_DOC_FILES` (five docs incl. wiki, `wiki: WIKI_INDEX_URL`), `resolveHelpDocs({ wikiDir })` (checks `wikiDir` first for the `wiki` key only, then app/script/package dirs, then URL), `resolveIcarusLogs()`, `buildHelpPrompt()`, `buildHelpPromptData()`, `openCodeInstructionLines()`, `openCodeStatusLines()`, `OpenCodeInfo` (availability/local + versions), `noAiInstructionLines()`, `runNoAiSetup()`, `setupOpencodeStepEnabled()`; renders `help.question`/`help.logs`/`help.diagnose`/`help.debug` and injects `{{questionBlock}}`/`{{logsBlock}}`/`{{diagnoseBlock}}`/`{{debugBlock}}`/`{{depotBlock}}` (the START block tells the AI to use its question tool for the (a)-(d) choice); no installer, no child process |
| `app/core/wiki_setup.ts` | `WIKI_REPO`/`WIKI_BRANCH`/`WIKI_TREE_API_URL`/`WIKI_RAW_BASE`/`WIKI_INDEX_URL`, `wikiDirFor()` (`<app_temp_dir>/wiki`), `isSafeWikiRelPath()`, `parseWikiTree()` (rejects truncated tree/unsafe paths/missing `index.md`), `wikiRawUrl()`, `wikiLocalPath()`; pure |
| `app/commands/setup_wiki.ts` | `WIKI_DOWNLOAD_HINT`, `runSetupWiki()`: `setup wiki [--force]` tree listing + raw downloads into `<app_temp_dir>/wiki` (staging `wiki.staging-<pid>` + atomic rename via `wiki.old-<pid>`, existing copy kept on failure), reuse existing `index.md` unless `--force`, exit `3` on failure; `setup all` prints the info-only hint and never touches the network |
| `app/core/rclone_setup.ts` | pinned `RCLONE_VERSION` (`v1.76.1`) + OS/arch asset map (`windows/linux/osx` amd64/arm64/386; `linux-arm`, `darwin-ia32` null), `rcloneAssetNameForVersion()`/`rcloneAssetNameFor()`/`rcloneUrlForVersion()`/`rcloneUrlFor()`, `rcloneExeName()`/`rcloneCachedBinary()` (`<rclone_dir>/rclone(.exe)`), `existingCachedRclone()` + `resolveRclonePath(onPath, cachedDir, platform)` (PATH first, cached fallback), `rcloneVersionFromOutput()`/`rcloneVersionsMatch()`, `findRcloneBinaryIn()` (direct or walk depth <= 4); pure |
| `app/commands/setup_rclone.ts` | `runSetupRclone()`: info-only report (PATH-or-cached detection + why/install instructions via `setup_toolinfo.ts`) vs `setup rclone now` install (`installRclone`: reuse cached binary when `rclone version` matches the pin, else download pinned zip into `<app_temp>/rclone-<platform>-<arch>-<asset>` with `liveDownloadProgress`, extract to `<archive>.extract`, find + move the binary into `rclone_dir` (rename with copy fallback), clean temp dirs, verify `rclone version`; exit `3` on failure); `detectRclone(host)` |
| `app/commands/setup_toolinfo.ts` | shared info-mode renderer for `setup rclone` and `setup duckcli` (`SetupToolInfo` with optional `detect` callback; never downloads) |
| `app/core/opencode_setup.ts` | pinned `OPENCODE_VERSION` (`v2.5.1`) + OS/arch asset map/URLs, `opencodeUrlForVersion()`, latest-release resolver (`OPENCODE_LATEST_API_URL`, `opencodeReleaseFromJson()`, `fetchLatestOpencodeRelease()`), `opencodeVersionsMatch()`, internal binary/config paths (`opencode_dir`), `opencodeInternalConfigDoc()` (DeepSeek model, update disabled, read-deny permissions), check args/prompt (`opencodeCheckArgs()`: `run --standalone <prompt>`, no `--model`), config-check args (`opencodeConfigCheckArgs()`: `debug config --standalone`) + `opencodeConfigLoadedFrom()` (config document path + DeepSeek model in the JSON), forced-standalone launch helper (`ensureInternalOpencodeStandalone()`/`hasOpencodeStandaloneOrServerFlag()`: prepends `--standalone` to the internal binary unless the argv already has `--standalone` or `--server`, leaves other binaries untouched), internal config/version helpers |
| `app/commands/setup_opencode.ts` | `runSetupOpencode()`: info-only mode (availability/local state + `-v` versions via `collectOpencodeInfo()`) vs `now` install (download, extract, write `config/opencode.jsonc`, `-v` verify, config-discovery proof `debug config --standalone` names the internal config doc + DeepSeek model, then headless functional check `run --standalone <prompt>` with no `--model` and `stdin: 'ignore'`, reuse existing binary, `--force` re-download; `--latest` resolves the newest stable release and reuses only a version-matched binary), exit `3` on failure (config-check mismatch fails before the functional run) |
| `app/main.ts` | `CliArgs.helpSession`/`helpQuestion`/`noWait`/`promptsCatalog`/`setupOpencodeNow`/`setupOpencodeLatest`, parse + narrow grammar, `MAIN_COMMANDS` entry, `commandPath()`/`installedHarnessAgents()`, `opencodeExternalCliPath()` (`resolveOpencodeCli({ internalDir: null })` for the info view), `opencode_dir` resolution (`opencodeDirFromConfig`), `opencodeLatestRelease()` (GitHub `/releases/latest` via `httpsGet`), `launchHarnessTool()` forcing `--standalone` on the internal binary via `ensureInternalOpencodeStandalone()` (direct spawn + PowerShell fallback) and injecting `OPENCODE_CONFIG_DIR=<opencode_dir>/config` into the launch env; `SETUP_HOST.wikiDir` = `wikiDirFor(appTemp)`, `SETUP_HOST.httpGetText`, `forceSetupTargets` includes `wiki`; the help builders + `runPromptCatalog()`/`runHelpSessionCommand()` live in `commands/help.ts` (passing `wikiDirFor(host.appTemp)`), `icarusLogInstalls()`/`appManifestInstallRoot()`/`installRootFromContent()` in `engine/steamcmd.ts` |
| `app/commands/usage.ts` | `showUsage(exitCode, host, query?)` — the `imc --help` rows and info blocks; with `query` calls `filterHelpLines()`, unknown topic exits `1` (`USAGE_INVALID` JSON error with `--json`) |
| `app/core/help_filter.ts` | pure `filterHelpLines(lines, query, binName)`: extracts matching `Usage:` entries (leading literal words prefix; `repack` = bare `<mod>`) or `Options:`/`Filters` flag blocks, keeping continuation lines; no fs/process |
| `app/core/edit_session.ts` / `prompts.json` | one optional `waitVerb` for the help wait line; packaged `help.*` templates; `promptInfo()` / `promptKeys()` for the catalog; root `info` map (schema 2) |
| `app/platform/mcp_server.ts` | `imc_ai_help_session` `question` (bare operand, refused with `prompts`) and `prompts:true` → `--prompts` (no `--no-wait`); `imc://docs/wiki` resource |

`commands/help.ts` imports node builtins and `core/edit_session.ts` helpers only — never `main.ts`.

## Test inventory

- `tests/test_command_help.mjs` — unit: prompt sections/paths, `resolveHelpDocs` local/url/mixed
  (five docs), the data document, `help.debug`/`depotBlock` injection, `help.question`/`help.logs`/
  `help.diagnose` injection, `resolveIcarusLogs` (dedupe, backups newest-first, note), the
  prompt-info catalog, no-AI copy and menu choices, install-now sentence + latest hint +
  availability/local/version lines, the START question-tool instruction with the four (a)-(d)
  options, `wikiDir` precedence/fallback/raw-URL resolution (`H2e`-`H2g`) (340 checks).
- `tests/test_setup_wiki.mjs` — unit: `core/wiki_setup.ts` URL/tree/safe-path helpers, fresh
  download layout + raw URLs, reuse, `--force` refresh, tree HTTP error/truncated tree, file
  download failure keeps the old wiki and removes staging, info-only `setup all` present/missing
  (47 checks).
- `tests/test_prompts.mjs` — unit: schema 2, every template has an `info` entry whose placeholders
  match the `{{...}}` names, catalog helpers, user-override deep merge (168 checks).
- `tests/probe_command_help.mjs` — offline e2e: wait/continue/cancel, alias, `--no-wait`, `--json`,
  question operand (prompt + JSON), log sections, reused prompt, rejected flags/operands (`-`,
  `--modlist`, question+`--prompts`), invalid id, non-TTY no-AI, setup opencode (human + `--json`),
  setup all without OpenCode, `--latest` rejected unless `setup opencode now`, usage rows incl.
  `setup opencode [now] [--force] [--latest]` and `setup wiki [--force] [--json]`, `--force`
  mentions `setup wiki`, the START question-tool instruction, `--prompts` (human + JSON + flag
  rejections) (119 checks).
- `tests/test_setup_rclone.mjs` — unit: `core/rclone_setup.ts` + `commands/setup_rclone.ts` with a fake SetupHost (asset map/URLs, cached binary path, version parsing/matching, binary find, PATH-first `resolveRclonePath`; info mode never downloads, PATH/cached/both detection, `setup all` status vs full block; `now` download -> extract -> move -> verify, cached reuse, stale/unusable re-download, download/extract/missing-binary/bad-version/version-mismatch failures, `setup all` context with `now` stays info-only) (94 checks).
- `tests/test_opencode_setup.mjs` — unit: pinned asset map/URLs, latest-release resolver
  (`opencodeReleaseFromJson`/`fetchLatestOpencodeRelease`), version-tag matching, internal paths,
  preconfigured config doc, functional-check args (no explicit `--model`), config-check args +
  `opencodeConfigLoadedFrom()`, forced `--standalone` launch helper for the internal binary,
  discovery helpers (71 checks);
  `tests/test_setup_opencode.mjs` — unit: info state/versions vs `now` install flow with a fake
  SetupHost, `now --latest` resolve/update/reuse/lookup-failure, reuse/`--force`/unsupported
  platform/JSON, config-discovery check (`debug config --standalone` JSON names the internal config
  document + DeepSeek model; failure/mismatch aborts before the functional run), headless functional
  check `run --standalone <prompt>` with `stdin: 'ignore'` (84 checks).
- `tests/test_harness_cmd.mjs` - unit: `app/core/harness_cmd.ts` (`config.harnesses` templates:
  quote-aware tokenizer, `{prompt}`/`{prompt_file}` substitution, `cmd` string array = command list
  chained with `&&`, prompt-appended-last on the last command, shipped package.json defaults
  including the kimi 2-command chain) (56 checks).
- `tests/test_mcp_server.mjs` — typed argv (incl. `question` and `prompts:true` → `--prompts`),
  `imc_run` never adding `--no-wait` to a catalog call, `imc://docs/wiki`, `imc_setup`
  `now`/`latest`/`wiki` + wiki `--force` typed argv/schema, setup target enum includes `wiki`
  (147 checks).
- `tests/probe_command_json_v0109.mjs` — `help --json` / `help --no-wait` (30 checks);
  `probe_command_golden.mjs` pins the `--help` bytes (re-pin after a usage change).
- The e2e `--config` overlay must override **every** seeded `harnesses` name; the array is
  key-merged by `name`, so one fake entry does not remove the installed OpenCode entries. The probe
  derives the seeded names from `package.json` `config.harnesses`, so a new default is covered
  automatically. Chain launch lives in the shared `launchHarnessTool` (see
  [pack flow](imc-pack-flow.md#--edit-e-ai-launch)).

## Decisions

- **D1–D2** — `help`/`ai` are one session; they never pack a mod of that name; reuse
  `edit_session.ts` with the same prompt/pause/signal semantics as `--edit`.
- **D3–D4** — `--no-wait` writes and exits; `--json` implies it; unrelated flags are rejected.
  `--editid` is valid without `--edit` and is the session-control flag.
- **D5–D6** — templates stay packaged + user-overridable; the AI's `workDir` is `process.cwd()`
  with every absolute path embedded.
- **D7–D8** — the no-AI flow is instruction-only (`1`/`2`/`3`) and installs nothing; detection and
  launch reuse the existing agent helpers (no second path). Since 0.2.195 the only installer is the
  explicit `setup opencode now` command.
- **D9–D11** — exit codes as in the contract; session files stay in `edits_dir`; terminology is
  CLI help vs AI help session.
- **D12–D15** — `commands/help.ts` holds the builders, `main.ts` wires CLI/pause/setup; v1 keeps the
  game-content prerequisite; docs are local-first/URL-fallback, FAQ first, never inlined;
  `setup opencode` is info-only by default (`setup all` ends with the `duckcli` then `opencode`
  reports: status when installed, instructions otherwise); the explicit `setup opencode now`
  installer is D21.
- **D16** — prompts stay plain strings; a root `info` map (keyed by the same dotted path) documents
  each one (`what` + `placeholders`). Placeholders are extracted from the templates, so the catalog
  cannot drift; `schema_version` is 2.
- **D17** — the catalog is a read-only surface (`imc help --prompts [--json]`), not a session: no
  prompt files, no pause, no AI; `--no-wait`/`--editid` are rejected with it.
- **D18** — the wiki is the fifth help doc (`wiki/index.md` local, now with the downloaded
  `<app_temp_dir>/wiki/index.md` checked first, then the existing local dirs, then the raw GitHub
  `refs/heads/main/wiki/index.md` URL fallback); the
  DEBUGGING section is a separate `help.debug` template rendered before injection because
  `renderTemplate` is single-pass.
- **D19** — the optional help question is every bare operand after the keyword, joined with spaces
  (`-`/`--modlist` keep their repack meaning and stay rejected); it is injected as its own
  `help.question` block and a `USER QUESTION` wins over the START menu. It is refused with
  `--prompts` (no session) and carried as `question` in the JSON/prompt data.
- **D20** — `Icarus.log` locations are resolved data, not prompt guesses: `resolveIcarusLogs()` is
  pure/injectable, install roots come from the configured content root plus each client/server
  appmanifest and configured Steam libraries, the UE per-user default is added (deduped), and the
  prompt asks for the exact path when nothing exists. `imc` never reads the log body.
- **D21** — `setup opencode` stays info-only by default and `setup all` never installs OpenCode;
  the explicit `setup opencode now [--force]` installs a pinned internal OpenCode release into
  `opencode_dir` with a DeepSeek `config/opencode.jsonc` and a headless functional check. The
  internal binary is the first `<fix:opencode>` resolution rung and gets `OPENCODE_CONFIG_DIR` on
  launch; `now` install logs a real setup verdict (exit `3` on failure), unlike the info-only mode.
  Since 0.2.199 that launch forces `--standalone` (unless the template already has `--standalone` or
  `--server`) and `OPENCODE_CONFIG_DIR` is only honored by the private server — the launcher must
  never depend on the shared background service or a global config. `now` proves the local config
  is actually discovered (`debug config --standalone` JSON names the internal config document with
  model `opencode/deepseek-v4.1-flash-free`) before the functional check `run --standalone <prompt>`
  runs with no `--model` override (D23).
- **D22** — `setup opencode` info reports versions and both installs: each is listed once, the
  external CLI (path + `-v` version, resolved without the internal rung) and the local internal
  install in `opencode_dir` (path + `-v` version); the one `imc` uses (internal wins) carries
  ` - in use.`, never printing the same path twice. With either install present the full
  `OpenCode (free AI harness):` block is hidden and only the status + `Then set it up:` steps print
  (1. choose a free model with `/models`; 2. select your own provider with `/connect`; 3. use it
  with IMC via `imc help` and `e`). With neither, the full instructions (incl. `to install now
  locally, use imc setup opencode now`) print.
  `--latest` is only valid with `setup opencode now`: it resolves the latest stable GitHub release
  (`/repos/anomalyco/opencode/releases/latest`, same OS/arch asset map), reuses an installed
  binary only when its version matches the latest tag (otherwise updates), fails exit `3` without
  downloading when the lookup fails; MCP `imc_setup` exposes `latest` under the same `opencode` +
  `now: true` guard (pushed before `--force`).
- **D23** — the internal OpenCode config stays local to IMC (`opencode_dir/config`) and the launch
  forces `--standalone` (helper `ensureInternalOpencodeStandalone`, direct spawn and PowerShell
  fallback) plus `OPENCODE_CONFIG_DIR=<opencode_dir>/config`, so OpenCode's shared background service
  never applies its global config to IMC's internal instance; global config discovery is never
  required or modified. `setup opencode now` checks config discovery (`opencodeConfigCheckArgs` =
  `debug config --standalone`) with `opencodeConfigLoadedFrom()` (config document path +
  `opencode/deepseek-v4.1-flash-free`, JSON/mismatch fails exit `3` before the functional run) and
  `opencodeCheckArgs()` (`run --standalone <prompt>`, no `--model`). The help prompt's `=== START ===`
  block tells the AI to use its question tool (not plain text) for the (a)-(d) walk-through
  (analyze/fix, create/release, find the right command, debug with `--edit`) and wait for the
  answer; a `USER QUESTION` still wins.
- **D24** — `imc setup wiki [--force]` downloads the repo `wiki/` tree from GitHub into
  `<app_temp_dir>/wiki` (hardcoded like `repakDir()`, no config key): recursive tree API listing
  (truncated tree, unsafe relative paths, missing `index.md` rejected), raw downloads stripping the
  `wiki/` prefix, installed via `wiki.staging-<pid>` then `wiki.old-<pid>` backup rename so a
  failure leaves the existing wiki untouched; direct reuse unless `--force`; failures exit `3`.
  Appended near the end of `SETUP_STEPS` (only `nxm-handler` follows); inside `setup all` it is
  info-only (`imc setup wiki [--force]` hint, never network, returns true). `--force` targets now `data`, `all`, `repak`, `wiki`, plus
  `setup opencode now`. `setup wiki` is the third `setup` MCP enum target before `all`.
- **D25** — `imc setup rclone [now]` mirrors `setup duckcli`/`setup opencode`: info mode never
  downloads and always exits `0`; only `imc setup rclone now` downloads the pinned rclone `v1.76.1`
  release (official `downloads.rclone.org` OS/arch zip, no `--force`/`--latest`) into
  `config.rclone_dir` (`<rclone_dir>/rclone(.exe)`, default `<app_temp_dir>\rclone`), verifies
  `rclone version` matches the pin and reuses a version-matched cached binary. `imc deploy` resolves
  rclone PATH-first, then the cached copy (`resolveRclonePath`), keeping duck/curl as fallbacks.
  `setup all` runs the rclone step info-only; MCP `imc_setup` allows `now: true` for `opencode` or
  `rclone` only (`force`/`latest` refused with `rclone`).

## Open follow-ups

- **Content-path prerequisite** — `imc help` cannot run before config discovery succeeds; a pre-scan
  before the hard gate (like `preScanConfigArg`) is the recommended follow-up.
- **Publish the docs** at the repo root on `main` and the wiki at `/wiki` (see the warning on the
  contract page); if they move, update `HELP_DOC_URLS` in one place.
- **`ai` vs `help`** — identical in v1; later `ai` could require a detected harness (exit `3` after
  the menu) while `help` always allows a prompt-only session.
- **Menu policy** — proactive on a TTY is chosen; if intrusive, show one line and open the menu only
  on `e`. Keep `--edit` any-key semantics (any key closes, `e` launches).
- **Free-model wording** — keep it generic ("any model ending in `-free`"); names/quotas change.
- **`--edit <id>` reuse** — only `--editid` joins a session today. **`--json` shape** stays
  intentionally small (no prompt text); add `prompt` explicitly if watchers need it.

## Source

Resolved from the retired `app/TODO_imc_help_command.md` design/handoff (implementation shipped in
0.1.112; later scope/release guidance and `pak_tool` in 0.1.113; the prompt catalog, wiki doc and
`--edit` debug handoff in 0.1.135; the optional question + `Icarus.log` diagnosis in 0.2.167;
the internal OpenCode install, local-config proof + forced `--standalone` launch and the START
question-tool instruction in 0.2.199; `setup wiki [--force]` + local-first wiki resolution in
0.2.201). Release record:
2026-12 changelog (archive not published).
