---
type: entity
area: pack
updated: 2026-12-05
sources: [2026-12-05-todos-uasset-engine]
as-of: 0.1.145
---

# Pak-tool readiness — repak, UnrealPak, IoStore

What the pinned pak tool can read/write, and what has to be re-tested when Icarus moves to UE5. The
pack flow's version gate is [here](imc-pack-flow.md#engine-and-pak-gate-01136); the research evidence
is in [engine compatibility research](imc-engine-compat-research.md).

## Pinned tool and format ceiling

`REPAK_VERSION = 'v0.2.3'` is both the `imc` pin and the latest GitHub release (2026-01-02; master
has commits after it, no newer release). It reads/writes up to **V11 (Fnv64BugFix)**; the README
states V11 covers **UE 4.26–5.3**, with later versions "likely supported but untested". Source
`lib.rs` ends its `enum Version` at V11: **no V12 and no IoStore**.

Icarus today is V11, unencrypted, Zlib (`data.pak`) and Oodle/Zlib (`pakchunk0`), so the pin is
current. The pack flow already reads the game's pak version from `repak info` and refuses a version
above `REPAK_MAX_PAK_VERSION` instead of silently writing V11; that rule stays.

## UE5.6+ pak discovery change

repak issues #48/#58 describe a **loading change, not a pak-format change**: in UE5.6+, a game that
uses IoStore may ignore a loose `_P.pak` unless a same-named `.utoc`/`.ucas` pair is present. The
community workaround copies/renames `global.utoc`/`global.ucas` to match the mod pak. repak's
maintainer confirms it is "a change in how the engine finds and loads paks". Issue #61 ("Add 5_8
Support") is engine coverage, not a new pak version.

Icarus currently has no IoStore containers and loads loose paks, so a UE5 port **may** keep working
with plain `_P.pak`s; it may also switch to IoStore/World Partition packaging. **Unknown until the
UE5 build is public** — test live before changing `imc`, and keep the `_P.pak` output until then.

## When a new repak download is needed

Not for the current game. It becomes necessary only if:

1. `imc` bumps `REPAK_VERSION` to a newer release (then `setup repak --force` fetches it);
2. the game's pak version exceeds V11 and `repak info`/`unpack` fails (no V12-capable repak exists);
3. the game moves to IoStore (`.utoc/.ucas`) — then **repak is the wrong tool**, not merely outdated;
   a new IoStore-capable backend (retoc/ZenTools/UnrealPak with IoStore support) must be evaluated and
   the pack/unpack/data/convert paths re-scoped.

Independently of a download, the pak version passed to `repak pack --version` stays an output of
detection, never a hardcoded constant.

## UnrealPak fallback

`config.pak_tool = "unrealpak"` makes UnrealPak primary. If the game moves to UE5, that fallback must
be the **UE5-era UnrealPak**, not the 4.27 one; `imc setup unrealpak` downloads from the configured
`dl_unrealpak` URL, so the URL/version must be updated when the engine changes. The default `repak`
path is unaffected today.

## Live checks at UE5 launch

1. Run `repak info` on every pak and check for `.utoc`/`.ucas`.
2. Extract one stock asset and read its header (engine generation, not just "UE5").
3. Pack a trivial `_P.pak`, deploy it, and verify the game loads it.
4. If IoStore is in play, evaluate retoc/ZenTools/UnrealPak IoStore support and the `_P.utoc/.ucas`
   companion requirement before promising deploy compatibility.
5. Bump `REPAK_VERSION` only if a newer release exists and is needed.

## Source

2026-12-05-todos-uasset-engine — sections 5 and 6.4.
