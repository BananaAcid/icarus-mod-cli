---
type: synthesis
area: ue4ss
updated: 2026-12-24
sources: [2026-12-17-todos-ue4ss-setup, 2026-12-18-todos-ue4ss, 2026-12-23-todos-ue4ss-rework]
as-of: 0.2.233
---

# UE4SS support

**Status: `imc setup ue4ss` implemented (0.2.205, dynamic-version grammar 0.2.233); UE4SS assets in
pack/bundle/extract/repack/deploy implemented (0.2.206), canonical `ue4ss/Mods/<Name>` and
`--with-ue4ss`/deploy auto-install/readme notice 0.2.233.** This page covers the core: status,
install, pin, uninstall and the `setup all` hook for the UE4SS v4 core. Component handling
(detection, `imc pack`, containers, extraction normalization, repack side carry, deploy + core
auto-install) lives on [UE4SS assets](imc-ue4ss-assets.md). Installing or removing individual
UE4SS mods, archive classification by a dedicated tool and non-Icarus game profiles are still out
of scope (long-form background design: 2026-12-18-todos-ue4ss).

> [!warning] Superseded (0.2.233, rework D-A/D-H/Q4)
> The 0.2.205 "pinned only UE4SS 4.0.0, `[now] [--force] [--uninstall]`" rules below/above are
> reversed: the catalog is **dynamic** (GitHub releases; built-in verified 4.0.0 is only the
> offline/`latest` fallback), no version is pinned by default (`ue4ss_core_version: null` = `latest`),
> and the grammar is `[latest|<version>] [--pin|--unpin] [--force] [--uninstall]`; `now` is no
> longer valid for `ue4ss` (still valid for `setup opencode`). The original 0.2.205 record is kept in
> "Design record" below as history.

## Setup command (0.2.233 grammar)

`imc setup ue4ss [latest|<version>] [--pin|--unpin] [--force] [--uninstall] [--json]` manages the
**UE4SS v4 core** in the documented v4 layout only:

- `<Win64>/dwmapi.dll` - the proxy loader (written **last** on install, removed **first** on
  uninstall).
- `<Win64>/ue4ss/` - `UE4SS.dll`, `UE4SS-settings.ini`, `Mods/mods.txt`, built-in framework mods;
  user mods live at `<Win64>/ue4ss/Mods/<Name>/`.

`<Win64>` is derived from `icarus_content_path` (`<game>/Binaries/Win64`) and can be overridden by
the `ue4ss_win64_dir` config key. The legacy flat layout (`<Win64>/UE4SS.dll`, `<Win64>/Mods/`) is
detected and reported only: it is never managed, migrated or deleted.

**Version catalog (dynamic):** `latest` resolves the GitHub latest release (`/releases/latest`);
`<version>` resolves `/releases/tags/v<version>` (leading `v` accepted, e.g. `4.0.0`/`v4.0.0`). The
built-in verified **4.0.0** release (`UE4SS_RELEASES`, `UE4SS_v4.0.0.zip`, 8,758,673 B, SHA-256
`251AD0D1381A241750E036F5918CBF2B5D7EC58EBC608CB2DD09D459D0C81E45`) is the offline fallback for
`latest`. Built-in releases are size + SHA-256 verified; dynamic releases are layout-validated
(`dwmapi.dll` + `ue4ss/UE4SS.dll`) and their observed SHA-256 is recorded in marker/record.
Unknown versions exit `1` and list the available versions. Downloads reuse the verified
`<app_temp>/downloads/<asset>` cache. The installer logs the source line (`[Setup] [ue4ss]
downloading UE4SS <ver> from <url>` in human mode; `Setup ue4ss: ...` on `--json` stderr) and shows
the shared TTY live download progress block (`Downloading UE4SS
<ver> (<total> MB)` + bar/bytes/speed/elapsed; silent under `--json`, pipes or `--no-progress`).

**Pin store:** `ue4ss_core_version` (config, default `null` = unpinned = `latest`). A pinned version
(e.g. `"4.0.0"`, normalized) is what `setup ue4ss` without an operand, `setup all` and deploy
auto-install install/require. The read-only status reports `pin`, `pinned` (`pin` or `latest`) and
`matches` (true when unpinned, or the installed core matches the pin).

### Modes

| invocation | effect |
| --- | --- |
| `imc setup ue4ss` | read-only status block (Win64 dir, state, version + pin/match, managed, proxy/core presence, user mods under `ue4ss/Mods`, log, record, external mod-path overrides, legacy notice, backups) + install/uninstall help (blank line above `How to install UE4SS:`); writes nothing; exit `0` (also with unresolved game path, `resolved:false`) |
| `latest` / `<version>` | explicit install/repair mode (trigger `cli-install`, `force:false`): resolve/download/reuse + verify + stage, back up any existing loader, install/reinstall/repair that core version (the operand wins over the config pin), write marker/record/history; unmanaged/partial v4 refused exit `3` (`unmanaged-conflict`, hint `imc setup ue4ss latest --force`); exit `0` on success |
| `--force` | install mode with `force:true` (trigger `cli-force`): install/reinstall/repair the requested version (or pinned, else `latest`); also backs up and replaces an unmanaged/partial v4 install; exit `0` |
| `--pin` | install the installed core version (or `latest` when none is installed), then persist the resolved version in `ue4ss_core_version`; exit `0` |
| `<version> --pin` | install that version, then pin the resolved version; exit `0` |
| `--unpin` | clear the pin (`ue4ss_core_version = null`) and install `latest` (or the given version operand) - the old pin never influences the install; with `--uninstall` it clears the pin after a successful removal; exit `0` |
| `--uninstall` | back up, remove `dwmapi.dll` first, delete only unchanged IMC-owned core files under `ue4ss/` plus marker and record, keep user mods/settings/logs/unknown files; exit `0` (also when nothing is installed) |
| `--force --uninstall` | same as `--uninstall`, but also removes an unmanaged/partial v4 install (still keeping non-framework user mods) |

- Grammar refusals (exit `1`): at most one version operand (`latest` or `x.y.z`, leading `v`
  accepted); `now` is invalid for `ue4ss`; `--pin` with `--unpin` or `--uninstall`; a version operand
  with `--uninstall`; `--pin`/`--unpin`/`--force`/`--uninstall` outside `setup ue4ss`. The pin is
  written only after a successful install. `now` stays valid for `setup opencode`.
- "Installed matching" in `setup all` follows the pin when set, else `latest`; `--unpin` on
  `--uninstall` clears the pin only after the removal succeeds.

### Safety rules (unchanged from 0.2.205)

- **Backup first**: every install/uninstall writes the affected loader to
  `<app_temp_dir>/backups/ue4ss-loader/<label>_<stamp>/`; the last 5 per label are kept. A failed
  install rolls back the loader from the backup.
- **Additive install**: existing non-framework mods under `ue4ss/Mods/`, user `mods.txt` entries and
  `UE4SS.log` are kept; a player-modified `UE4SS-settings.ini` is kept and the release default is
  written beside it as `UE4SS-settings.default.ini`. External mod paths
  (`ModsFolderPath`/`ModsFolderPaths`/`ControllingModsTxt`/`UE4SS_MODS_PATHS`) are reported, never
  rewritten.
- **Managed vs unmanaged**: the IMC marker `ue4ss/UE4SS.imc-build.json` (records `asset`, `sha256`,
  `source`), the record `<app_temp_dir>/installs/icarus/ue4ss-core.json` and history
  `<app_temp_dir>/installs/history.jsonl` track ownership and file hashes. An unmanaged or partial
  v4 install (proxy/core present without the marker/record) is refused with exit `3`
  (`unmanaged-conflict` on install, `not-managed` on uninstall) until `--force` is passed; forced
  operations still back up first. A `ue4ss/` folder containing only user mods/settings counts as no
  install.
- **Atomic writes**: files are staged and written atomically; `dwmapi.dll` is written last and
  removed first so a half-install never activates a broken proxy.
- **Uninstall keeps user files**: unchanged core-owned files only are deleted (hash-checked
  against the record); non-framework user mods, player-modified settings/default files (with a
  warning), `UE4SS.log`, `.dmp` files and unknown files stay. A C++ ABI warning is emitted when a
  managed install of another core version has `dlls/*.dll` user mods (changing from a record of
  another core version).

### Exit codes and JSON

`0` success / status / already absent; `1` usage, download, hash mismatch, layout, IO error,
unsupported/unknown version (`unsupported-version`), or no game folder on a write (`no-game-dir`);
`3` unmanaged safety refusal (`unmanaged-conflict` / `not-managed`). `--json` streams the setup
`steps` document (`{"steps":[` + `{"ok":true,"error":null,"name":"ue4ss"}` row + closing summary
carrying the status fields or the install/uninstall report fields, `target`, `warnings`); failures
close the document with `ok:false`, `error:["abort","<KEY>","<msg>"]`, `target:"ue4ss"`, `action`,
`code` and the exit code above. Full shapes are listed in `app/COMMANDS.README.md` § setup.

### `setup all`

The `ue4ss` step runs in the chain after the pak tool and before game data. With a resolvable
game folder and nothing installed it installs the pinned (or `latest`) core once (trigger
`setup-all`); a matching managed install is skipped (re-run is a no-op); an unresolved game folder
prints an info line and does not fail the chain; unmanaged/partial/legacy-only layouts are reported,
not rewritten, unless `--force` is passed.

### Test seam

Tests never hit the network: the env var `IMC_UE4SS_ZIP` points at a local fixture zip (layout
validated, hash checks skipped; also treated as offline) and `IMC_UE4SS_ZIP_STRICT=1` enforces
pinned size and SHA-256; `IMC_UE4SS_OFFLINE` disables GitHub release lookups (uses the built-in
4.0.0 fallback).

## Research decisions (2026-12-03) - historical

> [!warning] Superseded (2026-12-17, 2026-12-23)
> The "research only" / "never a silent auto-install" status below is superseded by the setup
> command and by deploy auto-install (0.2.233, D-G): `setup all` installs the resolved core when
> the game folder resolves and nothing is installed, and `imc deploy` auto-installs/updates the
> core for local game/gameserver targets. The table is kept as the original decision record.

**Status at the time: research only.** No code was written then. The full findings, comparisons
and phased plan live in 2026-12-18-todos-ue4ss; this
section records the durable decisions so a later implementation does not re-litigate them. Verified
against the real mod 377 v1.1.0 archive on 2026-12-03 (archive inspection in TODOS §11).

### Decision record

| Decision | Value | Why |
| --- | --- | --- |
| Scope at the time | research only; implementation deferred | user decision, 2026-12-03 (superseded 2026-12-17) |
| First batch when resumed | Icarus UE4SS (Phase 0–1) | the reference bundle is Icarus mod 377; Palworld adds `~mods`/`LogicMods`/server testing |
| UE4SS dependency | explicit `imc setup ue4ss`; deploy auto-installs for local game targets since 0.2.233 | no silent DLL writes into the game dir; user decision, 2026-12-03 (superseded 2026-12-17/24) |
| Default UE4SS version | v4.0.0 (`ue4ss/` layout); v3.0.1 fallback | v4 is current; old C++ mods are ABI-bound to v3 |
| Enablement | keep an author-shipped `enabled.txt`; otherwise add one `mods.txt` line; never both | mod 377 ships `enabled.txt`; D-J never writes `mods.txt` |
| File tracking | install manifest under `<app temp>/installs/<game>/` | clean uninstall/update without touching user files |
| Bundle alternatives | exclusive group (one language), `Optional …` default off | mod 377 ships EN + PTBR + optional Stacks; installing all double-defines items |
| Mixed bundles | install the container-root UE4SS folders; never let modbundle expansion drop them | verified: current extraction drops mod 377's three Lua mods |
| Update identity | Nexus file id/version + archive hash, not `.EXMOD` `version`/`author` | mod 377: file version 4 vs EXMOD `1.0.0`; Stacks author is `"AUTHOR"` |

### Non-goals (initially)

IoStore (`.utoc`/`.ucas`), encrypted pak writing, signature bypass, anti-cheat games, native UE plugin
DLLs, Linux UE4SS.

### Sources

External sources (UE4SS v3.0.1/v4.0.0 releases and docs, Palworld modding docs, Nexus mod 377
metadata, repak) are listed in 2026-12-18-todos-ue4ss §12.

## Design record - retired plans (historical)

- **Assets (2026-12-18, 0.2.206)**: shipped from the retired `TODOS_UE4SS.md` (verbatim:
  2026-12-18-todos-ue4ss); superseded layouts/core rules
  are marked on [UE4SS assets](imc-ue4ss-assets.md).
- **Setup command plan (2026-12-17, 0.2.205)**: shipped from the retired `TODOS_ue4ss_setup.md`
  (verbatim: 2026-12-17-todos-ue4ss-setup). Its
  grammar `[now] [--force] [--uninstall]`, pinned-4.0.0-only catalog and `now`-based hints were
  replaced by the 0.2.233 rework grammar (above; plan:
  2026-12-23-todos-ue4ss-rework). Durable pieces kept:
  blank line above `How to install UE4SS:`; TTY download progress; record/history/backup under
  `<app_temp_dir>/installs/` and `backups/` (no generated files in `app/`); `IMC_UE4SS_ZIP` /
  `IMC_UE4SS_ZIP_STRICT` test seam; legacy flat layout never managed; `setup all` chain position.

## Related pages

[UE4SS assets](imc-ue4ss-assets.md) · [deploy](imc-deploy.md) · [config store](imc-config-store.md)
