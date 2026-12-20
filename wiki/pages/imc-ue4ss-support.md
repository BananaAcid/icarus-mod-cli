---
type: synthesis
area: ue4ss
updated: 2026-12-19
sources: [2026-12-17-todos-ue4ss-setup, 2026-12-18-todos-ue4ss]
as-of: 0.2.217
---

# UE4SS support

**Status: `imc setup ue4ss` implemented (0.2.205); UE4SS assets in pack/bundle/extract/repack/deploy
implemented (0.2.206).** This page covers the core: status, install, uninstall and the `setup all`
hook for the pinned UE4SS 4.0.0 core. Component handling (detection, `imc pack --type bundle`, root
`ue4ss/` in containers, extraction normalization, repack side carry, deploy + D2 core check) lives
on [UE4SS assets](imc-ue4ss-assets.md). Installing or removing individual UE4SS mods, archive
classification by a dedicated tool and non-Icarus game profiles are still out of scope (long-form
background design: 2026-12-18-todos-ue4ss).

## Setup command (0.2.205)

`imc setup ue4ss [now] [--force] [--uninstall] [--json]` manages the **UE4SS 4.0.0** core in the
documented v4 layout only:

- `<Win64>/dwmapi.dll` - the proxy loader (written **last** on install, removed **first** on
  uninstall); 279,552 B, SHA-256
  `21FAFB3E49958E2B16721D57D5C1AF3EFCAAAE6D91A430BB6124A67E80F5FB42`.
- `<Win64>/ue4ss/` - `UE4SS.dll` (20,713,984 B), `UE4SS-settings.ini`, `Mods/mods.txt`, built-in
  framework mods; user mods live at `<Win64>/ue4ss/Mods/<Name>/`.

`<Win64>` is derived from `icarus_content_path` (`<game>/Binaries/Win64`) and can be overridden by
the `ue4ss_win64_dir` config key. `ue4ss_core_version` only accepts `"4.0.0"`; any other value
exits `1` and writes nothing. The legacy flat layout (`<Win64>/UE4SS.dll`, `<Win64>/Mods/`) is
detected and reported only: it is never managed, migrated or deleted.

Pinned release: `UE4SS_v4.0.0.zip` from the official `UE4SS-RE/RE-UE4SS` v4.0.0 release, 8,758,673 B,
SHA-256 `251AD0D1381A241750E036F5918CBF2B5D7EC58EBC608CB2DD09D459D0C81E45`. The download is
verified against both size and hash before staging; the installer logs the source line
(`Setup ue4ss: downloading UE4SS 4.0.0 from <url>`) and shows the shared TTY live download progress
block (`Downloading UE4SS 4.0.0 (<total> MB)` + bar/`written/total MB`/speed/elapsed; silent under
`--json`, pipes or `--no-progress`).

### Modes

| invocation | effect |
| --- | --- |
| `imc setup ue4ss` | read-only status block (Win64 dir, state, version + pinned match, managed, proxy/core presence, user mods under `ue4ss/Mods`, log, record, external mod-path overrides, legacy notice, backups) + install/uninstall help (with a blank line above `How to install UE4SS:`); writes nothing; exit `0` (also with unresolved game path, `resolved:false`) |
| `now` | explicit install/repair mode (trigger `cli-now`, `force:false`): download/reuse + verify + stage, back up any existing loader, install/reinstall/repair the pinned core, write marker/record/history; unmanaged/partial v4 files are refused exit `3` (`unmanaged-conflict`, hint `imc setup ue4ss now --force`); exit `0` on success |
| `now --force` | same as `now` but `force:true` (trigger `cli-now`): also backs up and replaces an unmanaged or partial v4 install; exit `0` |
| `--force` | original install mode (trigger `cli-force`, `force:true`): download/reuse + verify + stage, back up any existing loader, install/reinstall/repair the pinned core (also replaces unmanaged/partial after a backup), write marker/record/history; exit `0` |
| `--uninstall` | back up, remove `dwmapi.dll` first, delete only unchanged IMC-owned core files under `ue4ss/` plus marker and record, keep user mods/settings/logs/unknown files; exit `0` (also when nothing is installed); refused when combined with `now` |
| `--force --uninstall` | same as `--uninstall`, but also removes an unmanaged or partial v4 install |

`now` is accepted only on `setup ue4ss` and `setup opencode`; on every other setup target it exits
`1`, and `now --uninstall` is refused (exit `1`). `--force` and `--uninstall` are `setup ue4ss`
only.

### Safety rules

- **Backup first**: every install/uninstall writes the affected loader to
  `<app_temp_dir>/backups/ue4ss-loader/<label>_<stamp>/`; the last 5 per label are kept. A failed
  install rolls back the loader from the backup.
- **Additive install**: existing non-framework mods under `ue4ss/Mods/`, user `mods.txt` entries and
  `UE4SS.log` are kept; a player-modified `UE4SS-settings.ini` is kept and the release default is
  written beside it as `UE4SS-settings.default.ini`. External mod paths
  (`ModsFolderPath`/`ModsFolderPaths`/`ControllingModsTxt`/`UE4SS_MODS_PATHS`) are reported, never
  rewritten.
- **Managed vs unmanaged**: the IMC marker `ue4ss/UE4SS.imc-build.json`, the record
  `<app_temp_dir>/installs/icarus/ue4ss-core.json` and history
  `<app_temp_dir>/installs/history.jsonl` track ownership and file hashes. An unmanaged or partial
  v4 install (proxy/core present without the marker/record) is refused with exit `3`
  (`unmanaged-conflict` on install, `not-managed` on uninstall) until `--force` is passed (bare
  `--force`, `now --force`, or `--force --uninstall`); `now` alone and `--uninstall` alone refuse
  it. Forced operations still back up first. A `ue4ss/` folder containing only user mods/settings
  counts as no install.
- **Atomic writes**: files are staged and written atomically; `dwmapi.dll` is written last and
  removed first so a half-install never activates a broken proxy.
- **Uninstall keeps user files**: unchanged core-owned files only are deleted (hash-checked
  against the record); non-framework user mods, player-modified settings/default files (with a
  warning), `UE4SS.log`, `.dmp` files and unknown files stay. A C++ ABI warning is emitted when a
  managed install of another core version has `dlls/*.dll` user mods.

### Exit codes and JSON

`0` success / status / already absent; `1` usage, download, hash mismatch, layout, IO error,
unsupported `ue4ss_core_version`, `now --uninstall`, `now` on another setup target, or no game
folder on a write; `3` unmanaged safety refusal (`unmanaged-conflict` / `not-managed`). `--json`
streams the setup `steps` document (`{"steps":[` + `{"ok":true,"error":null,"name":"ue4ss"}` row +
closing summary carrying the status fields or the install/uninstall report fields, `target`,
`warnings`); failures close the document with `ok:false`, `error:["abort","<KEY>","<msg>"]`,
`target:"ue4ss"`, `action`, `code` and the exit code above. Full
shapes are listed in `app/COMMANDS.README.md` § setup. `--force` and `--uninstall` are valid only on `setup ue4ss`.

### `setup all`

The `ue4ss` step runs in the chain after the pak tool and before game data. With a resolvable
game folder and nothing installed it installs the pinned core once (trigger `setup-all`); a
matching IMC-managed 4.0.0 install is skipped; an unresolved game folder prints an info line and
does not fail the chain; unmanaged/partial/legacy-only layouts are reported, not rewritten, unless
`--force` is passed.

### Test seam

Tests never hit the network: the env var `IMC_UE4SS_ZIP` points at a local fixture zip whose layout
is validated with the hash check skipped, and `IMC_UE4SS_ZIP_STRICT=1` enforces the pinned size and
SHA-256 for mismatch tests.

## Research decisions (2026-12-03) - historical

> [!warning] Superseded (2026-12-17)
> The "research only" / "never a silent auto-install" status below is superseded by
> [Setup command](#setup-command-02205): `imc setup ue4ss` is implemented and `setup all` installs
> the pinned core when the game folder resolves and nothing is installed (user decision S5/S6). The
> table is kept as the original decision record.

**Status at the time: research only.** No code was written then. The full findings, comparisons
and phased plan live in 2026-12-18-todos-ue4ss; this
section records the durable decisions so a later implementation does not re-litigate them. Verified
against the real mod 377 v1.1.0 archive on 2026-12-03 (archive inspection in TODOS §11).

### Decision record

| Decision | Value | Why |
| --- | --- | --- |
| Scope at the time | research only; implementation deferred | user decision, 2026-12-03 (superseded 2026-12-17) |
| First batch when resumed | Icarus UE4SS (Phase 0–1) | the reference bundle is Icarus mod 377; Palworld adds `~mods`/`LogicMods`/server testing |
| UE4SS dependency | explicit `imc setup ue4ss`; a missing core refuses the UE4SS component and prints the command | no silent DLL writes into the game dir; user decision, 2026-12-03 (superseded by S5/S6 for `setup all` once the game path resolves) |
| Default UE4SS version | v4.0.0 (`ue4ss/` layout); v3.0.1 fallback | v4 is current; old C++ mods are ABI-bound to v3 |
| Enablement | keep an author-shipped `enabled.txt`; otherwise add one `mods.txt` line; never both | mod 377 ships `enabled.txt` |
| File tracking | install manifest under `<app dir>/installs/<game>/` | clean uninstall/update without touching user files |
| Bundle alternatives | exclusive group (one language), `Optional …` default off | mod 377 ships EN + PTBR + optional Stacks; installing all double-defines items |
| Mixed bundles | install the container-root UE4SS folders; never let modbundle expansion drop them | verified: current extraction drops mod 377's three Lua mods |
| Update identity | Nexus file id/version + archive hash, not `.EXMOD` `version`/`author` | mod 377: file version 4 vs EXMOD `1.0.0`; Stacks author is `"AUTHOR"` |

### What changes in imc

- **Reusable:** archive I/O, downloads, Nexus `nmr`, repak pack/unpack, deploy transports, JSON/MCP.
- **Not reusable as-is:** `Icarus/Content`, `Paks/mods`, EXMOD/IMM merge, `data.pak`, content weeks /
  steamcmd, CrystalFerrai/laanp.
- **New:** game profile, mod-type classifier, `ue4ss.ts`, install manifest, `imc setup ue4ss`,
  `imc mods install/remove/verify` (implemented so far: the `setup ue4ss` command and its core
  modules only).

### Non-goals (initially)

IoStore (`.utoc`/`.ucas`), encrypted pak writing, signature bypass, anti-cheat games, native UE plugin
DLLs, Linux UE4SS.

### Sources

External sources (UE4SS v3.0.1/v4.0.0 releases and docs, Palworld modding docs, Nexus mod 377
metadata, repak) are listed in 2026-12-18-todos-ue4ss §12.

## Design record - retired plans

**Assets (2026-12-18, 0.2.206)**: the pack/bundle/extract/repack/deploy half shipped from the retired
`TODOS_UE4SS.md` (verbatim: 2026-12-18-todos-ue4ss); the
rules and divergences (bundle JSON extras, side-component location, attribution warning, remote
reminder) are on [UE4SS assets](imc-ue4ss-assets.md).

### Setup command plan (2026-12-17)

The command shipped from the retired plan `TODOS_ue4ss_setup.md` (verbatim:
2026-12-17-todos-ue4ss-setup); the rules above win
where they differ. Shipped as 0.2.205 (unreleased, uncommitted in this checkout).

- **Grammar**: the plan proposed `[--force] [--uninstall]` (bare = status, `--force` = install/
  replace regardless of ownership). Same-day refinement: `[now] [--force] [--uninstall]`; `now`
  installs/repairs with `force:false` (trigger `cli-now`; unmanaged/partial refused exit `3` with
  hint `imc setup ue4ss now --force`), `now --force` replaces after backup, bare `--force` keeps
  the original install/replace behavior (`force:true`, trigger `cli-force`); `now` is accepted
  only on `setup ue4ss`/`setup opencode`, and `now --uninstall` is refused exit `1`.
- **Status help**: blank line above `How to install UE4SS:`.
- **Download progress**: not in the plan; `acquireReleaseZip()` logs the source line and streams
  the shared TTY progress block (`Downloading UE4SS 4.0.0 (<total> MB)` + bar/bytes/speed/elapsed),
  silent under `--json`/pipes/`--no-progress`.
- **Record/history/backup location**: under `<app_temp_dir>/installs/icarus/ue4ss-core.json`,
  `<app_temp_dir>/installs/history.jsonl` and `<app_temp_dir>/backups/ue4ss-loader/<label>_<stamp>/`
  (last 5 per label) instead of under `app/`, so no generated files land inside `app/`.
- **Test seam**: env `IMC_UE4SS_ZIP` (local release fixture, layout validated, pinned size/hash
  skipped) and `IMC_UE4SS_ZIP_STRICT=1` (enforces the pin for mismatch tests).
- **Status "installed"**: requires the proxy, core `ue4ss/UE4SS.dll` or the IMC marker; a residual
  `ue4ss/` with only user mods/settings counts as no install.
- **Uninstall extras**: reports remaining `ue4ss/` files; unknown extras warned, logs/`.dmp`
  silently kept, user-mod folders skipped, modified settings/`mods.txt` warned; marker removed
  without a record-hash guard.
- **`setup all` verification**: direct `runSetupUe4ss()` imports + chain tests, not a real CLI
  `imc setup all` run (it would touch HKCU and the network).
- **MCP**: `imc_setup` exposes `ue4ss` with `now`/`force`/`uninstall` argv; `now` + `uninstall`
  refused. **Tests**: `test_ue4ss_paths` 49, `test_ue4ss_core` 188, `probe_setup_ue4ss` 73,
  `test_setup_steps` 42, `test_mcp_server` 157, `test_config_descriptions` 113,
  `probe_command_help` 124, golden 27.
