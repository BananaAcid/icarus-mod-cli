---
type: entity
area: deploy
updated: 2026-12-20
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-18-todos-ue4ss, 2026-12-18-todos-ue4ss-fixes, 2026-12-19-json-layout-spec, 2026-12-19-json-layout-spec-extension]
as-of: 0.2.231
---

# imc deploy (upload/copy without repacking)

`imc deploy [<mod> ...] [--target [<target>] ...] [--compress [7z|zip]] [--withpath] [--name <base>] [--readme [<template>]] [--readme-detailed]`
moves **already-built** artifacts (`.pak` files and/or UE4SS component folders) to a folder or
remote host. It never packs, merges or touches the game-data path; the pack flow's `--deploy` flag
stays the copy-after-build shortcut. Since 0.2.206 a pure-UE4SS artifact (no `.pak`) is valid and
components deploy to `ue4ss/Mods/<Name>/` with a core check (see
[UE4SS components](#ue4ss-components-02206-02207) and [UE4SS assets](imc-ue4ss-assets.md)). Since
0.2.207 `--withpath` works with or without `--compress` (see the
[layout matrix](#deploy-layout-matrix-02207)), local component deploys mirror-prune stale files,
and inner archives with no deployable content are warned about instead of silently skipped.

## Grammar

- The `deploy` keyword is consumed only as the command head; every non-flag token after it is a
  `<mod>` operand. `--target`, `--compress`, `--withpath`, `--name`, `--readme` and
  `--readme-detailed` are deploy-only: on any other surface they are refused, as are
  pack/mods/setup/convert flags and `--modlist`.
- `--readme` is context-sensitive: after `imc deploy` it means "also upload the readme"; elsewhere
  `--readme`/`-r` stays the read-only display flag.
- `--target` is repeatable and its value is optional. A non-flag token immediately after
  `--target` is its value, so put `<mod>` operands **before** the target list.
- A bare `--target` (or no `--target` at all) means the configured game mods dir. An unconfigured
  game path is a hard error, never a silent copy into the app checkout.
- `--compress` accepts `7z` or `zip`; bare `--compress` is `auto` (7z when available, else zip).
- `--secure` (deploy only) keeps ftp/ftps certificate verification on. The default **trusts** the
  server certificate, because mod servers commonly use self-signed or expired certs and a strict
  curl would abort the upload; the TLS session still encrypts the credentials.
- `--withpath` is valid with or without `--compress` (it changes the target/archive layout only;
  see the [layout matrix](#deploy-layout-matrix-02207)).
- `--name` applies to one artifact: it is rejected with several `<mod>` operands, and at runtime
  with an artifact that contains more than one `.pak`.

## Resolution order (one artifact per `<mod>`)

1. A typed path: a `.pak`, a folder containing `.pak`s, or an archive whose payload contains one
   (a packed container or `.bundle.zip` is unpacked to a temp dir; components come from the recipe
   or the detector).
2. `pak_output_dir` (repacked), plus the build's side `ue4ss/` components.
3. `extracted_dir` - valid when the matching folder contains a `.pak` **or** UE4SS components
   (`ue4ss/<Name>/`, `.imc-import.json` first).
4. `downloads_dir` - a direct `.pak` first; a downloaded `.EXMODZ`/`.zip`/`.bundle.zip` is unpacked
   to a temp folder to find its `.pak`s and components (unpacking, not repacking).
5. An online `mods download` through the injected host callback.

Zero paks with components present is a valid pure-UE4SS artifact; zero of both is the existing "no
artifact" error. With no `<mod>`, deploy takes the newest `.pak` in `pak_output_dir` (the "last
repacked mod").
Several equally-good local candidates are listed and the mod fails; deploy never silently picks
one. A readme is paired with the first `.pak` and uploaded as `<pak file name>.readme.md`.

**Skipped inner archives (0.2.207, WP-5):** when a container/`.bundle.zip` is unpacked, every inner
archive that yields no `.pak` and no UE4SS component (e.g. a spec/data-only `.EXMODZ` or
`.patch.zip`, or an inner archive that could not be unpacked) is recorded. The root paks/components
still deploy, deploy never repacks, and one human warning per artifact is printed on stderr
(`Deploy: WARNING: <mod>: skipped inner archive(s) with no deployable .pak or UE4SS component
(deploy never repacks): ...`). JSON `mods[].skippedArchives` lists the basenames (deduplicated,
deterministic order) only when non-empty; the top-level archive itself is never recorded as skipped
and a top-level archive with no paks/components keeps the existing resolution failure. `ok`/exit
semantics are unchanged (attempted uploads still decide `0`/`1`/`2`).

## Targets and transports

| target | transport |
| --- | --- |
| local folder, `file://` | `fs.copyFile` after creating the folder |
| `ftp://`, `ftps://`, `dav://`, `davs://` | native `curl` upload (`--ftp-create-dirs`; `dav`/`davs` become `http`/`https` PUT); `ftps` retries explicit AUTH TLS natively after the implicit attempt; `duck` is the fallback |
| `ssh://`, `scp://`, `sftp://` | `ssh` mkdir + `scp`; `sftp -b` is the fallback when `scp` is absent |
| every other scheme (`s3:`, `b2:`, `azure:`, `smb:`, ...) | Cyberduck CLI (`duck`) |

`ftps://` is ambiguous: curl reads it as **implicit** TLS (the port-990 style), while Cyberduck
reads it as **explicit** AUTH TLS (usually port 21 or another port). Deploy keeps curl's implicit
attempt first and, when it fails, retries natively with `ftp://` + `--ssl-reqd` (same host, path
and credentials) before any fallback - so one `ftps://host:port/path` target covers both servers.
Certificate verification is **off by default** for ftp/ftps (`curl --insecure`); `--secure` turns
it back on for a server with a trusted, current certificate.
`duck`, the fallback, is invoked as `duck -y -e overwrite --upload <url> <file>` (`-y` answers the
expired-certificate prompt and is omitted with `--secure`; `-e overwrite` must precede `--upload`,
which itself takes the two path arguments). Cyberduck exits `0` even after printing
"Transfer incomplete", so only an exit `0` plus an "Upload complete" line (and no failure line)
counts as success.

`ftp/ftps` fall back to `duck` when curl fails, not only `dav/davs`. The reason is Windows Schannel:
curl's Schannel backend cannot resume the TLS session on the data connection, and FileZilla Server
(and others) reject such transfers with `425 ... TLS session of data connection not resumed`. The
Java-based Cyberduck resumes correctly, so it is the working transport for those servers.

`dav`/`davs` also fall back to `duck` when curl fails or is absent. Other schemes require `duck` and
fail with an install hint otherwise. `imc setup duckcli` only detects `duck` and prints install
instructions - like `setup opencode`, it never installs anything and always exits `0`.

## UE4SS components (0.2.206, 0.2.207)

- Copy keeps `enabled.txt`, `config.lua`, `config.default.lua`, assets and READMEs; on update an
  existing player `config.lua` is **kept** while the source `config.default.lua` is refreshed.
  Loader/framework files are never copied. Deploy never edits `mods.txt`; a component without
  `enabled.txt` prints the `add "<Name> : 1" to <mods.txt>` info line. A component with
  `dlls/*.dll` warns `restart the game`.
- **Root-component folder/archive (0.2.231):** a local folder that directly contains `Scripts/*.lua`
  and/or `dlls/*.dll` resolves as one component named by the folder basename (the folder itself is
  the component; the source is never mutated), and an archive whose extracted root is such a
  component resolves as one component named from the archive stem without IMM `_P`/version/week
  suffixes (e.g. `DllPkgMod_P.zip` → `ue4ss/DllPkgMod/`). Excluded basenames (`data`, `_imc`,
  `ue4ss`, `ue4ss mods`, `UE4SS_SDK_Backends`, framework mods) and loader files are never
  deployed. See [UE4SS assets](imc-ue4ss-assets.md#component-detection).
- **Mirror prune (0.2.207, WP-6):** a **local** component deploy makes `<Mods>/<Name>/` match the
  source component: shipped files are copied/overwritten, files and empty subfolders the source no
  longer ships are deleted, and every removal is logged (`Deploy: UE4SS <Name>: removed <N> stale
  file(s): <rel>, ...`). A destination `config.lua` is **never pruned** (even when the source ships
  none); a stale `config.default.lua` is removed. `Mods/` root, `mods.txt`, other mods and the core
  are untouched; remote uploads have no prune. JSON `ue4ss[].removed` lists removed forward-slash
  relative paths sorted, only when non-empty; copy returns `{target, files, keptPlayerConfig,
  removed}` (`CopyComponentResult`).
- **Core check (D2)**: only when components are carried, on local targets. Deploy never installs or
  edits the core; it still copies the folders and prints exactly one core line: info
  `UE4SS enabled (<ver>)` when the core is installed and managed (also `installed+legacy`/managed,
  D-FIX-9 clarification); warn
  `UE4SS is installed but not managed by imc - run: imc setup ue4ss now --force`, `UE4SS is not
  deployed - the mod's Lua/C++ will not load; run: imc setup ue4ss now`, `UE4SS is incomplete - run:
  imc setup ue4ss now --force` or `legacy UE4SS layout detected - run: imc setup ue4ss now` otherwise;
  `partial` and `legacy+partial` rows are documented in
  [UE4SS assets](imc-ue4ss-assets.md#deploy-core-check-d2).
- Remote/server targets print one reminder line that the core must be installed on the server host
  (`imc setup ue4ss`) and that Lua/C++ add-ons need UE4SS on server and players.
- JSON adds `mods[].ue4ss:[{name,kind}]`, `mods[].skippedArchives` (non-empty only), top-level
  `ue4ss:[{name,kind,target,ok,error?,removed?}]` (a compressed upload records the archive target;
  `removed` non-empty only) and `core:{state, managed, version, command}` when components were
  carried. Full rules: [UE4SS assets](imc-ue4ss-assets.md#deploying-components).

### Deploy layout matrix (0.2.207)

`<target>` is the local folder or remote base URL; `<Win64>` = `host.win64Dir`. The local game
target is the configured `<Content>/Paks/mods` dir. Compressed archives are byte-for-byte the
0.2.206 `makeArchive` behaviour.

| flags | target | pak + readme | UE4SS component |
| --- | --- | --- | --- |
| `--compress --withpath` | any | archive at `<target>/<archive>`; inside `Icarus/Content/Paks/mods/<pak>` + `<pak>.readme.md` (pure-UE4SS readme at archive root) | inside archive: `Icarus/Binaries/Win64/ue4ss/Mods/<Name>/...` |
| `--compress` | any | archive at `<target>/<archive>`; paks + readme at archive root | inside archive: `ue4ss/<Name>/...` |
| no compress, `--withpath` | remote / local non-game | nested `<target>/Icarus/Content/Paks/mods/<pak>` + readme (pure-UE4SS readme `<target>/<readme>`) | remote `<target>/Icarus/Binaries/Win64/ue4ss/Mods/<Name>/...`; local copy + prune `<target>/Icarus/Binaries/Win64/ue4ss/Mods/<Name>/` |
| no compress, `--withpath` | local game | flat `<target>/<pak>`, readme `<target>/<readme>` (ignores nesting) | `<Win64>/ue4ss/Mods/<Name>/` (copy + prune) |
| no compress | remote / local non-game | `<target>/<pak>`, readme `<target>/<readme>` | remote `<target>/ue4ss/<Name>/...`; local copy + prune `<target>/ue4ss/<Name>/` (no `Mods/`) |
| no compress | local game | flat `<target>/<pak>`, readme `<target>/<readme>` | `<Win64>/ue4ss/Mods/<Name>/` (copy + prune) |

Local nested uploads create parent directories. Log lines show the target-relative upload name
(e.g. `Deploy: Icarus/Content/Paks/mods/Alpha_P.pak -> <target>`), while `deployed[].artifact`
stays the file basename. The four path levels are fixed - the flag does not mirror a custom
`icarus_content_mod_path`.

### Detailed readme (0.2.229)

`--readme-detailed` (deploy-only boolean) generates the readme instead of pairing the sidecar
file as-is. The generated markdown replaces the readme source, so every existing naming/upload
rule is unchanged: uncompressed it uploads as `<pak>.readme.md` (or the `--readme <template>`
name); with `--compress` it is embedded as `<pak>.readme.md` inside the archive and only uploaded
separately when `--readme` is also given. A generation error is reported per artifact and skips it
(never a silent fallback).

- **Merged artifacts** reuse the title/intro from repack's `<pak base>.md` merge-order list next to
  the first `.pak` (`<stem without _P>.md`, then `<stem>.md`) when its numbered list
  (`^\d+\.\s+(.+?)\s*$`, outside fences) is non-empty: `# <title>`, blank line, intro line, blank
  line, then `N. [<mod>](#<slug>)` links, followed by one `## <mod>` section per mod.
- **GitHub-style heading slugs** count the title heading and every mod/content heading in document
  order: lowercase, unicode letters/numbers/`_`/`-` kept, spaces → `-`, other punctuation removed;
  duplicates get `-1`, `-2`, ... (e.g. the title `IMC Merged Mod` takes `imc-merged-mod`, a later
  `## IMC Merged Mod` gets `imc-merged-mod-1`). Each mod's readme is included under its `## <mod>`
  section with ATX headings demoted +2 levels (cap 6) outside fenced code blocks; those demoted
  headings register their slugs in the same counter before the next mod heading.
- **Mod readme lookup** (local, deterministic): first `downloads_dir` - `<mod>.readme.md`
  (case-insensitive), then a normalized match over `*.readme.md` where names decode `%20`, strip
  IMM suffixes (`stripModSuffixes`: `_P`, `_v<n>`, `_w<n>`) and normalize spaces/underscores
  (`laanp-AdjustableTram_v1_w260_P.readme.md`, `Aurokon%20Industries.readme.md`); then
  `extracted_dir/<mod>/` (case-insensitive, normalized folder fallback) with a recursive
  `/readme/i` scan preferring root-level files. Missing/whitespace-only readme keeps the section
  heading plus `_No readme found for this mod._` and logs it (no hard failure).
- **Unmerged artifacts** (single mod, pure UE4SS, custom readme with no numbered list) synthesize
  one entry from the artifact/UE4SS name: title from the `.md` `# heading` when present else the
  derived pak/UE4SS name, the standard intro line, and the readme from the same lookup or the
  paired `a.readme` fallback (else placeholder).
- **JSON**: `summary.readmeDetailed` is added to both the final and abort summaries; `mods[].readme`
  still reports the original paired readme path, not the temp generated file (`deploy_tmp` is
  cleaned in `finally`).

## Compression

`--compress` bundles the artifact's `.pak` files, UE4SS component folders and its readme inside one
archive per artifact; the readme inside is `<pak>.readme.md`. The archive is written outside its
staging folder (the staging folder is deleted before upload), and its temp name never leaks into the
uploaded file name. An explicit `7z` without a 7-Zip binary is an error; only the bare form may fall
back to zip.

The default archive base drops `.pak` **and** a trailing `_P` (`IMC_Merged_Mod_P.pak` →
`IMC_Merged_Mod.7z`). `--name <base>` overrides it, for a compressed archive and for a bare `.pak`
upload alike; without `--compress` a paired readme follows the renamed pak as
`<base>.pak.readme.md` unless `--readme` overrides.

Both `--name` and `--readme` expand `<week>` (the release-aware current content week from the
cached steamcmd record - never a fetch) and `<version>` (the mod's version from its modinfo/EXMOD
sidecar; a merged pack reads the EXMOD in its `repack_build` folder). `--name` also knows `<name>`
and `<basename>` (both the default base: the pak stem without `.pak` and a trailing `_P`) through
`resolveNamedBase()`, the same resolver `imc pack --name` uses. `--readme` additionally knows
`<name>` (uploaded file name incl. extension), `<basename>` (no extension) and `<ext>` (with the
dot). A bare `--readme` means `<basename>.md`; `--readme "<name>.md"` produces the full-name sidecar
(e.g. `Icarus server modpack - w261.7z.md`). A missing readme is reported, never invented.

`--withpath` uses the game-root layout in both compressed and uncompressed modes: with
`--compress` inside the archive, without it nested under the target folder (see the
[layout matrix](#deploy-layout-matrix-02207)). Without `--withpath` paks/readme stay at the
archive/target root and components go to `ue4ss/<Name>/...`.

## Credentials

`--target` URLs may carry `user:pass@`; the real URL drives curl/ssh, but every display surface -
human target lines, error text and `--json` - redacts the userinfo (`user:pass@` removed, child
errors additionally scrubbed). Transfers happen with the credential-bearing URL; it is never logged.

## Output and exit codes

- Human lines go to stdout, warnings/errors to stderr (normal `--json` split).
- `--json` is ONE streamed `deployed` document: per upload attempt a row
  `{ok, error, name, mod, origin, artifact, readme, compressed, target}` (`name`/`artifact` are
  the artifact basename; a failed upload carries `["error","DEPLOY_UPLOAD_FAILED","<msg>"]`),
  `,` lines between rows, then closing `"ok"`/`"error"` and a nested `summary`
  `{withPath, name, readme, readmeDetailed, week, targets[], mods[], ue4ss[], errors[], core?, engine?}`
  (0.2.206 adds `mods[].ue4ss`, summary `ue4ss` and, when components were carried, `core`; see
  [UE4SS components](#ue4ss-components-02206-02207); 0.2.207 adds non-empty-only `mods[].skippedArchives`
  and `ue4ss[].removed`; 0.2.229 adds `readmeDetailed`). Early aborts (`DEPLOY_NO_TARGET`, `DEPLOY_NO_MOD`,
  `DEPLOY_NO_ARTIFACTS`) still emit a valid empty `deployed` stream with `ok:false` and the
  available summary metadata. `engine` (the cached `imc status` fingerprint)
  is present in the summary only when a target is the configured game mods dir; a `refuse` verdict prints a "may
  not load in this game build" warning. URL/folder uploads omit it.
- Exit `0` all uploads succeeded, `1` nothing deployed (or a usage error), `2` partial success.

## Code and wiring

`app/commands/deploy.ts` owns the grammar check (`deployCommandProblem`), the artifact resolver,
target classification, curl/ssh/scp/sftp/duck uploads, compression, `runDeployCommand()` and the
shared `--name` resolver (`resolveNamedBase()`, also used by `imc pack`). UE4SS copy/core helpers
live in `app/platform/ue4ss_deploy.ts` (`componentHasCppDll()`, `copyUe4ssComponent()`,
`ue4ssCoreCheck()`) and the detector in `app/platform/ue4ss_mod_folders.ts`. It follows the
command-module contract: no `main.ts` import; paths, the sevenzip
setting and the online downloader arrive through `DeployHostContext`. `main.ts` keeps the head parse,
the `--target`/`--compress`/`--withpath`/`--name`/`--readme`/`--readme-detailed` flags, the cross-command guard,
`DEPLOY_HOST`, the `MAIN_COMMANDS` entry and the `setup duckcli` step. The detailed readme builder
(`buildDetailedReadme()` and its slug/demote/lookup helpers) lives in `app/commands/deploy.ts`.

## Verification

E2E probes against the TypeScript source with a `-c` overlay (absolute `pak_output_dir`,
`extracted_dir`, `downloads_dir` - `app_temp_dir` in an overlay does not move the module-level
`APP_TEMP`): bare deploy took the newest repacked pak; explicit `Alpha Beta Gamma` resolved
repacked/extracted/downloaded across two targets; zip and 7z archives contained
`<pak>.readme.md`; a directory/archive path and a downloaded `.EXMODZ` payload worked; ambiguous
matches, missing default target, invalid flags and a file-as-target all failed as specified.
`--withpath` archives nest the payload under `Icarus/Content/Paks/mods/`; `--withpath` alone is
rejected. `--name` renames the archive (`<week>`/`<version>`/`<name>`/`<basename>` expansion) or the
bare `.pak`, `--readme` uploads a separate sidecar (`<name>`/`<basename>`/`<ext>`), a missing
`<version>` fails, `--secure` is refused outside deploy, and `user:pass@` never appears in target
lines, errors or JSON. An `ftps://` target against a closed port reports both the implicit and the
explicit-TLS attempt. `--readme-detailed` (D17) pins the merged link list (GitHub slugs with
duplicate `-1`/`-2` and title/content heading counters), ATX heading demotion +2 outside fences,
downloads suffix/`%20` lookup, extracted recursive readme with root preference, placeholders,
single-mod and pure-UE4SS synthesis, embedded `--compress`/sidecar `--readme` uploads, JSON
`readmeDetailed` + original `mods[].readme`, and refusal outside deploy. Pinned by
`tests/probe_deploy.mjs` (68 checks), `tests/test_deploy_command.mjs` (15 checks);
`probe_command_golden` is re-pinned (27/27) and `probe_command_help` passes (136/136). The 0.2.206 UE4SS deploy paths (split
copy, player `config.lua` kept / `config.default.lua` refreshed, core check info/warn lines,
`--compress --withpath` layouts, pure-UE4SS artifact, remote reminder) are pinned end-to-end by
`tests/probe_ue4ss_pack_e2e.mjs` (S6/S7), with units in `tests/test_ue4ss_units.mjs`.
