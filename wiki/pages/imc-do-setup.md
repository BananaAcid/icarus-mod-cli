---
type: entity
area: startup
updated: 2026-12-29
sources: [app-agents-md-2026-12-02]
as-of: 0.3.247
---

# Bare `imc` start-up flow (`DO_SETUP`)

A bare `imc` invocation (no arguments) is the desktop launcher entry point. With a trigger
present it runs the first-run/refresh flow instead of the usage screen; without one it prints the
full help and exits `0` (same as `--help`).

## Trigger rules

- **Only bare invocations** (`process.argv.slice(2).length === 0`) reach `runStartUp()` in
  `app/core/start_up.ts`; it runs at the top of `main()` after `cleanupUpdateLeftovers()` and
  before `parseArgs()`. Any argument (`--help`, `setup ...`, a mod name, ...) returns `null` and
  never triggers a `DO_*` flow or reads `run.json`.
- **`DO_SETUP` file next to the binary** (`APP_DIR`): its presence is the marker; blank/empty file
  means plain `setup all`. Non-blank, non-`#` lines are extra setup step names.
- **`IMC_DO_SETUP` env** (`"a,b,..."`): comma-separated extra step names; a non-empty value also
  triggers the flow even when no `DO_SETUP` file exists.
- **Extras**: `all` is implied and skipped (case-insensitive); names are validated against
  `SETUP_STEP_ORDER` (`app/commands/setup__steps.ts`) and run in file-then-env order, deduped.
  Unknown names print `Unknown DO_SETUP file setup step "<name>" - ignored` or
  `Unknown IMC_DO_SETUP setup step "<name>" - ignored` and the flow continues. Known extras run as
  real direct `setup <name>` targets (e.g. `wiki`, `autocomplete`, `nxm-handler`), not the
  `setup all` report-only form.
- Future `DO_*` trigger files (`DO_TUI`, `DO_WEBUI`, ...) are enumerable through
  `listDoTriggerFiles()`; a new handler adds a dispatch row in `runStartUp()` and keeps the same
  bare-invocation gate. Other `DO_*` files are ignored today.

## `run.json` state

Lives in the **cache dir** (`APP_TEMP` / config `app_temp_dir`; default `.cache` next to the
binary, with the existing per-user fallback) - never next to the binary.

```json
{ "firststart": { "<version>": true } }
```

- Unknown top-level keys (e.g. future `DO_*` state) are preserved on write.
- Missing, corrupt, non-object or invalid JSON reads as `{}` so a broken file retries safely.
- Writes are atomic (`writeJsonAtomic`); versions are normalized (`v0.3.243` -> `0.3.243` via
  `normalizeSetupVersion`).

## Flows (`app/commands/startup__DO_SETUP.ts`)

- **First start of this version** (current `PKG.version` absent from `firststart`): print version
  info -> run `setup all` -> run the extra step targets in order -> print completion -> record
  `{ "<version>": true }` -> wait for a key on a TTY -> exit `0`. The version is recorded **only
  after every step succeeds**; any failure exits `3` (`DO_SETUP_FAILED_EXIT`), writes nothing, and
  the whole first-start flow runs again on the next bare start.
- **Already started version**: fetch `imc update` status; if a newer release exists and the console
  is a TTY, ask `Update to v<version> now? [y/N] ` and, on yes, install it via update.ts
  `installUpdate(current, version, true, { allowPrerelease, sevenzipPath })` (a non-TTY run never
  prompts and prints the `imc update <version>` hint instead). Update-check/install failures warn
  and continue. Then run `setup repos` and `setup mods` (either may fail; the other still runs, and
  any failure makes the command exit `3`), then "press any key to close" only on a TTY.
- **Host seam**: `DoSetupHost` = `write`, `isTTY`, `runSetupTarget`, `recordFirstStart`,
  `fetchStatus`, `installUpdate`, `askYesNo`, `waitForClose`; `main.ts` wires `DO_SETUP_HOST`.
  Setup targets are self-spawned child processes (`spawnImcSelf(['setup', target])`, stdio
  inherit, source run `bun <entry>` / compiled run the exe itself) because setup modules call
  `process.exit()`.

## Bare usage exit code

- Bare `imc` without a trigger (and any `--help` without a topic) prints full usage and exits `0`.
- An invalid `--help <topic>` stays exit `1` (`Unknown help topic`); `imc setup` with a missing
  target / usage error stays exit `1`.

## Desktop setup variant `<release zip stem>_setup.zip`

- Built by `builder/build_bun.mjs --release` for **Windows and Linux only** (no macOS variant):
  `imc-windows-x64_setup.zip`, `imc-linux-x64_setup.zip`, `imc-linux-arm64_setup.zip` next to the
  matching normal release zip (`builder/release_assets.mjs` holds the naming + default marker
  rules; `--linux` produces both Linux variants).
- Payload = normal release archive (plain binary `imc.exe` on Windows / `imc` on Linux + `LICENSE` +
  `THIRD-PARTY-NOTICES.md` + `imc.v<version>.readme.md`, same permissions) **plus** a root
  `DO_SETUP` file (mode 0644) next to the binary (empty for just `setup all`, or extra step names
  one per line; default content: `autocomplete` then `7zip`, one per line - no `wiki`, no
  `nxm-handler`). Normal release zips never contain `DO_SETUP`; direct `setup 7zip` turns a
  failed/missing 7-Zip install into a failed first start (exit `3`, retried next launch) instead of
  the non-fatal wasm-fallback notice inside `setup all`.
- `isSetupVariantAsset()` in `app/platform/update.ts` makes `imc update`'s release asset picker
  (`findReleaseDownload` / `pickReleaseDownload` / `downloadInfoFor`) skip any `*_setup.zip`, so a
  setup variant can share a release without ever being installed as a self-update.

## Source map

- `app/core/start_up.ts`: `isBareInvocation`, `parseDoSetupFileText`, `parseDoSetupEnvValue`,
  `detectDoSetupTrigger`, `listDoTriggerFiles`, `runStatePath`, `readRunState`, `writeRunState`,
  `isVersionStarted`, `isFirstStart`, `markVersionStarted`, `runStartUp`.
- `app/commands/startup__DO_SETUP.ts`: `runDoSetupCommand`, `runFirstStart`, `runRefresh`,
  `offerUpdate`, `DoSetupHost`, `DO_SETUP_FAILED_EXIT`.
- `app/main.ts`: `DO_SETUP_HOST`, `spawnImcSelf`, `askYesNoInteractive`, the `runStartUp()` call.
- `builder/release_assets.mjs` (`releasePlatform`, `releasePayloadName`, `releaseZipName`,
  `releaseSetupZipName`, `hasSetupVariant`, `SETUP_MARKER_FILE`, `SETUP_MARKER_CONTENT`) and
  `builder/build_bun.mjs --release` (writes the normal + setup ZIPs, requiring the version readme
  before compiling).
- `tests/test_start_up.mjs`: unit + sandbox battery (65 checks); `tests/test_release_zip.mjs`
  (45 checks) covers the ZIP writer and release naming/setup marker rules.
