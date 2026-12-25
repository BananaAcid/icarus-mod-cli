---
type: synthesis
area: archive
updated: 2026-12-24
sources: [2026-12-24-research-7z-wasm, 2026-12-24-todos-7zip, app-changelog-2026-12-02]
as-of: 0.2.237
---

# Archive backend research - 7z wasm ABI and measurements

Condensed record of the retired research notes `RESEARCH_7z_wasm.md` (verbatim:
2026-12-24-research-7z-wasm) and the spent session
plan `TODOS_CURRENT_7zip.md` (2026-12-24-todos-7zip).
Binding rules live on [archive backend](imc-archive-backend.md); licence, caveats, open decisions,
prototype and session record are on [research notes](imc-archive-backend-research-notes.md).

## Verdict

- 7z list/extract/create compile to `wasm32-unknown-unknown` and embed in `bun build --compile`
  with no sidecar via `zesven` 3.2.0 streaming host-callback ABI. Artifact
  `app/platform/sevenz_wasm.wasm`: AES build **1,690,296 B** (non-AES 1,623,070 B; AES +67,226 B,
  adds `host_random` import + `__getrandom_custom` export; 14 imports/14 exports total).
- Dispatch (decided 2026-12-24): default `archive_backend: "wasm"` tries installed native `7z.exe`
  first for 7z-shaped archives (multicore `-mmt=on`, full codecs) with the embedded wasm fallback;
  ZIP-shaped containers use Bun builtins (`Bun.Archive` streaming create/extract + `node:zlib.ZipFile`
  metadata list) with native ladder as unsupported-codec fallback; `"native"` keeps the ladder only.
  `Bun.Archive` is a Bun builtin (not stripped by `--trim`).
- Chosen over `sevenz-rust2` 0.29.0 (Apache-2.0, MSRV 1.93, BCJ2, active; but 4 wasm-bindgen stubs
  + 70 dead exports unless patched): `zesven` 3.2.0 MIT OR Apache-2.0, MSRV 1.85, 71,776 downloads,
  release 2026-08-09, one maintainer, no BCJ2; prototype keeps both (`backend-zesven` default,
  `backend-sevenz` alternative).
- Compile evidence: `with { type: 'file' }` import; compiled exe run from an unrelated cwd listed
  131 entries, extracted 115 files (0 skipped) and created a 1-entry archive.

## Streaming ABI (`ref/7zip-wasm/`)

- Exports: `memory`, `sz_alloc`/`sz_free`, `sz_result_ptr`/`sz_result_len`, whole-buffer `sz_list`/
  `sz_extract`/`sz_create`, streaming `sz_list_stream`/`sz_extract_stream`/`sz_create_stream`,
  `sz_set_password` (empty clears; non-empty encrypts create data), `sz_set_level` (0-9, default 5).
  Status 0 ok / 1 reported error / 2 panic, payload in result buffer; results entries JSON, extract
  `{files,skipped}`, create `{files:count}`.
- Imports (module `host`, 13 non-AES): `host_dir_create`, `host_file_begin/write/end`,
  `host_archive_size`, positional `host_archive_read` (0 EOF, <0 error), `host_input_begin/read/end`,
  `host_output_begin/write/seek/end`; AES adds `host_random` (`getrandom 0.2` custom).
- Create manifest (LE): `u32 out_path_len, out_path`, `u32 entry_count`, then per entry
  `u32 name_len, name, u64 size`; inputs open relative to caller root; output positional so the
  header can be patched after data.

## Codec and correctness results

`temp/sevenz_stream_probe.mjs` 59/59 PASS across zesven, zesven-AES and sevenz-rust2: 115 files /
6.07 MiB corpus, archives from 7-Zip 26.02, every file SHA-256 compared (131 entries).

| codec (115/115 bit-exact) | archive | sevenz-rust2 | zesven | 7z.exe x |
| --- | --- | --- | --- | --- |
| LZMA2 | 2,225,203 B | 389 ms | 420 ms | 311 ms |
| LZMA | 2,238,821 B | 432 ms | 533 ms | 363 ms |
| PPMd | 2,459,248 B | 3,424 ms | 3,154 ms | 1,589 ms |
| BZip2 | 2,527,104 B | 696 ms | 758 ms | 479 ms |
| Deflate | 2,607,851 B | 262 ms | 272 ms | 306 ms |
| Copy | 6,366,174 B | 208 ms | 239 ms | 268 ms |

- Extra layouts (`temp/codec_extra_probe.mjs`): BCJ, Delta, non-solid, `-mx=5/9` PASS both; BCJ2
  PASS sevenz-rust2 / FAIL zesven (`unsupported multi-stream coder chain`); Deflate64 FAIL both
  (`UnsupportedCompressionMethod("DEFLATE64")` / `unsupported 7z compression method Unknown
  (040109)`). SFX: 4 KiB `MZ…` prefix detected (`detect_sfx`) and extracted bit-exact. Corruption:
  flipped byte -> rc=1 `CRC mismatch`; garbage/truncated/empty -> rc=1; non-AES encrypted entries
  list ok / extract rc=1 "AES ... not supported" (headers rc=1 on list).
- AES matrix: missing password -> rc=1 `password required for encrypted archive`; wrong data
  password -> rc=1 `extract failed: wrong password or corrupt encrypted data` (prefix check, else
  entry CRC; `Copy` catches after bytes — caller discards staging); wrong header password -> rc=1
  `wrong password or corrupt archive: range decoder first byte is not zero`; correct -> bit-exact.
  Wrong runs ~0.2 s (`temp/aes_cases/`). Encrypted create writes plain header (7z.exe verifies);
  `encrypt_header(true)` exists in zesven but is not exposed by the ABI.
- Create levels (114 entries, 3.69 MiB solid; wasm ms/B vs 7z.exe ms/B): 0 754/1,810,210 vs
  124/3,867,637; 1 787/1,764,289 vs 250/1,768,124; 2 899/1,731,587 vs 589/1,729,626; 3
  1,132/1,718,634 vs 551/1,724,428; 4 2,167/1,670,941 vs 547/1,724,428; 5 2,908/1,643,720 vs
  725/1,644,257; 6 3,365/1,639,078 vs 733/1,644,257; 7 3,267/1,639,078 vs 756/1,639,672; 8
  3,342/1,639,078 vs 778/1,639,672; 9 3,301/1,639,078 vs 769/1,639,672. 7z `-mmt=1 -mx=5` 1,422 ms;
  wasm level 5 ~2× single-threaded / ~4× multicore at matching size; level 1 ~0.8 s, 7.3 % larger;
  level 0 slower and barely compresses.
- 128 MiB entry (non-solid): wasm level 1 6.9 s / 130.19 MiB; level 3 12.4 s / 130.19 MiB; level 5
  30.3 s / 194.25 MiB (LZMA2 encoder, independent of input); 7z all cores 3.59 s, `-mmt=1` 17.9 s.
  Solid buffered that entry to 514 MiB -> solid only when total input ≤32 MiB.
- Extract memory: 128 MiB Copy 394 ms / 2.88 MiB (7z 252 ms); 128 MiB LZMA2 440 ms / 34.94 MiB (7z
  362 ms); **1.44 GB Copy** (real `IMC_Merged_Mod_P.pak`, archive 1,443,614,330 B) 4,560 ms / 2.88
  MiB / 22,031 positional reads / SHA-256 identical (7z.exe 2,035 ms). The old in-memory ABI could
  not hold 1.4 GB (needed ~1-2× archive size in guest memory).

## ZIP side: `Bun.Archive` (updated 2026-12-24)

`temp/bun_archive_probe.mjs` 15/15 PASS (Bun 1.5.0): deflate/store `.EXMODZ` write/read accepted
by `7z t`/`x`, zip64 local header + 70,000-entry EOCD, `../` neutralised, compiled-binary read+write,
zip BZip2/LZMA throw `ERR_ZIP_UNSUPPORTED_FEATURE` (native fallback). The 12-22 removal was reversed
after 2 GiB measurements: write deflate level 6 **48-49 MB RSS**, 5.23 s wall / 23.48 s CPU (4.49×
CPU/wall; level 1 4.95 s / 13.41 s / 45 MB; zstd level 3 3.49 s / 0.93× / 23 MB); extract single
deflate member **17.9 MB RSS** 13.98 s (single member single-threaded; 8×128 MiB members 0.36 s at
6.41× CPU/wall; store 17.3 MB); metadata `node:zlib.ZipFile` list **11 ms / 13.4 MB RSS** (suppress
Bun's one-time `ExperimentalWarning`). **Never use `Bun.Archive.files()`** (2,841.6 MB RSS) or
`.bytes()`. Zip zstd method 93: Windows `Expand-Archive`/`tar` reject it, 7z 26.02 only reads it, 2
GiB zstd fails Bun's >1032× / >64 MiB guard; keep deflate level 6, zstd non-default.
