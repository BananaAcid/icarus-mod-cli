---
type: entity
area: assets
updated: 2026-12-05
sources: [2026-12-05-uasset-cooking, app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.1.145
---

# Cooked-asset authoring — UAssetAPI, the cook pipeline, patch mechanics

How a CrystalFerrai `Actor`/`AssetCopy` patch is authored upstream, and what `imc` does with that
knowledge. The binding channel rules live in
[scripts and CF](imc-scripts-and-cf.md#crystalferrai-patch-channel-cfp); the convert policy in
[convert assets](imc-convert-assets.md); the library/backend choice in
[UE5 asset backend](imc-ue5-asset-backend.md). This page keeps the upstream *mechanics* and the
author-side workflow.

> [!warning] Two programs, one name
> **CrystalFerrai's IcarusModManager** (the modern `.patch` tool, what `imc` mirrors) is **not**
> Jimk's older "IMM" v2.5.2 (EXMOD only — the classic EXMOD manager). Do not
> conflate their formats.

## UAssetAPI — the library behind it

[CrystalFerrai's manager](https://github.com/CrystalFerrai/IcarusModManager) patches cooked assets
with **[UAssetAPI](https://github.com/atenfyr/UAssetAPI)**, a low-level C# library by atenfyr.

| fact | value |
| --- | --- |
| language / license | C# (.NET) / MIT |
| scope | `.uasset`/`.uexp`/`.ubulk`, UE ~4.13 → 5.7 (`v1.1.0`); `master` models 5.8 |
| model | opens the closed binary format, edits it **logically in memory**, writes a valid binary back |
| GUI companion | [UAssetGUI](https://github.com/atenfyr/UAssetGUI) (inspect/edit by hand) |

It does **not** hex-edit bytes: parsing the Name Map / Export Map into a tree is what makes the
Actor patch possible. `imc`'s own backend is the UAssetAPI-backed `ref/uasset-wasm2`; current
version/ceiling facts are in [UE5 asset backend](imc-ue5-asset-backend.md).

## The author's cook pipeline (upstream, before any patch exists)

Blueprint mods are built in the Unreal Editor, not the mod manager:

1. **Engine** — install the Unreal version Icarus is cooked with (**4.27.2** at capture).
2. **Project** — a **C++ project named exactly `Icarus`** (must match the game's project name), with
   content under `Mods/<YourMod>/` (one actor component is the usual Actor-patch target).
3. **Cook** — *Cook Content for Windows* → `Saved\Cooked\WindowsNoEditor\Icarus\Content`.
4. **Package** — UnrealPak (`Engine\Binaries\Win64\UnrealPak.exe`) with a `response.txt` **outside**
   the mod dir. Mount targets are relative to the game exe, hence the `../../../` prefix:
   ```text
   <project>\Saved\Cooked\WindowsNoEditor\Icarus\Content\Mods\MyMod\*.* ../../../Icarus/Content/Mods/MyMod/*.*
   ```
   ```text
   UnrealPak.exe D:\MyMod\MyMod_P.pak -Create=D:\MyMod\response.txt
   ```
5. **Naming** — the output pak **must end in `_P`** (`MyMod_P.pak`) or the game ignores it; `imc`
   writes the same `<buildName>_P.pak` convention.
6. **Iterate** — edit → re-cook → re-package. A higher-priority mount must also carry the same
   priority for overrides to matter (the load-order quirk the docs note in passing).
7. **Reference mod** — CrystalFerrai's "ExampleMod" (a component injected into the player controller
   to drive the HUD) is linked from the manager's `docs/creating_mods.md`.

## What UAssetAPI does for an `Actor` patch (four steps)

1. **Binary → in-memory tree** — read the Package File Summary, the **Name Map** (string table) and
   the **Export Map** (real data objects); build a named tree, not bytes.
2. **Property override** (`data.properties[]`) — find the actor's data segment, search for the
   property NAME (exact, case-sensitive Unreal type name), overwrite the bytes behind it with the
   new value's encoding. `ObjectProperty` values are full asset paths (blueprint classes only).
3. **Component injection** (`data.components[]`) — the component is new to the asset:
   (a) append its name to the **Name Map**; (b) register its path (it ships in the mod's companion
   `_P.pak`) in the **Import Map**; (c) insert a reference to that import into the actor's data area
   (`ComponentTemplates` / the instance list).
4. **Write-back** — added entries change the size, so **every byte offset in the Package File
   Summary is recalculated**; save a brand-new, well-formed binary, then pack it into a `.pak` the
   game loads at startup. `AssetCopy` reuses the machinery to copy an asset to a new internal
   location, renaming **inside** the asset but not its external references.

## How `imc` maps the patch types

| upstream patch | binary? | `imc` today |
| --- | --- | --- |
| `DataTable` add/remove | no (JSON) | plain object ops → EXMOD rows |
| `DataTable` alter | no (JSON) | row-sandboxed RFC 6902 (`rfc6902`) |
| legacy `Json` (absolute paths) | no (JSON) | whole-table RFC 6902 |
| `Actor` / `AssetCopy` | **yes (`.uasset`)** | **implemented** by `ref/uasset-wasm2` — see the channel rules |
| `*.pak` shipped by the mod | binary pak | joins the build as normal payload (F3 strip) |

> [!warning] Superseded
> The retired note said Actor/AssetCopy "needs an out-of-process helper … NOT achievable with JSON
> tooling; until then ship payload-side only". That was true before the UAssetAPI backend existed.
> Since **0.1.142** the backend is embedded (no sidecar), `integrateActor` writes the pair, and
> `uw_copy_asset` handles `AssetCopy`; `imc convert` and `--merge-uassets` are its callers. The
> current contracts are in [scripts and CF](imc-scripts-and-cf.md) and
> [convert assets](imc-convert-assets.md).

## Node/TypeScript options that predate the backend

- **CLI wrapper (Option A)** — drive a standalone converter through `child_process`, as `imc`
  already does for repak/UnrealPak. [AssetTools](https://github.com/PedroMartinsMenezes/AssetTools)
  round-trips `.uasset` → JSON → `.uasset`. Limitation: the JSON model is an **approximation**, so
  generic round-trips are not reliably byte-faithful for arbitrary cooked assets.
- **JSON round-trip caveat resolved** — the cited atenfyr/UAssetGUI issue #147 was a **syntax
  error** (an engine-version argument passed to `fromjson`, which takes none because the version is
  inside the document). A correctly formed CLI call is byte-coherent with the GUI path.
- **`edge-js` (Option B)** — bind the original `UAssetAPI.dll` into Node/TS in-process, running the
  real Parse/Write machinery. This was the recommended path for a Node host that must touch real
  cooked data.

**The current backend supersedes both:** `ref/uasset-wasm2` is a UAssetAPI-backed WASI/NativeAOT
build embedded in `imc`, so no `edge-js`, no external converter and no JSON approximation. A build
without it refuses the asset instead of shipping a guessed binary; opt in with
`bun run build:bun -- --ue5` (see [UE5 asset backend](imc-ue5-asset-backend.md)).

> [!note] Path correction
> The retired note called the header helper `app\uasset_header_fingerprint.ts`; the file is
> `ref/uasset_header_fingerprint.ts` (unwired). The header-only reader `imc` actually ships is
> `app/engine_gate.ts` / `readUassetHeaderFingerprint`.

## Source

2026-12-05-uasset-cooking — the verbatim retired note
(UAssetAPI facts, cook pipeline, Actor mechanics, Node/TS options and links).
