---
type: entity
area: assets
updated: 2026-12-19
sources: [2026-12-04-uassetapi-wasi-guide, 2026-12-05-dotnet10-wasi-guide-2, 2026-12-05-todos-uasset-engine]
as-of: 0.2.212
---

# UE5 asset backend — engine-change readiness

Icarus ships UE4.27.2 today; a UE5 build is announced. The shipped `uasset-wasm` backend is a
pinned UE4.27 Rust fork, so the engine change is a **backend** problem, not a header problem. This
page holds the backend decision and the verified build facts. The gate itself (detect engine,
write the detected pak version, refuse what the backend cannot emit) is documented in
[pack flow](imc-pack-flow.md#engine-and-pak-gate-01136). The condensed research record (trigger,
measured baseline, phases and open questions) is
[engine compatibility research](imc-engine-compat-research.md); its verbatim source is
2026-12-05-todos-uasset-engine.

## Rules

- **No binary header rewriting.** Flipping `FileVersionUE4/UE5` bytes produces an invalid package.
  Only re-serialization/re-cook counts, and the no-editor form of that is a **delta applied onto the
  game's own already-cooked asset**.
- **Never require a UE editor install.** No `UnrealEditor-Cmd.exe`, no `.uproject`, no source content.
- **Target the exact minor** (5.7 / 5.8), never "UE5".
- **Refuse only when the backend cannot emit the game's engine version** — and keep the table/payload
  output when it refuses an asset. The four candidate re-cook approaches and their verdicts are in
  [engine compatibility research](imc-engine-compat-research.md#re-cook-strategies).

## Candidate backends

| backend | reaches | verdict |
| --- | --- | --- |
| shipped Rust `uasset-wasm` (`unreal_asset` fork) | UE4.27 (engine version hardcoded) | fine for today, dead end for UE5 |
| `igoticecream/unreal_asset` fork (Rust) | UE5.3–5.6, `main` still `VER_UE5_6` (checked 2026-12-04) | no 5.7/5.8; not production-viable |
| **UAssetAPI** (C#, MIT) | 5.6/5.7 released (`v1.1.0`); `master` `05910ba` has `VER_UE5_8` = engine 522 / object version 1018, verified compiling and running | the only maintained no-editor library that gets close |
| UE5.8 cooked parsing in UAssetAPI | enums and object versions are in `master`; **no UE5.8 asset exists to prove the cooked path** | wire it, then prove it on the first real 5.8 build |

UAssetAPI's `SetEngineVersion()` only retags the header — it does not translate UE4 export bytes, so
it is a **patching/delta** backend, not a UE4→UE5 converter. That matches the rule above.

## The wasi-wasm question (answered 2026-12-04)

A pasted guide (verbatim in
2026-12-04-uassetapi-wasi-guide) claims .NET 10
builds `wasi-wasm` cleanly and that the failures are configuration mistakes. **The build claim is
correct; the guide is wrong on the SDK detail and silent on the output format.** Reproduced in a
throwaway temp project, no repo changes:

| step | verified result |
| --- | --- |
| SDK | .NET **10.0.404** (installed to a temp dir; system SDK was 9.0.315) |
| workload | `dotnet workload install wasi-experimental` → `microsoft.net.workload.mono.toolchain.current` **10.0.115** |
| `FailBuild` gate | **absent** from the installed manifest — the "not supported in .NET 10" target exists only on the `release/10.0` source branch, not in the shipped manifest |
| wasi-sdk | **25.0** (`WasiApp.targets` `_ExpectedWasiSdkVersion=25.0`), not 33.0 as the guide says |
| `WASI_SDK_PATH` | must end with a separator; unset → `Could not find wasi-sdk` |
| `SelfContained` | not needed once `RuntimeIdentifier=wasi-wasm` resolves the runtime pack |
| publish | succeeds; single-file bundle lands in `bin/<cfg>/net10.0/wasi-wasm/AppBundle/<name>.wasm` |
| output | **2.60 MB, a WASI 0.2 *component*** — magic `00 61 73 6d 0d 00 01 00`, triple `wasm32-unknown-wasip2` (not a preview1 core module) |

### Host matrix for the component

| host | result |
| --- | --- |
| `wasmtime run <file>.wasm` (v51) | **works** — printed the test program's output |
| Node 26 `node:wasi` (`version: "preview1"`) | **fails**: `expected version 01 00 00 00, found 0d 00 01 00` |
| `bun <file>.wasm` | **fails**: `unexpected version number 65549` |
| `jco transpile` → JS + 4 core wasm modules | **works**; `run.run()` executes the guest |
| Bun / Node hosting the `jco` output | **both work**; `imc` ships a minimal in-process WASI host (the full `preview2-shim` starts a worker thread that cannot load from a compiled binary) |

Host versions in play on 2026-12-05: **Bun 1.4.6** (`bun -v`; `package.json` pins
`engines.bun >= 1.4.6`), Node 26, wasmtime v51. The Bun version matters because the embedded-wasm
route leans on `with { type: 'file' }` imports and `bun build --compile` embedding, and because a
Bun-side host for the `jco` output is one of the two candidate shapes below.

Consequence: "one plain `.wasm` that any host runs" is **false for a .NET 10 wasi-wasm build**. The
module is a component, and the JS route ships a transpiled bundle (`wasi-app.js` ≈ 470 KB, three
`.core*.wasm` files, plus the preview2 shim) rather than a single file.

## `ref/uasset-wasm2` — implemented (2026-12-04, `53bb490`)

The backend exists: `ref/uasset-wasm2/` is a UAssetAPI-backed reimplementation with the same seven
operations as `uasset-wasm`. It is a **WASI 0.2 command component** speaking JSON over stdin/stdout
(with `--loop` for NDJSON), and the same sources build as a NativeAOT sidecar. The old `uw_*`
pointer ABI is **not what this artifact exports** — it is a WIT-free command component, so parity is
per **operation**, not per symbol. That is a property of this build shape, not a .NET limitation; see
[raw-pointer ABI](#raw-pointer-abi-artifact-property-not-platform-impossibility) below.

| `uasset-wasm` | `uasset-wasm2` | verified on the UE4.27 template |
| --- | --- | --- |
| `uw_probe` | `probe` | 34 names / 11 imports / 7 exports |
| `uw_asset_json` | `assetJson` | names, imports, exports, properties, header |
| `uw_roundtrip` | `roundtrip` | `identical: true` (2799 B; patched actors too) |
| `uw_engine_version` | `engineVersion` | `legacy=-7`, `ue4=0`, `optimized`, `UNKNOWN` engine |
| `uw_props` | `props` | export text |
| `uw_integrate_actor` | `integrateActor` | 5 property types + 1 component: 7→9 exports, 11→15 imports |
| `uw_copy_asset` | `copyAsset` | name map rewritten to `CopiedComponent*` |
| — | `version`, `help` | build identity / usage; need no asset |

`introducedBy` is no longer a parity gap: UAssetAPI's custom-version enums carry
`[Introduced(EngineVersion…)]`, so the header report reads them by reflection and matches the Rust
backend. The other earlier blockers are resolved in the table below.

Two implementation traps worth remembering, because they look like parser bugs and are not:

- **Name interning before serialization.** UAssetAPI refuses to grow the name map while writing, so
  the first property of a type the asset never used (the first `BoolProperty`) fails with *"Attempt
  to add name to name map during serialization"*. Every `PropertyType` / `StructType` / `ArrayType`
  / `None` must be interned first.
- **FNames do not survive a cross-asset clone.** Cloned template exports carry template name-map
  indices, which are meaningless in the target asset; each FName is re-interned by content and
  number before the export is appended.

Delivery is `install_dependencies.ps1` (SDK 10.0.404 + `wasi-experimental` 10.0.115 + wasi-sdk 25.0 +
a UAssetAPI clone into `.tooling/`), `build.ps1` (`-Target wasi|native`), a README, and
`host/uasset_wasm2.ts` (a Bun/Node adapter with the same exports as `app/ue4/uasset_wasm.ts`).
`install_dependencies.ps1` runs end to end and `build.ps1` emits a **13,145,895 B** component
(`00 61 73 6d 0d 00 01 00`); the Bun adapter passes every op on both a native build and the component.

Host facts the scripts encode:

- **wasmtime needs `-S http=y`** — the .NET 10 component always imports `wasi:http@0.2.0`, even
  though it never makes a request.
- **Dash-prefixed CLI args never reach `Main`** inside the component (`--version` → *Unsupported
  command line option*), hence the `version`/`help` ops; the NativeAOT sidecar still accepts them.
- **`dotnet publish -o <dir>` yields the unbundled layout**; the single-file component is only in
  `bin/<cfg>/net10.0/wasi-wasm/AppBundle/`, so `build.ps1` omits `-o`.
- **Windows absolute paths do not exist in the guest** (`/C:\…` → `IO_PathNotFound`); the adapter
  sends base64, and shell users need `--dir` + a relative path.
- **Unversioned cooks report `UNKNOWN`** from `engineVersionOfBytes`; the assumed engine is
  `parseEngineVersion`. Native non-AOT builds need `.tooling/env.ps1` (SDK 10), not MSVC; NativeAOT
  still needs the MSVC C++ toolchain.

Still open: **delta-apply**, a **UE5 `ActorTemplate`**, a **real UE5 fixture**, and `.usmap` when
needed. The `imc` wiring landed in 0.1.137 (below); the cached engine fingerprint in 0.1.138. The
actionable list is `ref/UE5_UASSET_BACKLOG.md`.

## Second .NET 10 guide (2026-12-05) — recipe vs the build we have

A second pasted guide (2026-12-05-dotnet10-wasi-guide-2)
adds trimming roots, an AOT switch and a raw-pointer ABI sketch. Checked against
`ref/uasset-wasm2/src/UassetWasm2/UassetWasm2.csproj` and the built artifact:

| guide claim | what the repo does / measures |
| --- | --- |
| `<WasmSingleFileBundle>true</WasmSingleFileBundle>` | already set |
| `PublishTrimmed` + `TrimMode partial` | already set for `wasi-wasm`; `TrimmerRootAssembly` keeps **UAssetAPI, Newtonsoft.Json and ZstdSharp** — broader than the guide's two-entry XML descriptor, and no `TrimmerRootDescriptor.xml` is needed |
| `<RunAOTCompilation>true</RunAOTCompilation>` | **not set**. The verified build is the Mono-interpreter shape; AOT is untested here, grows the artifact and is not a prerequisite for reflection to work |
| `<AllowUnsafeBlocks>` | not needed — the JSON-over-stdio protocol never marshals pointers |
| `PackageReference UAssetAPI 1.1.0` | deliberately a ProjectReference to the vendored `master` clone: the package stops at UE 5.7, `master` models 5.8 |
| single `.wasm` "15–30 MB" | measured **13,145,895 B** for the full backend (same order; the earlier 2.60 MB figure was a hello-world probe) |
| `.usmap` passed as a second pointer | the backend takes an optional `--usmap`/`usmap` base64 path instead, and needs none for self-describing tags (verified on the UE4.27 template) |

One premise is unsupported by our evidence: the guide says AOT must fail because UAssetAPI and
Newtonsoft.Json use `Reflection.Emit`. The repo's **NativeAOT native** sidecar forbids
`Reflection.Emit` by design and still passes all seven operations byte-identically, so those
libraries fall back to non-emit reflection. Whether the Mono wasi runtime enables
`Reflection.Emit` is a runtime property (`RuntimeFeature.IsDynamicCodeSupported`), not something the
guide demonstrates.

### Raw-pointer ABI: artifact property, not platform impossibility

The earlier sentence "a .NET 10 component has no stable raw-pointer ABI" was too strong. Checked on
2026-12-05 against the component-model spec, the .NET WASI documentation and the built artifact:

- **A component interface cannot carry pointers.** The component model is shared-nothing: WIT has no
  pointer type, and the canonical ABI copies `list<u8>`/`string` values across the boundary
  ([CanonicalABI.md](https://github.com/WebAssembly/component-model/blob/main/design/mvp/CanonicalABI.md);
  Bytecode Alliance: "WIT interfaces do not support passing pointers"; the
  [component-model .NET page](https://component-model.bytecodealliance.org/language-support/building-a-simple-component/csharp.html)
  and VS Code's write-up both say low-level C-style pointers are unsupported). The guide's
  `wasm_alloc`/`int*` sketch therefore cannot be the *component* interface.
- **Since .NET 9 Preview 7 the WASI workload emits preview-2 components only.** The .NET team:
  "We switched to WASI preview 2 and component model ... We don't plan to support preview 1 or
  WASIX" ([dotnet/runtime #65895](https://github.com/dotnet/runtime/issues/65895)). The built
  artifact matches: it exports `wasi:cli/run` and imports `wasi:cli`, `wasi:http`,
  `wasi:filesystem`, `wasi:io`, with **no** `uw_*`/`wasm_alloc` symbols.
- **A raw-pointer *core module* is a different build shape.** `[UnmanagedCallersOnly(EntryPoint=…)]`
  exports are documented for `browser-wasm` **library** builds (NativeAOT-LLVM:
  `OutputType=library` + `-sEXPORTED_RUNTIME_METHODS=cwrap`), and dotnet/runtime tracks wasi
  core-module exports separately (#113868 closed; #96853 "incorrect wasm export types"). Producing
  one from this codebase needs a core-module target or extracting the component's inner core module
  and supplying the WASI shim — neither is built or tested here.
- **"`wasi-wasm` is a preview1 core module" is false for .NET 10.** The WASI runtime switched to
  preview 2 in [dotnet/runtime #104683](https://github.com/dotnet/runtime/pull/104683) (merged
  2024-07-12), and the measured artifact confirms it. A non-component output is an **open request**
  for NativeAOT-LLVM ([runtimelab #3144](https://github.com/dotnet/runtimelab/issues/3144), still
  open), and the Bytecode Alliance lists C# support as *components, WASI 0.2*
  ([language support](https://wasi.dev/languages)). So the core-vs-component distinction is real,
  but it does not apply to the .NET binary we build today. Even a .NET core module would import
  `wasi_snapshot_preview1` syscalls (not zero-import like the Rust module), so it could not be
  dropped in without a preview1 shim.

So **do not assume** a raw-pointer ABI when integrating today's artifact, and do not record it as
impossible: the component model is a packaging choice, not a .NET limitation.

Either way the distribution question is answered: a zero-import core module can be embedded with
`with { type: 'file' }` like the Rust module, and the `jco` output of a component can be embedded
the same way (the generated JS plus its core modules are `$bunfs` entries in a compiled `imc`). The
component route no longer needs `wasmtime` or a sidecar; see
[Embedded wasm build](#embedded-wasm-build-01142).

## imc wiring (0.1.137)

`config.asset_backend` picks the backend for every cooked-asset operation: `"wasm"` (default, the
shipped UE4.27 module) or `"uassetapi"` (UAssetAPI, embedded or sidecar). `app/uasset_backend.ts` is
the only selector — it loads `app/ue5/uasset_wasm2.ts` by default, pins an explicitly configured sidecar
path (`UASSET_WASM2_BIN`, a PATH lookup, or the deployed `<app temp>/uasset-wasm2/`) when one exists,
and exposes the capability the gate reasons with. `app/engine_gate.ts` holds a mutable *active*
backend so `evaluateEngineSupport` answers from what is actually loaded; the default stays the
shipped backend, so a stock install behaves exactly as before.

`imc setup uassetapi` is report-only: it prints the cooked-asset backend this build can use
(`{"op":"version"}` in-process, exit `0`; exit `3` when the build has none, with the
`builder/build_bun.mjs --ue5` rebuild named in the error). It installs and builds nothing. `setup all`
runs it as an informational step — a compiled build without the bundle is still a usable install, so
a missing backend does not fail the run (an explicit `setup uassetapi` still exits `3`). A native
sidecar (`UASSET_WASM2_BIN`, a file under the app temp, a dev checkout's `dist`, or a PATH hit) is
discovered and reported, but never built by this command. `imc status` reports the selection offline
(`Asset backend:` / `uasset-wasm2:` lines, `assetBackend` in `--json`), including `maxEngine`
(`UE4.27` vs `UE5.7`).

Two boundaries worth keeping: the `.wasm` component is **not** an imc discovery candidate (the
component needs a host, so imc embeds the transpiled bundle and only recognizes a native sidecar when
one is explicitly placed or pointed at), and `ENGINE_CAPS.uassetApi.maxMinor` stays **7** (5.8 enums
exist, but no real 5.8 cooked asset proves the path).

Verified in 0.1.137: `tsc`/`-h` clean, `status` text+JSON, `-c {"asset_backend":"uassetapi"}`, an
unknown value falls back to `wasm` with a warning, `setup uassetapi` exit `3`/`0`, `test_engine_gate`
52/52, `test_mcp_server` 107/107, `probe_command_help` 77/77, golden 26/26.

## Embedded wasm build (0.1.142)

`imc` no longer needs a sidecar for the UE5 backend. `ref/uasset-wasm2/tools/sync-jco.mjs` runs
`jco transpile --instantiation sync --no-typescript` on `dist/UassetWasm2.wasm` and copies the
generated JS plus four core modules into `app/ue5/uasset_wasm2/` (5 files, 13,885,850 B; committed
because release builds must not need dotnet or jco). `app/ue5/uasset_wasm2.ts` imports every core module
with `with { type: 'file' }`, compiles each `WebAssembly.Module` once per process and instantiates a
fresh component per request with memory-backed stdio; `bun build --compile` embeds the files as
`$bunfs` entries, so there is no extraction and no `setup`.

Three host details are load-bearing:

- **No `@bytecodealliance/preview2-shim`.** Its ESM entry starts an I/O worker from
  `new URL('./worker-thread.bundle.js', import.meta.url)`, which does not exist inside a compiled
  binary (the guest still ran, then the worker crashed the process at exit). The adapter implements
  only the imported surface: `wasi:cli` stdio/env/exit, clocks, random, `io/poll`
  (`{Pollable, poll}`), `io/streams` base classes, and empty stubs for filesystem/http/sockets.
- **Streams must subclass the classes the bindings imported.** The generated code checks
  `instanceof InputStream`/`OutputStream` and copies resources with
  `Object.create(InputStream.prototype)`, so duck typing is not enough.
- **argv is `['uasset-wasm2']`.** .NET rejects dash-prefixed argv before `Main` and indexes
  argv[0]; `[]` aborts as well. The guest reads its request from stdin, so only a neutral program
  name is passed and the host env is never exposed.

Selection: embedded is the default for `config.asset_backend="uassetapi"`; an explicitly configured
sidecar (`UASSET_WASM2_BIN`, a file under the app temp, or a PATH hit) still wins for development.
`imc status` prints `embedded` and `assetBackend.path` stays `null`; no JSON field was added.
`setup uassetapi` reports the embedded identity (or the discovered sidecar) and builds nothing.

Proof: `tests/ue5/probe_uasset_wasm2_embed.mjs` is an always-on identity/selector test plus
probe/assetJson/engineVersion/roundtrip on a fixture when present. On
`temp/asset_fixtures/.../BP_IcarusGameMode` the embedded path reports 1400 names / 875 imports / 70
exports (~0.9 s), `assetJson` (~3.8 s) and a byte-identical roundtrip (~1.1 s), both from source and
from a `bun build --compile` binary. Version 0.1.142, `tsc`/`-h` clean.

## Split and build switch (0.1.143)

The two backends now live in their own directories: `app/ue4/` (`uasset_wasm.ts` + the 2.5 MB
`uasset_wasm.wasm`, always compiled) and `app/ue5/` (`uasset_wasm2.ts` + the jco bundle). The
selector `app/uasset_backend.ts` keeps one import path per backend; UE4- and UE5-specific tests moved
to `tests/ue4/` and `tests/ue5/` (the shared engine-gate/fingerprint/pak gates stay at `tests/`).

The UE5 bundle is **build-optional**. `builder/build_bun.mjs` injects the build-time define
`process.env.IMC_UE5="0"` unless `--ue5` is passed; the guarded
`import('./ue5/uasset_wasm2.ts')` then becomes dead code and Bun drops the bundle and its four wasm
payloads. Because it is a `--define`, a compiled binary cannot re-enable it at runtime. Measured on
Bun 1.4.6 with the AOT builder: **62.7 MB** without UE5, **83.0 MB** with `--ue5` (the bundle costs
~20 MB in the compressed executable). A plain `bun build imc.ts --compile` without the define still
embeds it.

Source runs default to enabled (`IMC_UE5 ?? '1'`), so `config.asset_backend="uassetapi"` works while
developing. `EMBEDDED_UE5_ENABLED` is exported for `status`/`setup` messaging; a build compiled
without the bundle answers `setup uassetapi` with exit `3` and a `--ue5` rebuild hint (inside
`setup all` it is informational and does not fail the run), and an explicit `UASSET_WASM2_BIN`
sidecar still works. `tsc`/`-h` clean; the command golden is re-pinned for the help-text change.

## Engine fingerprint (0.1.138)

`app/engine_fingerprint.ts` answers "what engine and pak format is this install?" once per game build
and caches it at `<app temp>/engine_fingerprint.json`. `imc status` reads the cache, so a normal run
adds no probe; the first run after a build change does one `repak info` and reads **one stock
`.uasset` header** (the smallest `pakchunk0*.pak`, first entry via `repak list` + `repak get`, only
the first 64 KiB; the child is killed after the header). Sources, in priority order:

1. **Build identity** - appmanifest buildid + `Icarus/Config/version.json` (`3.0.39`, changelist).
2. **Engine generation** - the asset header's `legacyFileVersion` (`-7` = UE4, `<= -8` = UE5). An
   unversioned cook carries no minor, so `minorKnown` stays `false`; the minor is **never** inferred
   from the build id.
3. **Pak container** - `repak info` (version, `version major`, compression, encryption) plus a
   `.utoc`/`.ucas` scan for IoStore.
4. **No evidence** - `unknown`, with the backend defaults, never a false "incompatible" warning.

The cache is invalidated by buildid; without a buildid it falls back to the game version, and with
neither it is discarded rather than trusted. A transient miss (game moved, repak missing) is
reported but **not cached** — the buildid is still valid, so caching `unknown` would mask the next
healthy probe. `fingerprintDecision` returns one verdict: **IoStore**
and a pak version above repak's ceiling are `refuse` (no shipped backend can read/write them), then
the engine's `recook`/`ok`/`unknown` from the selected backend. `imc status` prints `Engine:`,
`Game version:`, `Game paks:`, `Engine gate:` and exposes the same record as `.engine` in `--json`.
No new command was added - `status` already had the backend line, so the fingerprint rides there
rather than in an `imc doctor`.

0.1.139 extends the same record to the other two surfaces that already report build identity:
`imc game updates` ends its text report with the four lines and adds top-level `engine` to `--json`,
and `setup all` adds `engine` to its final JSON summary line and prints the lines when a game is configured. Both use
the one cache, so no extra probe after the first `status` run per build.

Verified on the real install: `UE4 (unversioned cook, legacy=-7)`, `3.0.39 (changelist 161024),
build 27051540`, `V11 (Fnv64BugFix), Zlib, no IoStore`, verdict `ok`; first run 0.49 s, second run
reuses the cache; an empty/bogus content path reports `unknown` and exits `0` without writing the
cache; `test_engine_fingerprint` 75/75.

## Engine input to the backend (0.1.140)

The shipped wasm module compiles `VER_UE4_27` in, so it takes no engine input. The optional UAssetAPI
sidecar does: `app/uasset_backend.ts` exports `backendEngineName` and `configureAssetBackendEngine`,
which set `UASSET_WASM2_ENGINE` (`VER_UE4_27`, `VER_UE5_7`, …) from the detected generation. A known
generation with an unknown minor (an unversioned cook) uses the backend's ceiling; the gate still
refuses a known-newer minor. A null engine leaves the adapter default and never clears a user
override. The gate is now **decision-based** rather than "is it UE5?": pack, convert and the merge
game base call `evaluateEngineSupport` and proceed when the active backend returns `recook` (UAssetAPI
on a UE5 asset), still refusing for the wasm backend. `imc status`, `game updates`, pack/convert
`--json` and a game-target `deploy --json` carry the same `engine` object; a `refuse` verdict also
adds a pack `warnings` entry. IoStore is handled explicitly: `setup data`/pack/merge refuse to
extract, while `imc data` still lists and warns (`warnings` in `--json` only when `.utoc`/`.ucas`
exist). `setup repak --check` is a read-only pin check (exit `0` match, `3` missing/mismatch) and
`--force` re-downloads. No real UE5 asset proves the recook path yet.

## Blocker status

| earlier blocker | status |
| --- | --- |
| `.usmap` mandatory before any asset work | **Overstated.** Not needed for self-describing tags; optional `--usmap` supported. |
| `Actor` integrator must be ported to C# | **Done** — `ActorIntegrator.cs` + embedded `ActorTemplate.bin`. |
| UAssetAPI is not pure managed (`Pak/RePak.cs`) | **Not on the path** — byte-in/byte-out host. |
| 5.8 needs a vendored PR | **No longer** — `master` models 5.8; unproven only against a real 5.8 asset. |

## Open decision: distribution shape

Both shapes are now proven *possible*; the choice is about shipping cost, not feasibility.

| shape | pros | cons |
| --- | --- | --- |
| **NativeAOT `imc-uasset` per RID** (a sidecar, like `repak`) | one self-contained binary, no .NET install, official support, fast startup, trivial JSON protocol | one build per OS/arch; a **separate exe** the user must fetch; no "wasm" purity |
| **wasi-wasm component + `jco transpile`** | one component, cross-platform, runs under Bun/Node | build-time `jco` step, ships JS + 3 core wasm + preview2 shim, Mono interpreter startup, `.NET 11` regressions to dodge |
| **jco bundle embedded in the `imc` exe** (shipped 0.1.142) | one `imc` binary, no download, no sidecar exe — the "single binary" goal | +≈13 MB per exe and a build-time transpile step; embedded files are `$bunfs` entries; Mono startup per call |

Decision (resolved 0.1.142): the **embedded `jco` bundle** is the shipped shape, matching the user's
preference for **no extra exe**. The NativeAOT sidecar remains a developer override
(`UASSET_WASM2_BIN` / a file under the app temp), not the distribution. A .NET **core-module** build
(the shape that *could* export `wasm_alloc`) is not a fourth choice today — it is an open upstream
request, not a csproj switch, and would still need a preview1 shim; see
[raw-pointer ABI](#raw-pointer-abi-artifact-property-not-platform-impossibility).

### What the pointer shape would and wouldn't buy (unmeasured)

- **No extraction either way.** `with { type: 'file' }` resolves to a real path under `bun imc.ts`
  and to an embedded `$bunfs` entry in a compiled `imc`; `app/ue4/uasset_wasm.ts` then reads the bytes
  and instantiates once per process. A .NET core module would embed the same way. "Runs from the
  binary without unpacking" is **not** a pointer-shape advantage over a `jco` bundle, which can also
  be embedded and instantiated from bytes.
- **Spawn removal is the first real win** — but it is not unique to pointers: today's adapter spawns
  `wasmtime` per operation, while both `jco`-in-Bun and a core module run in-process.
- **Serialization:** raw pointer copies versus JSON/base64 over stdio — worth it for multi-MB
  `.uasset` roundtrips, negligible for the 34-name header probes.
- **Compute speed is unknown, not automatically better.** `wasmtime` JITs with Cranelift; Bun runs
  wasm in JavaScriptCore. The Mono interpreter dominates either way unless `RunAOTCompilation` is
  enabled (untested here, and larger). Measure cold start, per-op latency and roundtrip before
  assuming a win.
- **The price of in-process:** a core module still imports `wasi_snapshot_preview1`, so Bun needs an
  import shim, and shared `alloc`/`free` state means leaks or a crash take down `imc`; a spawned
  process is crash-isolated.

## Build checklist (either shape)

- `global.json` pins the **.NET 10** SDK (`rollForward: latestFeature`) so a .NET 11 SDK cannot hijack
  the build; set `SelfContained=true` if targeting `net10.0` from an .NET 11 SDK.
- `WASI_SDK_PATH` → wasi-sdk **25.0** with a trailing separator (wasi-wasm only).
- `PublishTrimmed` + `InvariantGlobalization` + `TrimmerRootAssembly` for `UAssetAPI` and
  `Newtonsoft.Json` (reflection is used for property types).
- Vendor UAssetAPI `master` (it already models 5.8), not the NuGet package (`v1.1.0` stops at 5.7).
- Keep the MIT license + third-party notices in the release archive (see
  [build and versioning](imc-build-and-versioning.md#third-party-notices-binding-2026-12-03)).
