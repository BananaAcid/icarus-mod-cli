---
type: synthesis
area: ue4ss
updated: 2026-12-14
sources: []
as-of: 0.2.187
---

# UE4SS support — research decisions (2026-12-03)

**Status: research only.** No code is written. The full findings, comparisons and phased plan live
in `TODOS_UE4SS.md`; this page records the durable decisions so a later
implementation does not re-litigate them. Verified against the real mod 377 v1.1.0 archive on
2026-12-03 (archive inspection in TODOS §11).

## Decision record

| Decision | Value | Why |
| --- | --- | --- |
| Scope now | research only; implementation deferred | user decision, 2026-12-03 |
| First batch when resumed | Icarus UE4SS (Phase 0–1) | the reference bundle is Icarus mod 377; Palworld adds `~mods`/`LogicMods`/server testing |
| UE4SS dependency | explicit `imc setup ue4ss`; a missing core refuses the UE4SS component and prints the command | no silent DLL writes into the game dir; user decision, 2026-12-03 |
| Default UE4SS version | v4.0.0 (`ue4ss/` layout); v3.0.1 fallback | v4 is current; old C++ mods are ABI-bound to v3 |
| Enablement | keep an author-shipped `enabled.txt`; otherwise add one `mods.txt` line; never both | mod 377 ships `enabled.txt` |
| File tracking | install manifest under `<app dir>/installs/<game>/` | clean uninstall/update without touching user files |
| Bundle alternatives | exclusive group (one language), `Optional …` default off | mod 377 ships EN + PTBR + optional Stacks; installing all double-defines items |
| Mixed bundles | install the container-root UE4SS folders; never let modbundle expansion drop them | verified: current extraction drops mod 377's three Lua mods |
| Update identity | Nexus file id/version + archive hash, not `.EXMOD` `version`/`author` | mod 377: file version 4 vs EXMOD `1.0.0`; Stacks author is `"AUTHOR"` |

## What changes in imc

- **Reusable:** archive I/O, downloads, Nexus `nmr`, repak pack/unpack, deploy transports, JSON/MCP.
- **Not reusable as-is:** `Icarus/Content`, `Paks/mods`, EXMOD/IMM merge, `data.pak`, content weeks /
  steamcmd, CrystalFerrai/laanp.
- **New:** game profile, mod-type classifier, `ue4ss.ts`, install manifest, `imc setup ue4ss`,
  `imc mods install/remove/verify`.

## Non-goals (initially)

IoStore (`.utoc`/`.ucas`), encrypted pak writing, signature bypass, anti-cheat games, native UE plugin
DLLs, Linux UE4SS.

## Sources

External sources (UE4SS v3.0.1/v4.0.0 releases and docs, Palworld modding docs, Nexus mod 377
metadata, repak) are listed in `TODOS_UE4SS.md` §12.
