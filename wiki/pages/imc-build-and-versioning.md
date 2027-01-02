---
type: entity
area: build
updated: 2027-01-02
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.4.249
---

# Build, versioning and file discipline

## Version scheme

`package.json` `version` = **`x.x.<build>`** (3 parts, e.g. `0.1.60`). The third part increments by
exactly 1 on **every git commit that adds, reworks or removes a feature**, independently of the
first two. It never decreases; `x.x` moves only by explicit decision.

- **Current prefix is `0.4`** (user decision 2027-01-02; `0.3` from 2026-12-24 to 2027-01-02,
  `0.2` from 2026-12-10, `0.1` from 2026-11-21). The project is pre-1.0 — do **not** "restore" a
  `1.0.x` prefix.
- **Released builds**: `v0.1.60` (preview, 2026-11-21), `v0.1.100` (2026-11-30), `v0.2.191`
  (pre-release, 2026-12-16), `v0.2.199` (pre-release, 2026-12-16), `v0.2.231` (pre-release,
  2026-12-20), `v0.3.242` (pre-release, 2026-12-25), `v0.3.247` (pre-release, 2026-12-29) and
  `v0.4.249` (pre-release, 2027-01-02;
  Windows x64 + Linux x64 and arm64 zips since `v0.2.199`; plain `imc.exe`/`imc` inner payload
  plus Windows/Linux-only `<zip stem>_setup.zip` variants since `v0.3.247`). Every other number,
  the `1.0.x` ones included, was unreleased development
  state. Older notes that say "`v0.1.60` is the only release" predate `v0.1.100` - see
  imc-changelog (archive not published). All releases are pre-releases
  (`/releases/latest` 404s).
- **History**: up to `1.0.0.48` the scheme was 4-part `x.x.x.<build>`; `1.0.0.48` → `1.0.49` dropped
  the always-zero third part. Older changelog entries keep their historical spellings.
- The Windows resource version stays 4-part (Bun requires it): a 3-part `PKG.version` is padded with
  a trailing `.0` (`1.0.49` → `1.0.49.0`).
- `imc -v` / `imc --version` prints **only** `v<version>` (e.g. `v0.2.191`), with no program-name
  prefix (0.2.191; the `imc_version` MCP tool forwards `--version`).

Version flips are code edits via **node/bun raw-text tooling only** — never `ConvertTo-Json` (it
mangles backslashes). A temporary test gate restores the original raw text; a real feature bump
writes the new version permanently.

## Test the SOURCE, not the binary (binding, 2026-11-20)

`imc.exe` is not part of the development loop. Every functional test, probe and pack run executes
the TypeScript source (`bun imc.ts ...`, or a sandbox copy of the app `*.ts` + `package.json`).

Build the binary only when the release build itself is being verified, on explicit request, or when
a change touches the compiled-runtime shape (embedded `package.json`, `APP_DIR` =
`dirname(process.execPath)`, Bun-specific behaviour). Rationale: the ~53 MB trim step costs more than
a whole test run, and a stale binary is a false-pass hazard — the source is the contract.

## Source launchers (dev only)

The released entry is the compiled `imc`/`imc.exe`; README examples always say `imc`. In a source
checkout, `imc.cmd` (`cmd.exe`) and `imc.ps1` (PowerShell) are development conveniences that run
`bun imc.ts` with the same arguments. `imc.ps1` forwards `@args` to bun, so an argument containing
`&` (a signed download URL) survives. Calling `imc.cmd` from PowerShell re-parses the line in
`cmd.exe` and splits at `&`, so it is only reliable for `cmd.exe` callers.

## Single-binary build (`bun build --compile`)

`builder/build_bun.mjs` (`bun run build:bun`) is the only build path. The Node SEA variant is retired.

- **One step, two drivers**: the default host build goes through `Bun.build()` with
  `compile.aot: true`, `minify: true`, `compile.trim.remove`, `compile.functionSource: false`,
  `compile.disallowCodeGenerationFromStrings: true`, `compile.windows`. `--no-trim-remove` keeps the
  plain `bun compile --trim` path. Older Bun falls back to plain `bun build --compile`.
- **`trim.remove` is 10 entries** (glob, cookie, s3, terminal, source-maps, profiler,
  process-report, brotli, udp, ipc). `serve`, fetch/websocket/sockets, spawn, process-kill, crypto,
  **`dns`** **and `image`** are deliberately KEPT — removing `serve` broke `imc start mcp`
  (Streamable HTTP binds with `Bun.serve`: `ERR_FEATURE_REMOVED` at runtime, fixed 0.2.184),
  removing `dns` broke `node:https` hostname lookups, and removing `image` broke WebP decoding for
  `imc mods "<term>" --image`/`-i` (Bun.Image), all in the compiled binary. `remove` is an assertion, not
  a proof:
  a wrong entry still builds, so the smoke test must cover spawn (pack/extract), https (listing),
  `node:crypto` (`--edit`), raw TTY keys and `start mcp` (the smoke check spawns
  `start mcp --port 0` and waits for the `Streamable HTTP on http://…` bind line).
- **`BUN_RUNTIME` is a probe**, not a builtin: `typeof globalThis.Bun !== 'undefined'`.
  `BUN_COMPILED` additionally requires `process.execPath`'s basename not to be `bun`/`bun.exe`.
- **`APP_DIR` when compiled = `path.dirname(process.execPath)`** — `import.meta.dirname` reports
  Bun's virtual `$bunfs` mount, which is not a usable app directory.
- **`package.json` is embedded** via `import PKG from './package.json' with { type: 'json' }`. A
  compiled binary is authoritative: `loadPkg()` never reads the exe folder, so a stray
  `package.json` beside a portable exe cannot change identity or defaults.
- **Cross-compilation works, AOT does not**: `--target bun-windows-x64` etc. produce other-OS
  binaries, but `bun compile` refuses `--target`, so target builds fall back to
  `bun build --compile --minify` (no AOT/trim/remove) and skip the smoke test. Exception: Linux
  targets are built inside Docker automatically (next section).
- **`--ue5` is opt-in**: the builder injects the build-time define
  `process.env.IMC_UE5="0"` unless `--ue5` is passed, so the guarded
  `import('../ue5/uasset_wasm2.ts')` in `app/app/asset/uasset_backend.ts` is dropped with its ~13.9 MB
  jco bundle. Measured with the AOT builder on Bun 1.4.6: 62.7 MB (excluded) vs 83.0 MB (`--ue5`).
  A plain `bun build imc.ts --compile` without the define still embeds it; a compiled binary cannot
  re-enable it at runtime (it is a define, not an env lookup).
- **Do not ship a `config.json` from the build dir** — a run bootstraps a store in the selected
  Config-Location (app dir by default). The smoke test runs a copy in a `mkdtemp` folder and deletes it.
- **No `Intl`/locale APIs** (binding): `localeCompare`/`toLocaleString`/`Intl.*` must not be
  reintroduced. With no Intl call the trimmer drops the ICU data (~1.2 MB), and an implicit
  locale-dependent collation could abort the process on a locale the binary does not ship. Listing
  sorts use `cmpNameText()`.
- **Artifact size tracks the Bun release, not this code.** Measured 2026-11-21 on 1.4.6:
  92.7 MB (`--trim` keeping the CLI+JIT) → 58.4 MB (`bun compile --trim`, AOT) → 55.55 MB
  (locale-free comparator) → 53.19 MB (13-feature `trim.remove`). v0.1.94 re-measured **60.78 MB**
  with `dns` kept. Quote the current build's own number.
- **UPX is not an option**: `upx -9` shrank 82.3 MB → 33.6 MB but the result boots as bare `bun`,
  because Bun locates its embedded payload by file offset.
- **`--release` names the build from `package.json` `releaseAssets` and packages its release ZIPs** -
  the same map `imc update` downloads through, so a published asset can never drift from what the
  updater looks for. The output folder gets the dashed intermediate binary (`imc-windows-x64.exe`,
  `imc-linux-x64`, ...) **and** the archive named from the same stem (`imc-windows-x64.zip`,
  `imc-linux-x64.zip`, `imc-linux-arm64.zip`). Inside the ZIP the binary is the plain `binName`
  from `package.json` (`imc.exe` on Windows, `imc` elsewhere) next to `LICENSE`,
  `THIRD-PARTY-NOTICES.md` and `imc.v<version>.readme.md`; `builder/release_zip.mjs` writes Unix
  create-system metadata with mode 0755 on the binary and 0644 on the docs. On Windows and Linux
  the same run also writes `<zip stem>_setup.zip` (see the desktop setup variant below); the pure
  naming/payload rules live in `builder/release_assets.mjs`. A missing required file fails the
  build before compiling. `--name` overrides only the intermediate binary name - the ZIP names and
  inner payload stay the contract. Without `--release` the dev default is `imc.exe` / `imc` and no
  ZIP is written.

## Linux builds (`--linux`, Docker AOT)

`bun run build:linux` (`node builder/build_bun.mjs --linux`) builds both Linux release assets,
`imc-linux-x64.zip` and `imc-linux-arm64.zip` (plus the intermediate `imc-linux-x64` /
`imc-linux-arm64` binaries), with AOT + `trim.remove`; no target, image or docker flags are needed.

- **One switch, two targets**: `--linux` re-enters the same script once per arch with
  `--target bun-linux-<arch> --release`. A plain `--target bun-linux-x64|arm64` (single arch) takes
  the same container path automatically; `--linux` refuses `--name` because two assets use their
  release names. Without `--release` the Linux target name still defaults to its release asset name
  and no ZIP is written.
- **ZIP packaging**: `--linux` children run with `--release`; on a foreign-arch container build the
  outer run calls the packager after the inner binary returns, so `imc-linux-<arch>.zip` and
  `imc-linux-<arch>_setup.zip` land in the output folder with payload `imc` (0755) plus the docs
  and version readme (and `DO_SETUP` in the setup variant).
- **Hardcoded container**: `oven/bun:canary-slim` on `--platform linux/amd64` (x64) or
  `linux/arm64`; the repo root is bind-mounted at `/src` and the build runs in `/src/app`. The
  stable `oven/bun:slim` tag is still Bun 1.4.5 (no AOT/trim), which is why the canary image
  (Bun 1.5.0) is pinned here; the inner run fails if its Bun is < 1.4.6.
- **Inside the container is a normal host build**: `IMC_BUILD_CONTAINER=1` stops recursion,
  `IMC_BUILD_REQUIRE_AOT=1` refuses an old image, and the inner build gets AOT + `trim.remove` +
  the smoke test. Output goes to `<repo>/build` (or `--out`; a folder outside the repo is mounted
  at `/out`).
- **Cross-arch runs under QEMU**: arm64 on an x64 host (or vice versa) prints a notice and skips
  the smoke test because the fresh binary would run under emulation; expect a slow build. On a
  Linux host whose arch already matches the target, the build runs natively instead (no container).
- **Non-Windows smoke seed**: a bare Linux host has no Steam registry/libraryfolders for config
  discovery, so the very first run exits 1 before `--version`. The smoke test writes a throwaway
  `config.json` (`icarus_content_path: <tmpdir>`) into the sandbox only; it never ships.
- **Measured**: on `oven/bun:canary-slim` (Bun 1.5.0) both AOT + `trim.remove=11`, UE5
  excluded: `linux-x64` = 57.3 MiB (60,102,672 B, smoke checks all pass in the container);
  `linux-arm64` = 58.6 MiB (61,396,904 B, built under QEMU, smoke skipped).

## Third-party notices (binding, 2026-12-03)

The single binary embeds `app/ue4/uasset_wasm.wasm`, which statically links the `unreal_asset`
crate and its runtime dependencies (MIT, BSD-3-Clause, and MIT/Apache-2.0 dual-licensed crates),
plus the `rfc6902` npm package and the Bun runtime. MIT and BSD require the copyright notice and
license text to travel with every distributed copy, so `THIRD-PARTY-NOTICES.md` at the repo root is
the attribution bundle.

- **Keep it current**: when a `ref/uasset-wasm` dependency changes, regenerate the Rust table from
  `cargo tree --manifest-path ref/uasset-wasm/Cargo.toml --target wasm32-unknown-unknown --edges normal`.
  Proc-macro/build-only crates are not linked into the wasm and are not listed.
- **Release archive (binding)**: every GitHub release archive must contain the executable **and**
  `LICENSE` **and** `THIRD-PARTY-NOTICES.md` in the same `.zip`. The ZIP keeps the dashed release
  asset name (`imc-windows-x64.zip`, `imc-linux-x64.zip`, `imc-linux-arm64.zip`) while the binary
  inside is the plain `binName` (`imc.exe` on Windows, `imc` on Linux, Unix mode 0755) - e.g.
  `imc-windows-x64.zip` holds `imc.exe`, `LICENSE`, `THIRD-PARTY-NOTICES.md`. Never publish the
  bare executable without them. A README mention without the license texts is not enough.
- **Link it**: the repo README and the release readme link the notices file.
- **Version readme in the archive (since v0.2.191)**: every release `.zip` also ships the
  version readme `imc.v<version>.readme.md` next to the executable, `LICENSE` and
  `THIRD-PARTY-NOTICES.md` (v0.1.100 shipped the exe alone). Since v0.2.199 the Linux archives
  (`imc-linux-x64.zip`, `imc-linux-arm64.zip`) follow the same layout, with a Unix 0755 mode on
  the executable; since 0.3.247 `build_bun.mjs --release` creates the ZIP automatically and
  requires that version readme file (a missing file fails before compiling).
- **Desktop setup variant**: `build_bun.mjs --release` also writes `<release ZIP stem>_setup.zip`
  on Windows and Linux only (no macOS): `imc-windows-x64_setup.zip`, `imc-linux-x64_setup.zip`,
  `imc-linux-arm64_setup.zip`. It ships the same archive content (plain `imc.exe` / `imc`, same
  permissions, license files + version readme) plus a root `DO_SETUP` marker (mode 0644) next to
  the binary for the bare-start first-run flow; its default content is `autocomplete` then `7zip`,
  one step name per line. Normal release zips never contain `DO_SETUP`, and `imc update` skips any
  `*_setup.zip` as a self-update asset. See [DO_SETUP start-up](imc-do-setup.md).
- **Not covered**: tools `imc` downloads at runtime (`repak`, `UnrealPak`, 7-Zip) keep their own
  licenses; `zstd` is a local compile-only stub, so no zstd code ships. Bun's own bundled
  JavaScriptCore/WebKit (LGPL-2) notices are Bun's, linked from Bun's `LICENSE.md`.

## File discipline — `app/` is code + tests (binding)

- The test suite lives in `app/tests` (`test_*.mjs`, `probe_*.mjs`, `run_*.mjs`,
  `test_workflow/`; inventory in `tests/README.md`). New feature-validation tests go there.
- **Never create logs, scratch dirs, generated modules or artifacts inside `app/`** — no
  `app/temp/`, no `app/logs/`, no `app/.temp/`.
- Test logs, sandboxes and generated modules go to the project temp folder
  `temp/` at the repo root: logs `temp/*.sx*.log` (must end `# exit=<n>`), failures appended to
  `temp/.ERROR.log`, generated modules `temp/gen_*.ts`, sandboxes `temp/<probe>_sbx/`.
- The app's runtime artifact dir (config `app_temp_dir`, shipped default `.cache` next to the app;
  the project uses `app_temp/`) is app-written state only — never a place for test files.
- **One deliberate exception**: the config store `app/config.json` (gitignored) is app-written and
  user-owned. The CLI bootstraps it; agents never create or edit it by hand.

## Source

app-agents-md-2026-12-02 — sections
`## Build/version discipline`, `## File discipline`, `## Single-binary build`.
