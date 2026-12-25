---
type: synthesis
area: archive
updated: 2026-12-24
sources: [2026-12-24-research-7z-wasm, 2026-12-24-todos-7zip, app-changelog-2026-12-02]
as-of: 0.2.237
---

# Archive backend research - licence, caveats and open decisions

Second half of the condensed retired research notes `RESEARCH_7z_wasm.md` (verbatim:
2026-12-24-research-7z-wasm) and session plan
`TODOS_CURRENT_7zip.md` (2026-12-24-todos-7zip); ABI,
codec matrices and benchmarks are on [archive backend research](imc-archive-backend-research.md),
binding rules on [archive backend](imc-archive-backend.md).

## Licence

- `imc` is MIT; no copyleft in the wasm graph, no `NOTICE` file in zesven/sevenz-rust2/lzma-rust2.
  Core licences: zesven 3.2.0 MIT/Apache-2.0; lzma-rust2 0.15.8 Apache-2.0; ppmd-rust 1.6.0
  CC0-1.0/MIT-0; libbz2-rs-sys 0.2.8 bzip2-1.0.6; zlib-rs 0.6.10 Zlib; bzip2 0.6.1 MIT/Apache;
  brotli 6.0.0 + brotli-decompressor 4.0.3 + alloc-* BSD-3-Clause (© 2016 Dropbox, Inc.); flate2
  1.1.11 MIT/Apache; lz4_flex 0.11.7 MIT (© 2020 Pascal Seitz); twox-hash 2.1.5 MIT (© 2015 Jake
  Goulding); crc32fast 1.5.6/crc64fast 1.1.0/sha2 0.10.9 + digest/crypto-common/block-buffer/
  getrandom 0.2.x/filetime 0.2.30/log 0.4.35/cfg-if 1.0.5/thiserror 2.0.21/typenum 1.20.1 MIT/
  Apache; generic-array 0.14.7 MIT.
- sevenz-rust2 build adds lzma-rust2 0.26.1 Apache-2.0, brotli 9.1.6/6.4.2/alloc 3.0.0 BSD-3,
  miniz_oxide 0.9.1, adler2 2.0.1, simd-adler32 0.3.10, slab 0.4.12, bumpalo 3.20.4, futures-*,
  pin-project-lite 0.2.19, wasm-bindgen 0.2.130, js-sys 0.3.107. `THIRD-PARTY-NOTICES.md` carries
  the wasm artifact bullet, crate table and bzip2-1.0.6/MIT-0/Zlib texts; keep existing notices and
  `LICENSE`.
- Provenance: `zesven` copyright/licence files ship as `LICENSE-MIT` + `LICENSE-APACHE`; choosing
  MIT avoids Apache obligations for zesven itself, but Apache-2.0 lzma-rust2 still requires the
  Apache text and attribution. No vendored patch in the shipped build; if sevenz-rust2 is patched
  the modification must be stated.

## Caveats and warnings

- Solid only ≤32 MiB total input (above that non-solid streaming matches budget); encrypted create
  buffers entries (`can_stream` false; encrypted extract streams); create is single-threaded (no
  wasm threads; Rayon parallel measured no gain) — native-first gives multicore 7z, `sz_set_level(1)`
  is the fast mode.
- Codec gaps: zesven no BCJ2; neither Deflate64 nor zstd 7z; brotli/lz4 compiled in but untested.
- Memory baseline: 3.69 MiB solid create ~119 MiB; 128 MiB non-solid level 5 194 MiB (levels 1/3
  130 MiB) — encoder memory, acceptable for 2 GB target, measure on smallest machine.
- Failed extraction discards staging (wrong password on `Copy` caught by entry CRC after bytes);
  never report partial success. zesven footgun: never use `Archive::extract*`/
  `extract_to_destination` (quadratic on solid) or `StreamingArchive::extract_all_to_sinks` (loads a
  folder, skips CRC); keep the bounded custom decoder chain.
- Entry names: `ArchivePath::new` allows `\`/`:`; normalize and use `safe_rel_path`; extraction
  skips escaping/absolute/`..`/symlink/anti entries as `skipped`, ignores unsafe dirs;
  `Bun.Archive` neutralises `../`; `Bun.Archive.files()` returns only regular files and buffers all
  members (empty dirs need `'dir/'` keys on write; `.bytes()` materialises too).
- sevenz-rust2 residue: 4 wasm-bindgen stubs + 70 dead exports (~15 KB) even with `util` off; stub
  or vendor-patch (state modification); MSRV 1.93. zesven risk: 34 stars, one maintainer, older
  lzma-rust2, last release 2026-08-09 — pin exact versions, commit `Cargo.lock`, keep dual-backend
  prototype.
- Adding `archive_backend` syncs READMEs, MCP typed surface, help/MCP probes, config tests and
  wiki/changelog; `setup 7zip` stays native/fallback; deploy's "7-Zip not installed" gate must not
  fire when wasm is active. `sz_set_level`/`sz_set_password` are global state (set/clear before
  each call); `u64` sizes fit JSON numbers for real archives; old native temp list/subprocess path
  disappears on wasm.

## Open decisions (state at 2026-12-24)

1. **AES ships** (`wasm7z:build` features `backend-zesven,aes`); no IMC flow passes a password yet.
2. Default create level is **5**; `sz_set_level(1)` and a future `pack_level` config key optional.
3. 7z dispatch **native-first with wasm fallback decided 2026-12-24**; ZIP stays Bun-first.
4. Artifact **`app/platform/sevenz_wasm.wasm`**, scripts `wasm7z:build`/`wasm7z:sync`,
   `ref/7zip-wasm/` + `Cargo.lock` committed, `target/` gitignored.
5. Config key **`archive_backend: "wasm" | "native"`**, default `"wasm"`.
6. Skipped unsafe entries + encrypted/BCJ2/Deflate64 error mapping implemented as above.
7. Expose `encrypt_header` on wasm create: **open** (currently data-only encryption).
8. Expose ZIP zstd opt-in: **open** (default Deflate level 6; zstd non-default).

## Prototype and probes

- `ref/7zip-wasm/`: `Cargo.toml` (`backend-sevenz` default / `backend-zesven` / `aes`, opt-level "z",
  lto, codegen-units 1, panic abort, strip), `Cargo.lock`, `src/lib.rs` (raw ABI, host imports,
  `json_escape`, `safe_rel_path`, manifests, password/level state), `src/host_io.rs` (positional
  64 KiB cache), `src/sevenz_backend.rs`, `src/zesven_backend.rs` (custom header parse, bounded
  decoder chain, AES prefix/CRC, streaming extract/create, solid ≤32 MiB policy). Build with
  `bun run wasm7z:build`/`wasm7z:sync`; probes under `temp/`: `sevenz_stream_probe.mjs`,
  `codec_extra_probe.mjs`, `bun_archive_probe.mjs`, `extra_probe.mjs`,
  `compile_probe/probe_7z_wasm_stream.ts`, `aes_cases/` (logs outside repo).

## Session record - retired `TODOS_CURRENT_7zip.md` (completed 2026-12-24)

- Reordered 7z dispatch in `app/platform/archive_backend.ts` native-first with wasm fallback (ZIP
  Bun-first); `zip_tools.ts` passes explicit `-mmt=on` for native 7z. Added timing/backend output
  contract: `elapsedMsSince()`/`formatBackendDuration()` in `zip_tools.ts`, canonical labels via
  `backendOutputLabel()`, `backend`/`durationMs` in reports (unpack, mods extract, deploy,
  pack/repack, setup/update `InstallResult`) and legacy alias mapping.
- Gates: `bun imc.ts -h` exit 0 (stderr 0 B), `tsc --noEmit` clean, `test_archive_backend.mjs`
  56/56, `test_zip_backends.mjs` 51/51, `test_imc_handler.mjs` 135 checks, `test_mcp_server.mjs`
  175 pass, wiki lint PASS. Compiled AOT exe 76,178,944 B vs clean wasm-first baseline 76,013,056 B
  (+165,888 B, +0.22%); wasm embedded byte-exact at offset 71,989,264. Merged locally (`5e22a8e`
  0.2.237, `ec7b6e1`); no push/remote.
- Still open: real `builder/build_bun.mjs` AOT compile with the wasm + re-run streaming probe;
  `probe_command_golden --check` only in canonical checkout; optional decisions 2/7/8.
