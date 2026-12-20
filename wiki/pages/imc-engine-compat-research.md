---
type: synthesis
area: assets
updated: 2026-12-05
sources: [2026-12-05-todos-uasset-engine]
as-of: 0.1.145
---

# Engine-change research — trigger, baseline, phases

This is the condensed rendition of the retired `TODOS_uasset_engine.md` (verbatim in
2026-12-05-todos-uasset-engine). It keeps the
evidence and the phase record greppable; the binding rules live in
[UE5 asset backend](imc-ue5-asset-backend.md), [pack flow](imc-pack-flow.md#engine-and-pak-gate-01136),
[pak-tool readiness](imc-pak-tool-readiness.md) and [convert assets](imc-convert-assets.md).

## Trigger and current baseline (2026-12-04)

The Week 261 Steam post announced "Icarus is upgrading to Unreal Engine 5". It names **no release
date and no minor**; "the engine is now on its final patch" points at a late 5.x (5.7/5.8), not
UE5.0. The public test was not a separate Steam buildid at capture.

Measured install:

| item | value |
| --- | --- |
| Game | Icarus **3.0.39**, changelist 161024, feature level `DangerousHorizons`, week 261 |
| Steam | appid 1149460, buildid **27051540**, last updated 2026-12-04 03:47:19Z |
| Engine | **UE 4.27.2** — stock asset header `legacyFileVersion = -7`, `FileVersionUE4/UE5 = 0`, unversioned; `CrashReportClient.exe` 4.27.2.0 |
| Paks | **V11** (Fnv64BugFix), Zlib (`data.pak`) and Oodle/Zlib (`pakchunk0`), **no `.utoc/.ucas`** |

The `.exe` carries no usable version string; **the cooked-asset header is the reliable per-file
evidence**. Reproduce with `imc week --json`, the appmanifest, `repak info` and the native
`verify.exe version <uasset> -`. Everything `imc` does today is still correct for that build; the
rest of this record is about the future one.

## Research goals

Target the installed build (not a guess) and drive `uasset-wasm`/`repak` from its detected engine/pak
version; re-cook incompatible assets on the way into the pak; refuse honestly when the backend cannot
emit the target; keep table/EXMOD/payload mods working; **no Unreal Editor install**; and target the
exact minor (5.7/5.8), never "UE5".

## Per-layer UE5 impact

| layer | impact | action |
| --- | --- | --- |
| JSON tables / EXMOD / laanp | None while `data.pak` stays JSON and paks stay V11. | Keep; warn only if the container changes. |
| Whole-file `_P.pak` payloads | Naming/mount stays, but UE5.6+ discovery and IoStore can ignore loose paks. | Keep the output; test live ([pak-tool readiness](imc-pak-tool-readiness.md)). |
| `Actor` / `AssetCopy` | `uasset-wasm` cannot parse UE5.3+; its template is UE4.27. | Re-cook when the backend can emit the game's engine, else refuse. Never a header rewrite. |
| `--merge-uassets` | Same requirement; a header mismatch does not catch 5.7 vs 5.8. | Re-cook the asset pass; keep table/payload merging. |
| Pack / deploy | V11 output is likely valid; the loader is the risk. | Detect and warn; keep repak as default until a live UE5 test. |
| Game-data cache | A `.utoc/.ucas` `data.pak` breaks selective repak extraction. | Detect IoStore and fail with a named "new backend needed" cause. |

## Backend readiness

The shipped Rust backend is `unreal_asset 0.1.16` (crates.io, 2023-07-17), whose engine table stops
at **UE5.2**; the `igoticecream` fork reaches **5.3–5.6** but is unpublished and unmaintained.
**UAssetAPI** is the only maintained no-editor library near the target: `v1.1.0` covers **5.6/5.7**,
and `master` models **5.8** (`VER_UE5_8` = engine 522 / object version 1018). It is a patching/delta
library — `SetEngineVersion` retags the header and does not translate UE4 export bytes. The shipped
wasm hardcodes `VER_UE4_27` and its `ActorTemplate` is a UE4.27 package; the header probe stays safe
on a UE5 file, the parser does not. Full detail and the verified build facts:
[UE5 asset backend](imc-ue5-asset-backend.md).

## Re-cook strategies

| approach | what it does | verdict |
| --- | --- | --- |
| Header/version rewrite | Flips `FileVersionUE4/UE5` bytes in place. | **Invalid** — the loader rejects/misreads it. Never ship. |
| Re-serialize with the backend | Write the package under the target engine/object versions. | **Real** only once the parser knows the target model; same-generation today. |
| Delta-apply onto the game's own asset | Apply the mod's patch to the game's already-cooked asset. | **Real and preferred** no-editor path; only the delta is re-serialized. |
| Editor cook | Run `UnrealEditor-Cmd.exe` over source content. | **Out of scope** — no editor, no source content. |

Design consequence: "re-cook" is a **capability of the backend**, not a promise of the pack flow. The
gate asks *can this backend emit the game's engine version?* — yes means re-cook and continue; no
means refuse that asset target and keep the table/payload output. This is also why a UE4 asset is
never converted in place: the practical form is the delta on the game's own UE5 asset.

## Pak-tool readiness

`repak v0.2.3` is the pin and the latest release (2026-01-02). It reads/writes up to **V11**, has no
V12 and no IoStore, and UE5.6+ changed pak *discovery* (not the format). A new download is needed
only on a pin bump, a pak above V11, or an IoStore move — and in the last case repak is the wrong
tool, not merely outdated. The UnrealPak fallback must match the game engine. Details and the live
launch checks: [pak-tool readiness](imc-pak-tool-readiness.md).

## Detection and warning design

- **One capability matrix.** `ENGINE_CAPS` describes what each backend can emit (`uassetWasm`
  UE4.27, `uassetApi` 5.8 in master, `repak` V11/no IoStore); the game's required version comes from
  the fingerprint, so a backend/rePak bump is a one-line change.
- **Derive the tool version.** Pass the detected engine to the backend and the detected pak version
  to `repak`; fall back to `VER_UE4_27`/`V11` only when detection fails, and mark that verdict
  `unknown` rather than warning falsely.
- **Fingerprint once per build.** Build identity, one stock `.uasset` header, `repak info` and a
  `.utoc`/`.ucas` scan, cached by appmanifest buildid. Schema, sources and cache rules:
  [engine fingerprint](imc-ue5-asset-backend.md#engine-fingerprint-01138).
- **Warn vs refuse.** Warn where a table/payload mod may still work; **refuse** where `imc` would
  write a pak it knows is wrong (asset conversion/merge). IoStore and a pak above repak's ceiling
  refuse the affected path with a named cause.
- **The exact minor is not always knowable.** An unversioned cook only distinguishes UE4 (`-7`) from
  UE5 (`<= -8`); the minor needs `Build.version`, a versioned asset, `CrashReportClient`, a maintained
  buildid table or `modinfo.json`. Until one exists, UE5 detected + backend max 5.2 means refuse
  asset patching unless a re-cook backend is available.

## Optimisation principles

Header-only reader (no wasm) for the gate; one sample per build, not per file; piggyback the
`repak info`/`list` already run; never unpack the pak for the probe; cache mod asset headers by
size/mtime; fast-path an unchanged buildid; gate **before** extraction/merge; re-cook instead of
header-patching; keep the matrix data-driven; keep table and asset mods separate; cache asset
compatibility by engine generation, not by weekly build.

## Phase record

| phase | status |
| --- | --- |
| 0 — `ENGINE_CAPS` + TypeScript header reader + unit tests | done 0.1.136 (`tests/test_engine_gate`, 52 vectors) |
| 1 — pack writes detected pak version, UE5 refusal, convert/merge gate, `setup repak --check` | done 0.1.136–0.1.141 |
| 2 — fingerprint cache, `status` / `game updates` / `setup all`, IoStore detection | done 0.1.138–0.1.139 (`imc doctor` deliberately not added) |
| 3a — `ref/uasset-wasm2` UAssetAPI backend, 7 operations, byte-identical roundtrip | done 2026-12-04 (`53bb490`) |
| 3b — `asset_backend` selector, `setup uassetapi`, decision-based gate + engine input | done 0.1.137/0.1.140 (report-only since 0.1.145) |
| 3c — embedded jco bundle, in-process WASI host, no sidecar | done 0.1.142 |
| 3d — `app/ue4`/`app/ue5` split, `--ue5` build switch | done 0.1.143 |
| 4 — live UE5 pak load, IoStore, `data.pak`, Oodle | **open**, blocked on a real UE5 build |

Still open after 3d: **delta-apply** onto the game's asset, a **UE5 `ActorTemplate`**, a real
**UE5.7/5.8 fixture set**, and `.usmap` when a tag is not self-describing. The actionable list is
`ref/UE5_UASSET_BACKLOG.md`.

## Open questions and risks

1. Exact UE5 minor and release date — the post names neither.
2. IoStore or plain paks? World Partition does not require IoStore, but UE5.6+ defaults often use it.
3. Does a loose `_P.pak` still load in the UE5 build?
4. Does the UE5 build keep `data.pak` a JSON table archive?
5. CrystalFerrai upstream: does IcarusModManager 1.3.0 already bundle UAssetAPI 1.1.0 / 5.8 support?
6. Oodle: does the bundled `oo2core_9_win64.dll` still read UE5 chunk paks?
7. Should `modinfo.json` gain an optional `engine` field for 5.7-on-5.8 warnings?
8. Re-cook fidelity without an editor means "the delta applies and the game loads it", not an
   editor-identical cook.
9. UAssetAPI master models 5.8; do not promise 5.8 until a real 5.8 asset round-trips.
10. Rust fork vs .NET sidecar: pick one path, not both without a reason.

## Source

2026-12-05-todos-uasset-engine — the verbatim retired
research log (sections 0–10: commands, sources and measured values).
