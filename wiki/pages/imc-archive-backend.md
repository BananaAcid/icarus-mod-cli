---
type: entity
area: archive
updated: 2027-01-02
sources: [app-changelog-2026-12-02, app-agents-md-2026-12-02, 2026-12-24-research-7z-wasm, 2026-12-24-todos-7zip, 2027-01-01-user-handler-modpak-rework]
as-of: 0.3.248
---

# Archive backend (native 7-Zip first / embedded 7z wasm fallback + Bun.Archive)

`config.archive_backend` selects how `imc` lists, extracts and writes archives: `"wasm"` (default)
tries native `7z.exe` first for 7z-shaped archives (embedded `zesven` 3.2.0 wasm fallback when
missing/fails) and uses Bun builtins for ZIP-shaped containers (`Bun.Archive` + `node:zlib.ZipFile`
listing, native ladder as codec fallback); `"native"` keeps the external ladder in `zip_tools.ts`.

## Backend selection (0.2.233)

- Key: `archive_backend: "wasm" | "native"`, default `"wasm"`, next to
  `asset_backend` in `package.json` `config` and `config_descriptions`. Read by
  `archiveBackendFrom()` in `app/core/config_keys.ts` (case-insensitive, trim;
  unknown values warn once and fall back to `"wasm"`).
- **`wasm`**: 7z-shaped archives (`.7z`, `.patch.7z`, `.MODPACKZ`, `.MODPAK7z`)
  try installed 7-Zip first (fast, multicore `-mmt=on`, full codec coverage
  including BCJ2/Deflate64/zstd 7z) and fall back to the embedded `zesven`
  wasm module when 7-Zip is missing or fails. ZIP-shaped archives (`.zip`,
  `.EXMODZ`, `.patch.zip`, `.bundle.zip`, `.MODPAKZ`) use Bun builtins:
  `Bun.Archive.write` / `Bun.Archive.extract()` stream 2 GB archives (never
  `.bytes()` or `.files()`) and `node:zlib.ZipFile` lists central-directory
  metadata only (never `Bun.Archive.files()`, which buffers every member).
  Default ZIP creation is Deflate level 6; Bun can read/write zstd ZIP method
  93, but it stays non-default because Windows `Expand-Archive`/`tar` reject
  it and Bun's expansion-ratio guard rejects high-ratio multi-GB zstd
  extraction.
- **`native`**: the external-tool ladder only (`zipBackendChain()`); 7z archives
  require 7-Zip (`imc setup 7zip`).
- **Magic-byte sniffing (`archiveFormatForPath`/`sniffArchiveFormat`)**:
  archive format is decided from the file's leading bytes, not the extension
  alone. A legacy zip `.MODPACKZ` (zip bytes with the `.MODPACKZ` name) is read (unpacked as zip)
  and follows the same repack + deploy route as a new 7z `.MODPACKZ`; new `.MODPACKZ` files are 7z.
- **Fallback boundary**: 7z order is native 7-Zip then embedded wasm (when
  7-Zip is missing/fails; wasm codec gaps - BCJ2, Deflate64, zstd 7z - report
  the error since native was already tried or is absent). For ZIP, only
  "unsupported codec/feature" errors (e.g. zip BZip2/LZMA/PPMd) fall through
  to the native ladder when a tool exists. Wrong/missing password, CRC
  mismatch, truncated/corrupt archives are terminal and never retried
  silently. Failed wasm extraction cleans up its staging files and reports
  failure. Native 7-Zip calls pass explicit `-mmt=on` (multicore; also
  7-Zip's default) while the wasm module is single-threaded.
- `setup 7zip` installs the external 7-Zip preferred first for 7z archives
  (and required by `archive_backend="native"`); the embedded wasm fallback
  handles 7z without it. `deploy --compress` can pick 7z without 7z.exe when
  wasm is active and ready.
- No IMC flow passes an archive password today; the shipped module is the AES
  build (`package.json` `wasm7z:build` features `backend-zesven,aes`), so a
  future password flow only needs to call `sz_set_password`. Create level is
  `sz_set_level` (default 5; no `pack_level` config key yet).

## Backend and timing output

Every archive/zip operation reports the backend actually used and its elapsed
time. Text lines append `(backend <name>, <ms> ms)` and JSON objects carry
`backend` and `durationMs` (rounded non-negative integer milliseconds, `null`
when no archive operation ran). Backends: `7z-binary` (installed native 7-Zip binary,
also the `7zr` installer helper), `7z-inbuild` (embedded wasm 7z), `zip-inbuild` (Bun.Archive),
`zip-native-<binary>` (native zip tools: `zip-native-tar`, `zip-native-unzip`,
`zip-native-bsdtar`, `zip-native-zip`), `repak`/`unrealpak` (pak tools), `copy` (plain copy).
`backendOutputLabel()` in `app/platform/zip_tools.ts` maps the internal ladder/writer names
(`tar`/`bsdtar`/`unzip`/`zip` -> `zip-native-<binary>`, `7z`/`7z-zip`/`7zr` -> `7z-binary`,
`wasm-7z` -> `7z-inbuild`, `bun-archive` -> `zip-inbuild`); reports, failure `attempts`, and logs
carry those labels. Timing primitives are `elapsedMsSince()` and `formatBackendDuration()` in
`app/platform/zip_tools.ts` (canonicalizes the label via `backendOutputLabel()`, clamps negative
or non-finite values to `0`, trims/unknown backend -> `unknown`).

- `imc unpack`: stdout stays only the folder path; stderr prints
  `Unpack: backend <name>, <ms> ms`; JSON `summary.backend`/`summary.durationMs`
  (failed pre-extraction summaries keep `backend: null`, attempted backend/time
  kept on extraction failure).
- `imc mods extract`: success line keeps its text and appends
  `(backend <name>, <ms> ms)`; rows carry `backend`/`durationMs` and
  `summary.durationMs` totals the run.
- `imc deploy`: compressed rows and logs report writer backend/time; extracted
  artifact rows report extraction backend/time; failures still include timing.
- `imc pack`/repack: writer `backend`/`durationMs` in the JSON summary, `, <ms> ms`
  appended to container log lines (failure summaries `backend: null, durationMs: null`).
- `setup` install reports (`ue4ss`, `7zip`, `unrealpak`, `opencode`, `data`) and
  `update` ZIP release extraction (`InstallResult`) include `backend`/`durationMs`
  (bare executable/no-op installs keep `null`).

## Embedded 7z wasm module

- Artifact: `app/platform/sevenz_wasm.wasm` (1,690,296 B AES build; non-AES
  alternative 1,623,070 B). Built from `ref/7zip-wasm/` (`zesven` 3.2.0,
  `lzma-rust2`, `libbz2-rs-sys`, `ppmd-rust`, `zlib-rs`, `brotli`, `lz4_flex`,
  `crc32fast`; `getrandom` custom host RNG for AES). Licenses: MIT/Apache-2.0,
  Apache-2.0, bzip2-1.0.6, CC0-1.0/MIT-0, Zlib, BSD-3-Clause - credited in
  `THIRD-PARTY-NOTICES.md`.
- Raw ABI, no JS glue: imports are module `host` callbacks (filesystem,
  positional archive reads, input/output streams, `host_random` for AES); status
  `0` ok / `1` reported error / `2` panic, payload in the result buffer.
  Streaming entry points keep archive bytes out of guest memory: a 1.44 GB
  `Copy` archive extracted at ~2.9 MiB wasm memory (see
  [research](imc-archive-backend-research.md)).
- Supported: LZMA, LZMA2, PPMd, BZip2, Deflate, Copy, BCJ, Delta, solid/non-solid,
  SFX offsets, AES-encrypted data and headers on extract, data encryption on
  create (plain header). Gaps: BCJ2 (`zesven`), Deflate64, zstd; brotli/lz4
  compiled but untested.
- Create policy: solid block only when total input ≤32 MiB (matches 7z ratio on
  small mod archives); above that non-solid so large `.MODPACKZ` entries stream.
  Encrypted create buffers whole entries (zesven limitation). Single-threaded;
  multicore 7z comes from the native-first 7z step (`7z.exe -mmt=on`), and on
  `archive_backend: "native"` native is the only path.
- Loader: `app/platform/sevenz_wasm.ts` imports the wasm with
  `with { type: 'file' }` (same embedding pattern as `app/ue4/uasset_wasm.ts`),
  caches the instance, and exposes `list7zStream()` / `extract7zStream()` /
  `create7zStream()` / `sevenzWasmReady()`; host callbacks enforce safe relative
  paths, reject output paths other than the requested archive, and remove partial
  files on failure.
- Rebuild/sync: `bun run wasm7z:build` (or `bun run wasm7z:sync` to copy the
  release artifact into `app/platform/sevenz_wasm.wasm`); `ref/7zip-wasm/target/`
  is gitignored. Commit the crate sources, `Cargo.lock`, and the synced artifact.

## Code map - archive backend

| file | role |
| --- | --- |
| `app/platform/sevenz_wasm.ts` | wasm loader, host-callback state, streaming list/extract/create + password/level setters |
| `app/platform/sevenz_wasm.wasm` | committed wasm artifact (AES build) |
| `app/platform/archive_backend.ts` | CFG-aware dispatch: 7z native-first with wasm fallback (`try7zNativeThenWasmExtract()` via `tryWasmExtract()`), `extractArchiveNative()`, `extractArchiveAuto()`, `listArchiveAuto()` (7z native-first/wasm fallback; ZIP metadata via `node:zlib.ZipFile`), `writeArchiveStaged()` (7z native-first/wasm fallback; `Bun.Archive.write` zip), `sevenzWasmAvailable()` |
| `app/platform/archives.ts` | `extractZip()` CFG branch before the native chain; native calls and `verifyArchiveFile()` magic sniffing kept |
| `app/platform/zip_tools.ts` | native ladder (`-mmt=on` for 7z; `writeZipArchive` accepts a resolved `sevenzipExe`); `writeStagedArchive()` writer hook used by dispatch |
| `app/commands/deploy.ts`, `app/asset/pack_container.ts`, `app/commands/repack.ts`, `app/main.ts` | call the CFG-aware archive helpers; `makeArchive` and pack containers use native-first 7z (wasm fallback) / `Bun.Archive` zip |
| `app/core/config_keys.ts` | `ARCHIVE_BACKEND_NAMES`, `DEFAULT_ARCHIVE_BACKEND`, `parseArchiveBackendName()`, `archiveBackendFrom()` |
| `ref/7zip-wasm/` | Rust crate: `src/lib.rs`, `host_io.rs`, `zesven_backend.rs`, `sevenz_backend.rs`, `Cargo.toml`, `Cargo.lock`, `tools/sync.mjs` |

`zip_tools.ts` stays builtins-only (import surface pinned by `probe_zip_extract_e2e.mjs`); the
native-first/wasm/Bun branches live in `archive_backend.ts`.

## Tests - archive backend

- `tests/test_archive_backend.mjs` (56/56): config grammar, wasm direct + fallback round trips
  (`nativeBackends: []`), `Bun.Archive` zip round trip, AES create + missing/wrong password terminal
  after one native-first try, truncated/corrupt 7z + bad zip, injected native dispatch, Deflate64
  native-first, native-first extract/list/write + failure fallback, report `durationMs`/`elapsedMsSince`.
- `probe_pack_command_e2e.mjs` V14 uses `sevenzWasmAvailable()`; `probe_zip_extract_e2e.mjs` pins the
  wasm branch + native calls in `extractZip()`. Compiled-exe probe (2026-12-22): 1,690,296 B artifact
  embedded via `bun build --compile --minify`; from an unrelated cwd it listed 131 entries, extracted
  115 files and created a 1-entry archive.
- `probe_command_golden --check` only in the canonical checkout (`app/` on `master`, never a linked
  worktree); help text changed for `setup 7zip`, deploy `--compress`, pack `--container`.
- Retired `RESEARCH_7z_wasm.md` (verbatim) condensed on
  [research](imc-archive-backend-research.md) (ABI, codec/AES matrices, benchmarks) and [research
  notes](imc-archive-backend-research-notes.md) (licence, caveats, open decisions, session record);
  `TODOS_CURRENT_7zip.md` preserved as 2026-12-24-todos-7zip.
