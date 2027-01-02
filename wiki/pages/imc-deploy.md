---
type: entity
area: deploy
updated: 2027-01-02
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-18-todos-ue4ss, 2026-12-18-todos-ue4ss-fixes, 2026-12-19-json-layout-spec, 2026-12-19-json-layout-spec-extension, 2026-12-23-todos-ue4ss-rework, 2027-01-01-user-handler-modpak-rework]
as-of: 0.4.249
---

# imc deploy (upload/copy without repacking)

`imc deploy [<mod> ...] [--target [<target>] ...] [--preset <pak|7z|zip|pak7z|pakz|exmodz>] [--compress [7z|zip]] [--with-path] [--verbatim] [--with-ue4ss [<version>]] [--name <base>] [--readme [<template>]] [--readme-detailed] [--json]`
moves **already-built** artifacts (`.pak` files and/or UE4SS component folders) to a folder or
remote host. It never packs, merges or touches the game-data path; the pack flow's `--deploy` flag
stays the copy-after-build shortcut. Since 0.2.206 a pure-UE4SS artifact (no `.pak`) is valid and
components deploy to `ue4ss/Mods/<Name>/` (see
[UE4SS components](#ue4ss-components-02206-02207) and [UE4SS assets](imc-ue4ss-assets.md)). Since
0.2.207 `--with-path` (alias `--withpath`) works with or without `--compress` (see the
[layout matrix](#deploy-layout-matrix-02207-02233-paths)), local component deploys mirror-prune stale files,
and inner archives with no deployable content are warned about instead of silently skipped.
0.2.233 (UE4SS rework, D-C/D-D/D-E/D-G/D-I/Q1-Q8) renames `--withpath` to `--with-path`, adds
`--with-ue4ss [<version>]`, auto-installs/updates the core on local game targets, reads
`ModsFolderPath` from `UE4SS-settings.ini`, and adds the ⚠️ UE4SS readme notice:

> [!warning] Superseded (0.2.233)
> D2 "deploy never installs or edits the core" is reversed: deploy auto-installs/updates a local
> game core (and uploads core files to remote targets with `--with-path`); the old core-check
> warning lines naming `imc setup ue4ss now` are replaced by the install action and the
> `imc setup ue4ss latest --force` refusal hint. Non-`--with-path` component layout changed from
> `ue4ss/<Name>/` to `ue4ss/Mods/<Name>/`.

## Grammar

- The `deploy` keyword is consumed only as the command head; every non-flag token after it is a
  `<mod>` operand. `--target`, `--compress`, `--with-path`, `--with-ue4ss`, `--name`, `--readme`,
  `--readme-detailed`, `--secure` and `--verbatim` are deploy-only: on any other surface they are
  refused, as are pack/mods/setup/convert flags and `--modlist`. `--preset` is valid only with
  `imc pack` (pack presets: `jkimm`/`cfimm`/`slimm`/`imcmm`) or `imc deploy` (deploy presets);
  `--preset` outside both is refused with exit `1`.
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
- `--with-path` (alias `--withpath`) is valid with or without `--compress` (it changes the
  target/archive layout only; see the [layout matrix](#deploy-layout-matrix-02207-02233-paths)).
- `--with-ue4ss [<version>]` (D-D/Q3): bare = `latest` (latest GitHub release); accepts `latest` or
  `x.y.z` (`v4.0.0` accepted); `--with-ue4ss=<ver>` always takes a value (empty = error); a
  following token is consumed only when it looks like `latest`/`v?\d+\.\d+\.\d+` (a mod name operand
  such as `367` stays positional). Unknown versions exit `1` listing the available versions. Only
  the verified official release zip is injected (D-K), never loader files from user inputs.
- `--name` applies to one artifact: it is rejected with several `<mod>` operands, and at runtime
  with an artifact that contains more than one `.pak`.
- `--verbatim` (deploy-only) uploads **one already packed mod file** byte-for-byte (no unpacking,
  extraction, repacking or compression); see
  [Verbatim packed-file upload](#verbatim-packed-file-upload-03242).

## Resolution order (one artifact per `<mod>`)

1. A typed path: a `.pak`, a folder containing `.pak`s, or an archive whose payload contains one
   (a packed container or `.bundle.zip` is unpacked to a temp dir; components come from the recipe
   or the detector).
2. `pak_output_dir` (repacked), plus the build's side `ue4ss/` components.
3. `extracted_dir` - valid when the matching folder contains a `.pak` **or** UE4SS components
   (`ue4ss/Mods/<Name>/`, old `ue4ss/<Name>/` accepted, `.imc-import.json` first).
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
(`[Deploy] WARNING: <mod>: skipped inner archive(s) with no deployable .pak or UE4SS component
(deploy never repacks): ...` in human mode; `--json` stderr keeps the raw `Deploy: WARNING:` prefix).
JSON `mods[].skippedArchives` lists the basenames (deduplicated,
deterministic order) only when non-empty; the top-level archive itself is never recorded as skipped
and a top-level archive with no paks/components keeps the existing resolution failure. `ok`/exit
semantics are unchanged (attempted uploads still decide `0`/`1`/`2`).

## Verbatim packed-file upload (0.3.242)

`--verbatim` (deploy-only, refused on every other command) replaces the unused-mod resolution and
upload copies ONE already packed mod file byte-for-byte - e.g. `Icarus server modpack - w264.MODPACKZ`,
a `.MODPAK7z`, `.patch.7z`, `.7z` or `.zip` - with no archive inspection, extraction, repacking or
compression. It is the single-file distribution path for an already built container (the sandbox
`deploy.ps1` uses it to put the `.MODPACKZ`/`.MODPAK7z` + readmes on `/web/`).

- **Operand**: exactly one direct regular file (relative or absolute path); a missing operand never
  falls back to the last repacked `.pak` or an online download, a folder and multiple operands are
  refused, and a missing file reports `(not found)`.
- **Refusals**: `--preset`, `--compress`, `--with-path`/`--withpath`, `--with-ue4ss` and
  `--readme-detailed` cannot be combined with `--verbatim`; `--target` (repeatable), `--name <base>`,
  `--readme [<template>]`, `--secure` and `--json` work as usual.
- **Upload name**: without `--name` the file's own basename, flat at every target (no layout
  prefix). `--name <base>` renames the upload to `<base>` plus the packed file's own extension
  (e.g. `--name "Icarus server modpack - w265"` -> `Icarus server modpack - w265.MODPACKZ`); a
  default paired readme follows `<uploaded>.md`. The JSON row carries `origin: "verbatim"`,
  `compressed: null`, and the abort/final summary adds `verbatim: true`.
- **Readme pairing**: a readme found beside the file (`<file>.md`, `<file>.readme.md`, then
  `<file base>.readme.md`/`<file base>.md`/`<file base>.txt` and the directory `readme.*` fallback)
  uploads as `<uploaded>.md` by default (e.g. `...w264.MODPACKZ.md`), unlike the plain-artifact
  `<pak>.readme.md`; with `--name` the default readme name follows the renamed upload. `--readme`
  never generates or creates a readme - it only names the already found sidecar. With `--readme
  "<template>"` the existing placeholders apply (`<name>` = the full uploaded file name,
  `<basename>` = it without extension, `<ext>`, plus `<week>`/`<version>`), so `--readme
  "<name>.md"` yields `Icarus server modpack - w264.MODPACKZ.md`; bare `--readme` stays
  `<basename>.md`. `--readme` with no found readme is an error.

## Deploy presets (0.3.248)

`imc deploy ... --preset <pak|7z|zip|pak7z|pakz|exmodz>` (case-insensitive; valid only with
`imc pack` or `imc deploy`, refused elsewhere with exit `1`):

| preset | meaning |
| --- | --- |
| `pak` | the current deploy behavior/default (no compression) |
| `7z` | compress 7z, keeping the `.7z` extension |
| `zip` | compress zip, keeping the `.zip` extension |
| `pak7z` | compress 7z with the exact extension `.MODPAK7z` (small handler-deployable archive) |
| `pakz` | compress zip with the exact extension `.MODPAKZ` (small handler-deployable archive) |
| `exmodz` | compress zip with the exact extension `.EXMODZ`; **keeps `--with-path`** |

- The modpak presets build the **small handler-deployable archive**: the `.pak`(s), the carried
  `ue4ss/` component folders (if any) and the readme at the archive root. They **ignore
  `--with-path`** (a notice is printed when it was passed). `.MODPAK7z`/`.MODPAKZ` are input-only
  handler archives (not `imc pack` containers).
- `exmodz` keeps `--with-path`: with it the archive nests the pak/readme under
  `Icarus/Content/Paks/mods/` and components under `Icarus/Binaries/Win64/ue4ss/Mods/<Name>/`, and
  the `.EXMOD` nests beside the pak/readme (pure-UE4SS: root); without it the usual flat layout.
- **Basic `.EXMOD` (every compressed deploy archive)**: `--compress` (bare or explicit), `7z`,
  `zip`, `pak7z`, `pakz`, `exmodz` and `--preset X --compress Y` all add a basic
  `<name>.EXMOD` entry: `buildExmodDocument` with rows `[EndOfMod]`, `Level2: "True"`, title
  `IMC Merged Mod` / file `IMC_Merged_Mod`, description `Merged by icarus-mod-cli`, no `type`,
  `id` = `<mod_id_owner>/<fileName>` (`resolveModIdOwner`, resolved in `main.ts`; fallback
  `imc-convert`), author/version/week from the artifact's sidecar (`artifactSidecar`:
  modinfo/EXMOD files and merged build EXMOD) when present, else `icarus-mod-cli` / `1.0` /
  `w<host.week>`. `--name <base>` overrides the identity base for name and fileName (e.g.
  `--name w265` -> `w265.EXMOD` / title `w265`); archive placement is flat at the archive root,
  except `exmodz` with `--with-path` (nested beside the pak/readme). Loose `pak`/`--verbatim` are
  unchanged. Direct archive deploy (handler path) already ignores `.EXMOD` entries and never copies
  them into the target.
- `--preset` is only a default: an explicit `--compress` overrides only its compression format
  while the preset extension stays (`--preset pak7z --compress zip` writes zip bytes named
  `.MODPAK7z`; `--preset pakz --compress 7z` writes 7z bytes named `.MODPAKZ`; `--preset exmodz
  --compress 7z` writes 7z bytes named `.EXMODZ`).
- `--preset` is refused with `--verbatim`; an invalid preset exits `1`. JSON `summary.preset` is
  present only when `--preset` was given.

## Targets and transports

| target | transport |
| --- | --- |
| local folder, `file://` | `fs.copyFile` after creating the folder |
| `ftp://`, `ftps://`, `dav://`, `davs://` | **rclone FIRST when installed** (a PATH copy first, then the cached copy in `config.rclone_dir`): `rclone copy` for one UE4SS component/core folder (`--transfers N --checkers N`, `--size-only`) or `rclone copyto` for a pak/readme via on-the-fly `:ftp`/`:webdav` connection strings (`--config=`, obscured password; `ftps` tries implicit then explicit AUTH TLS); **Cyberduck CLI (`duck`)** when rclone is missing or fails (`--upload <dir-url>/ <folder>`, `--parallel N`); native **`curl`** last (`--ftp-create-dirs`; `dav`/`davs` become `http`/`https` PUT; `ftps` retries explicit AUTH TLS natively after the implicit attempt; folder uploads run a bounded pool of curl processes, one per file) |
| `ssh://`, `scp://`, `sftp://` | `ssh` mkdir + `scp`; `sftp -b` is the fallback when `scp` is absent |
| mapped cloud schemes (`s3:`, `b2:`, `azure:`/`azureblob:`, `smb:`/`cifs:`, `swift:`, `gcs:`/`gs:`/`googlecloudstorage:`, `qingstor:`, `onedrive:`, `dropbox:`, `drive:`/`googledrive:`, `pcloud:`, `mega:`) | **rclone FIRST when installed**, same cached-binary resolution and `copy`/`copyto` args as above, via an on-the-fly `:<backend>,...:` remote: URL `user:pass@` maps to the backend credential options (`s3` `access_key_id`/`secret_access_key`, `b2`/`azureblob` `account`/`key`, `smb` `host`/`user`/`pass` (obscured) with share at the path start, `swift` `user`/`key`, `mega` `user`/`pass` (obscured)); URL query params pass through as backend options (`?region=...&endpoint=...&provider=...`, keys `[a-z][a-z0-9_]*`, `pass`/`password` obscured), `env_auth=true` when no creds; **Cyberduck CLI (`duck`)** fallback. Unmapped schemes use `duck` only |

### Remote upload policy (rclone-first, skip-equal, folder batches, retries)

- **rclone first, duck then curl fallback:** for `ftp/ftps/dav/davs` every upload tries `rclone`
  first when resolved - the PATH copy is preferred (`whichOnPath(['rclone'])`, availability probe
  first), then the cached copy under `config.rclone_dir` (`<rclone_dir>/rclone(.exe)`, downloaded by
  `imc setup rclone now`). `rclone` runs with `--config= -q [--no-check-certificate] --size-only
  --retries 1 [--transfers N --checkers N]`; the password is obscured with rclone's encoding, never
  plain on the command line, and redacted from errors. When rclone is missing or fails, `duck` is
  tried (`duck -y -e overwrite [--parallel N] --upload <url> <file|folder>`); when duck is missing or
  fails, `curl` is tried (dav/davs -> http/https PUT; ftps implicit TLS, then explicit AUTH TLS
  `ftp://` + `--ssl-reqd`). Falling back never is silent: when a transport fails and another
  remains, stderr (progress cleared first) gets `[Deploy] <driver> upload failed <what> -> <target>:
  <error> - falling back to <next>` (`rclone -> duck`, `duck -> curl`; human mode). All failing reports each
  error (`rclone: ... | duck: ... | curl: ...`).
  When no tool exists the upload fails at once with `UPLOAD_NO_TOOLS_ERROR` (names rclone/duckcli)
  and is never retried. **Other schemes:** the mapped cloud schemes in the transport table try
  rclone first (`rcloneSupportsScheme(scheme)`, `otherUploadTransports(scheme, tools)`: rclone then
  duck, never curl; a spec error returns `{ok:false,error}` so duck still runs; errors join as
  `rclone: ... | duck: ...`), then `duck`; an unmapped scheme with no duck reports `unsupported
  scheme "<scheme>"` plus the rclone/duckcli install hint, and a mapped scheme with no tool reports
  `no upload tool for "<scheme>" targets` naming rclone/duckcli - both `noRetry`. No
  `--no-check-certificate` is added for non-ftp schemes (`tls:false`); `redactSecrets` also masks
  `key`, `account`, `token`, `access_key_id`, `secret_access_key`, `session_token`, `sas_url`,
  `connection_string`, `client_secret` because rclone errors echo the connection string.
- **rclone skip-equal, duck/curl overwrite, no append-resume:** rclone `--size-only` skips files
  already on the remote with the same size (FTP/WebDAV expose no checksums, so a same-size content
  change is skipped; repeated/retried folder uploads continue with the files still missing). `duck
  -e overwrite` (must precede `--upload`) and plain curl PUT/STOR always overwrite; there is no
  skip-existing or resume mode for them. Resume (`duck -e resume`) appends to an existing file and
  was rejected as unreliable for update deploys (a partial/interrupted file would be concatenated
  with the new one); a retry re-runs the full idempotent overwrite instead.
- **One recursive folder per component/core:** on remote targets each UE4SS component uploads as
  ONE folder (`listComponentFiles(comp)` materialized under `<app_temp>/deploy_tmp/upload-*` and
  sent to `<ue4ssBase>/<Name>/`), and the verified core (`coreInclude.files`) as ONE folder to
  `Icarus/Binaries/Win64/`. `rclone` gets the staging folder as `rclone copy <stageDir>
  :ftp,:webdav:<ue4ssBase>/<Name>/` (one folder per component/core, retries skip arrived files);
  `duck` gets it as `--upload <dir-url-with-trailing-slash> <stageDir> --parallel N`; curl walks the staged tree and runs up to `N` concurrent curl processes (one per file) under
  one shared batch progress bar. `ssh/scp/sftp` keeps the per-file mkdir + scp path (each file
  retries through `uploadToTarget`). Attempt/JSON rows stay per component (`ue4ss[]`), unchanged.
  Interactive-TTY upload bars append a dim italic `[rclone]`/`[duck]`/`[curl]` driver tag to the
  `Uploading <what> (<total> MB)` row (`Uploading IMC_Merged_Mod_P.pak (1380.7 MB) [rclone]`; plain
  `[driver]` under `NO_COLOR`; absent when no driver is passed).
- **Automatic wait + retry:** every failed remote upload waits **10 s** and retries up to **10**
  times (`[Deploy] upload failed <what> -> <target>: <error> - retry <n>/<max> in 10s` on stderr,
  progress cleared first; human mode). `IMC_DEPLOY_RETRIES` (default 10), `IMC_DEPLOY_RETRY_DELAY_MS` (default
  10000) and `IMC_DEPLOY_PARALLEL` (default 4, floor 1) override them; tests set them low. Config
  failures (missing tools, invalid/unsupported scheme) carry `noRetry` and fail immediately.
- **Folder staging:** remote folder uploads stage the exact file list by hardlink (copy fallback)
  under `<app_temp>/deploy_tmp/upload-<ts>-<pid>-<rand>/` and delete it in `finally`.

`ftps://` is ambiguous: curl reads it as **implicit** TLS (the port-990 style), while Cyberduck
reads it as **explicit** AUTH TLS (usually port 21 or another port). rclone also tries implicit TLS
first and retries explicit AUTH TLS. Under the curl fallback deploy keeps the implicit attempt first
and, when it fails, retries natively with `ftp://` + `--ssl-reqd` (same host, path and credentials)
before reporting the failure. Certificate verification is **off by default** for ftp/ftps (`curl
--insecure`, `duck -y`, rclone `--no-check-certificate`); `--secure` turns it back on for a server
with a trusted, current certificate and changes nothing else (not implicit/explicit FTPS or
session resumption).
`duck` is invoked as `duck -y -e overwrite --upload <url> <file>` for a single file and `duck -y -e
overwrite --parallel <N> --upload <dir-url>/ <folder>` for a component/core folder (`-y` answers the
expired-certificate prompt and is omitted with `--secure`; `-e overwrite` must precede `--upload`,
which takes the two path arguments). Cyberduck exits `0` even after printing "Transfer incomplete",
so only an exit `0` plus an "Upload complete" line (and no failure line) counts as success.

rclone-first matters on Windows: curl's Schannel backend cannot resume the TLS session on the data
connection, and FileZilla Server (and others) reject such transfers with `425 ... TLS session of
data connection not resumed`. rclone and the Java-based Cyberduck resume correctly when the server
certificate is current - Go's TLS client drops a cached session when the server certificate is
expired, even with verification off, so an expired FileZilla certificate makes rclone fail the data
connection and deploy fall back to `duck` until the certificate is renewed. So rclone is primary,
duck is the first fallback, and curl still handles servers/installations the others cannot.

`dav`/`davs` use the same rclone-first/duck/curl chain. The mapped cloud schemes (`s3`, `b2`,
`azure`/`azureblob`, `smb`/`cifs`, `swift`, `gcs`/`gs`/`googlecloudstorage`, `qingstor`, `onedrive`,
`dropbox`, `drive`/`googledrive`, `pcloud`, `mega`) use rclone-first with `duck` fallback; unmapped
schemes require `duck` and fail with an install hint otherwise. `imc setup duckcli` only detects `duck` and prints install instructions
(never installs, always exits `0`); `imc setup rclone` prints the same info for rclone, while
`imc setup rclone now` downloads the pinned rclone `v1.76.1` release into `config.rclone_dir`
(`rclone(.exe)`, reused when its version matches the pin, verified with `rclone version`; exit `3`
on failure) so `imc deploy` resolves it automatically after PATH. `imc setup rclone` info mode never
installs; `setup all` runs it info-only.

## UE4SS components (0.2.206, 0.2.207)

### 0.2.233 rework additions

- Copy keeps `enabled.txt`, `config.lua`, `config.default.lua`, assets and READMEs; on update an
  existing player `config.lua` is **kept** while the source `config.default.lua` is refreshed.
  Loader/framework files from user inputs are never copied. Deploy never edits `mods.txt`; a
  component without `enabled.txt` prints the `add "<Name> : 1" to <mods.txt>` info line. A component
  with `dlls/*.dll` warns `restart the game`.
- **Root-component folder/archive (0.2.231):** a local folder that directly contains `Scripts/*.lua`
  and/or `dlls/*.dll` resolves as one component named by the folder basename (the folder itself is
  the component; the source is never mutated), and an archive whose extracted root is such a
  component resolves as one component named from the archive stem without IMM `_P`/version/week
  suffixes (e.g. `DllPkgMod_P.zip` → `ue4ss/Mods/DllPkgMod/`). Excluded basenames (`data`, `_imc`,
  `ue4ss`, `ue4ss mods`, `_ue4ss_install`, `UE4SS_SDK_Backends`, framework mods) and loader files
  are never deployed. See [UE4SS assets](imc-ue4ss-assets.md#component-detection).
- **Mirror prune (0.2.207, WP-6):** a **local** component deploy makes `<Mods>/<Name>/` match the
  source component: shipped files are copied/overwritten, files and empty subfolders the source no
  longer ships are deleted, and every removal is logged (`[Deploy] UE4SS <Name>: removed <N> stale
  file(s): <rel>, ...` in human mode). A destination `config.lua` is **never pruned** (even when the source ships
  none); a stale `config.default.lua` is removed. `Mods/` root, `mods.txt`, other mods and the core
  are untouched; remote uploads have no prune. JSON `ue4ss[].removed` lists removed forward-slash
  relative paths sorted, only when non-empty; copy returns `{target, files, keptPlayerConfig,
  removed}` (`CopyComponentResult`).
- **Core auto-install (D-G/D-G1/D-G2/D-G3, 0.2.233):** runs when components are carried, a
  container records a core version, or `--with-ue4ss` is given. Required version precedence:
  `--with-ue4ss [<ver>]` → container `core.version` (`.modpack.json`/`.bundle.json`) → config pin
  (`ue4ss_core_version`) → `latest`. A **local game/gameserver target** reads `ModsFolderPath` from
  `<Win64>/ue4ss/UE4SS-settings.ini` (first non-empty entry, resolved against `<Win64>`; fallback
  `<Win64>/ue4ss/Mods`) and auto-installs/updates the core via `installUe4ssCore` (trigger
  `deploy-auto`) when it is missing, mismatched (upgrade or downgrade) or incomplete, from the
  verified cache or a download; matching managed core logs `UE4SS enabled (<ver>)`. An unmanaged
  install is refused (hint `imc setup ue4ss latest --force`), components are skipped, and the core
  failure counts as a failed attempt (exit `2` partial). `--json` reports
  `coreAuto:[{target, ok, action, version, previousVersion?, command?, error?}]` and, when
  `--with-ue4ss` is given, `coreInclude:{version, asset, source, verified, sha256, targets[]}`.
- **`--with-ue4ss` placement (D-E/D-F/Q8):** compressed archive → embedded core at the archive root
  (`dwmapi.dll` + `ue4ss/**`), or at game-root paths (`Icarus/Binaries/Win64/...`) with `--with-path`;
  local non-game folder → extracted at the folder root, or under `Icarus/Binaries/Win64/` with
  `--with-path`; local game target → installed into `<Win64>` via core auto-install (not copied as
  files relative to the pak dir). Remote targets: without `--with-path` the core is not uploaded and
  a skipped action is reported; with `--with-path` the verified core files are uploaded from the
  cache to `<target>/Icarus/Binaries/Win64/<rel>` (unless already inside a compressed archive).
- **Remote reminder:** without `--with-path`, remote/server targets print one reminder line that the
  core must be installed on the server host (`imc setup ue4ss`) and that Lua/C++ add-ons need UE4SS
  on server and players.
- **JSON** adds `withUe4ss`, `mods[].ue4ss:[{name,kind}]`, `mods[].skippedArchives` (non-empty only),
  top-level `ue4ss:[{name,kind,target,ok,error?,removed?}]` (a compressed upload records the archive
  target; `removed` non-empty only), `targets[]`, `errors[]`, `total`, and optional `core` (only when
  a local game core action ran: `{state, action, version, previousVersion, command, targets[]}`),
  `coreInclude` (`{version, asset, source, verified, sha256, targets[{target, placement, ok, error?,
  skipped?, version?}]}` when `--with-ue4ss` was given) and non-empty-only `coreAuto[]` (per local
  game action `{target, action, version, previousVersion, ok, error?}`, action
  `installed`/`upgraded`/`downgraded`/`repaired`/`matched`/`failed`). Full rules:
  [UE4SS assets](imc-ue4ss-assets.md#deploying-components).

### Deploy layout matrix (0.2.207, 0.2.233 paths)

`<target>` is the local folder or remote base URL; `<Win64>` = `host.win64Dir`. The local game
target is the configured `<Content>/Paks/mods` dir. `<Ue4ss>` = `ue4ss/Mods/<Name>` (0.2.233; old
`ue4ss/<Name>` is no longer emitted). Compressed archives are `makeArchive` with the same nests.

| flags | target | pak + readme | UE4SS component |
| --- | --- | --- | --- |
| `--compress --with-path` | any | archive at `<target>/<archive>`; inside `Icarus/Content/Paks/mods/<pak>` + `<pak>.readme.md` (pure-UE4SS readme at archive root) | inside archive: `Icarus/Binaries/Win64/ue4ss/Mods/<Name>/...`; core (with `--with-ue4ss`): `Icarus/Binaries/Win64/dwmapi.dll` + `.../ue4ss/**` |
| `--compress` | any | archive at `<target>/<archive>`; paks + readme at archive root | inside archive: `ue4ss/Mods/<Name>/...`; core (with `--with-ue4ss`): root `dwmapi.dll` + `ue4ss/**` |
| no compress, `--with-path` | remote / local non-game | nested `<target>/Icarus/Content/Paks/mods/<pak>` + readme (pure-UE4SS readme `<target>/<readme>`) | remote `<target>/Icarus/Binaries/Win64/ue4ss/Mods/<Name>/...` (core files also uploaded to game-root with `--with-ue4ss` or when required); local copy + prune `<target>/Icarus/Binaries/Win64/ue4ss/Mods/<Name>/` |
| no compress, `--with-path` | local game | flat `<target>/<pak>`, readme `<target>/<readme>` (ignores nesting) | `<ModsFolderPath or Win64/ue4ss/Mods>/<Name>/` (copy + prune) |
| no compress | remote / local non-game | `<target>/<pak>`, readme `<target>/<readme>` | remote `<target>/ue4ss/Mods/<Name>/...`; local copy + prune `<target>/ue4ss/Mods/<Name>/` |
| no compress | local game | flat `<target>/<pak>`, readme `<target>/<readme>` | `<ModsFolderPath or Win64/ue4ss/Mods>/<Name>/` (copy + prune) |

Local nested uploads create parent directories. Log lines show the target-relative upload name
(e.g. `[Deploy] Icarus/Content/Paks/mods/Alpha_P.pak -> <target>` in human mode), while `deployed[].artifact`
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
- **⚠️ UE4SS notice (D-I, 0.2.233):** every generated readme inserts
  `**⚠️ UE4SS is required — current UE4SS core version: <v>.**` right below the title
  (`ue4ssReadmeNotice`, version: `--with-ue4ss` → container `core.version` → config pin → installed
  managed core → `latest`; normalized, `v` stripped). Reused merge-order `.md` files already carry
  it (`parseMergeList` skips notice lines). For 2+ mods the readme ends with the raw
  `<modpack ... />` tag after three newlines (sidecar tag wins, else the 2+-constituent
  `.modpack.json` without `id`) unless config `add_modpack_tag` is `false`; see
  [UE4SS assets](imc-ue4ss-assets.md#modpack-readme-tag).
- **GitHub-style heading slugs** count the title heading and every mod/content heading in document
  order: lowercase, unicode letters/numbers/`_`/`-` kept, spaces → `-`, other punctuation removed;
  duplicates get `-1`, `-2`, ... (e.g. the title `IMC Merged Mod` takes `imc-merged-mod`, a later
  `## IMC Merged Mod` gets `imc-merged-mod-1`). Each mod's readme is included under its `## <mod>`
  section with ATX headings demoted +2 levels (cap 6) outside fenced code blocks; those demoted
  headings register their slugs in the same counter before the next mod heading.
- **Mod readme lookup** (local, deterministic): first `downloads_dir` - `<mod>.readme.md`
  (case-insensitive), then a normalized match over `*.readme.md` where names decode `%20`, strip
  IMM suffixes (`stripModSuffixes`, delegating to `stripImmNameSuffixes` in `mods/mod_files.ts`: `_P`,
  `_v<n>`, `_w<n>`) and normalize spaces/underscores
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
uploaded file name. Bare `--compress` picks 7z when 7z is available: a 7-Zip binary exists or the
wasm backend is active and ready (`archive_backend="wasm"`; 7-Zip is tried first, wasm is the
fallback), else zip; an explicit `7z` is an error only when neither is available (on
`archive_backend="native"` that means no 7-Zip binary). See
[archive backend](imc-archive-backend.md).

The default archive base drops `.pak` **and** a trailing `_P` (`IMC_Merged_Mod_P.pak` →
`IMC_Merged_Mod.7z`). `--name <base>` overrides it, for a compressed archive and for a bare `.pak`
upload alike; without `--compress` a paired readme follows the renamed pak as
`<base>.pak.readme.md` unless `--readme` overrides.

A deploy preset (`--preset pak7z|pakz|exmodz|7z|zip`) selects the compression + extension as
described under [Deploy presets](#deploy-presets-03248); an explicit `--compress` overrides only the
format. Every compressed archive also carries the basic `.EXMOD` (see the same section).

Both `--name` and `--readme` expand `<week>` (the release-aware current content week from the
cached steamcmd record - never a fetch) and `<version>` (the mod's version from its modinfo/EXMOD
sidecar; a merged pack reads the EXMOD in its `repack_build` folder). `--name` also knows `<name>`
and `<basename>` (both the default base: the pak stem without `.pak` and a trailing `_P`) through
`resolveNamedBase()`, the same resolver `imc pack --name` uses. `--readme` additionally knows
`<name>` (uploaded file name incl. extension), `<basename>` (no extension) and `<ext>` (with the
dot). A bare `--readme` means `<basename>.md`; `--readme "<name>.md"` produces the full-name sidecar
(e.g. `Icarus server modpack - w261.7z.md`). A missing readme is reported, never invented.

`--with-path` uses the game-root layout in both compressed and uncompressed modes: with
`--compress` inside the archive, without it nested under the target folder (see the
[layout matrix](#deploy-layout-matrix-02207-02233-paths)). Without `--with-path` paks/readme stay at the
archive/target root and components go to `ue4ss/Mods/<Name>/...`; `--with-ue4ss` adds the verified
core as described above.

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
  `{withPath, preset?, withUe4ss, name, verbatim, readme, readmeDetailed, week, targets[], mods[], ue4ss[], errors[], total, core?, coreInclude?, coreAuto?, engine?}`
  (0.3.248 adds optional `summary.preset` when `--preset` was given)
  (0.2.206 adds `mods[].ue4ss`, summary `ue4ss`; see
  [UE4SS components](#ue4ss-components-02206-02207); 0.2.207 adds non-empty-only `mods[].skippedArchives`
  and `ue4ss[].removed`; 0.2.229 adds `readmeDetailed`; 0.2.233 adds `withUe4ss`, optional
  `core` (local game core auto-install run), `coreInclude` (when `--with-ue4ss` is given) and
  non-empty-only `coreAuto[]`; 0.3.242 adds `summary.verbatim` and the `--verbatim` row
  `origin: "verbatim"`/`compressed: null`). Early aborts (`DEPLOY_NO_TARGET`, `DEPLOY_NO_MOD`,
  `DEPLOY_NO_ARTIFACTS`) still emit a valid empty `deployed` stream with `ok:false` and the
  available summary metadata. `engine` (the cached `imc status` fingerprint)
  is present in the summary only when a target is the configured game mods dir; a `refuse` verdict prints a "may
  not load in this game build" warning. URL/folder uploads omit it.
- Exit `0` all uploads succeeded, `1` nothing deployed (or a usage error), `2` partial success.
- Text mode ends with one closing finish line on stdout, so an interrupted run is never mistaken
  for a completed one: `[Deploy] finished OK - all <N> upload(s) succeeded`,
  `[Deploy] finished with errors - <succeeded>/<N> upload(s) succeeded, <failed> failed[, <M> mod
  error(s)]`, or `[Deploy] finished with errors - nothing uploaded` (human mode; `--json` stderr
  keeps the raw `Deploy:` module prefix on warnings/errors and stays pure - no finish
  line). Upload/compress progress rows are transient interactive-TTY output only: redrawn in place
  in one stderr write and erased right before the next real output line (never immediately after an
  upload step); failed uploads/components/core keep their persistent `[Deploy] failed ...` stderr
  lines (human mode).

## Code and wiring

`app/commands/deploy.ts` owns the grammar check (`deployCommandProblem`), the artifact resolver,
target classification, rclone/curl/ssh/scp/sftp/duck uploads, compression, `runDeployCommand()` and the
shared `--name` resolver (`resolveNamedBase()`, also used by `imc pack`). The remote upload layer
exports `uploadPolicy()` (`IMC_DEPLOY_RETRIES`/`IMC_DEPLOY_RETRY_DELAY_MS`/`IMC_DEPLOY_PARALLEL`,
defaults 10/10000/4), `withUploadRetry()` (retry loop + `retry n/max` stderr notifier, `noRetry`
short-circuit, injectable `wait`/`onRetry` for tests), `uploadTransports()` (rclone first, duck then curl
fallback), `otherUploadTransports(scheme, tools)` (rclone first when mapped, then duck, never curl),
`rcloneSupportsScheme()`/`RCLONE_SCHEME_TABLE` (`bucket`/`smb`/`drive` URL styles, credential
option names, `env_auth`), `rcloneObscure()`/`rcloneRemoteSpec()`/`rcloneUploadArgs()` (on-the-fly
`:ftp`/`:webdav`/`:s3`/`:smb`/`:onedrive`... specs, explicit-TLS retry), `duckFolderUploadArgs()`/`duckUploadArgs()`/`curlUploadArgs()`, `createRcloneMeter()`/`createDuckMeter()`/
`createCurlMeter()`/`createCurlBatchMeter()` (live upload bars), and `uploadFolderToTarget()`
(stage via `stageUploadFolder()` then one recursive folder upload; ssh/scp/sftp per-file).
`uploadToTarget()` wraps each remote file upload in `withUploadRetry()`; every target/transport
failure stays a `TargetResult` (`noRetry` for config errors). The `--with-path` matrix is
the single `deployLayout(withPath, isGameTarget)` helper (`pakPrefix`, `ue4ssBase`,
`readmePrefix(hasPaks)`, `ue4ssBase: withPath ? 'Icarus/Binaries/Win64/ue4ss/Mods' : 'ue4ss/Mods'`),
used by `makeArchive()` and the uncompressed upload loop. Core auto-install (`ensureGameCore`) uses
`iniModsFolderPath()` (`app/platform/ue4ss_ini.ts`) and `installUe4ssCore()`; `--with-ue4ss` uses
`resolveUe4ssCoreInclude()`/`corePlacementEntries()`/`coreIncludeLogLine()`
(`app/platform/ue4ss_core_include.ts`); the readme notice uses `ue4ssReadmeNotice()`
(`app/mods/readme_notice.ts`). Archive staging
and write go through `writeArchiveStaged()` in `app/platform/archive_backend.ts` (CFG-aware 7z
native-first with wasm fallback / `Bun.Archive` zip with native fallback; also used by
`writePackContainer()` in `app/asset/pack_container.ts`), wrapping `writeStagedArchive()` in
`app/platform/zip_tools.ts`, and the merge-order `.md` sidecar format
is `app/mods/merge_list.ts` (`buildMergeListText()` written by repack, `parseMergeList()` read here).
UE4SS copy helpers live in `app/platform/ue4ss_deploy.ts`
(`componentHasCppDll()`, `copyUe4ssComponent()`) and the detector in
`app/platform/ue4ss_mod_folders.ts`. It follows the
[command-module contract](imc-module-layout.md): no `main.ts` import; paths, the sevenzip
setting and the online downloader arrive through `DeployHostContext`. `main.ts` keeps the head parse,
the `--target`/`--compress`/`--with-path`/`--with-ue4ss`/`--name`/`--readme`/`--readme-detailed` flags,
the cross-command guard, `DEPLOY_HOST` (resolves `rclonePath` = `resolveRclonePath(whichOnPath(['rclone']), rcloneDirFromConfig())`), the `MAIN_COMMANDS` entry and the `setup rclone`/`setup duckcli` steps. The
detailed readme builder (`buildDetailedReadme()` and its slug/demote/lookup helpers) lives in
`app/commands/deploy.ts`.

## Verification

E2E probes against the TypeScript source with a `-c` overlay (absolute `pak_output_dir`,
`extracted_dir`, `downloads_dir` - `app_temp_dir` in an overlay does not move the module-level
`APP_TEMP`): bare deploy took the newest repacked pak; explicit `Alpha Beta Gamma` resolved
repacked/extracted/downloaded across two targets; zip and 7z archives contained
`<pak>.readme.md`; a directory/archive path and a downloaded `.EXMODZ` payload worked; ambiguous
matches, missing default target, invalid flags and a file-as-target all failed as specified.
`--with-path` archives nest the payload under `Icarus/Content/Paks/mods/`; `--with-path` works with
or without `--compress` (`--withpath` alias). `--name` renames the archive
(`<week>`/`<version>`/`<name>`/`<basename>` expansion) or the
bare `.pak`, `--readme` uploads a separate sidecar (`<name>`/`<basename>`/`<ext>`), a missing
`<version>` fails, `--secure` is refused outside deploy, and `user:pass@` never appears in target
lines, errors or JSON. An `ftps://` target against a closed port reports both the implicit and the
explicit-TLS attempt (curl-only PATH, retries off via `IMC_DEPLOY_RETRIES=0`); a missing transport
tool fails at once with the install hint and no retry wait (D12b-D12d). `--readme-detailed` (D17) pins the merged link list (GitHub slugs with
duplicate `-1`/`-2` and title/content heading counters), ATX heading demotion +2 outside fences,
downloads suffix/`%20` lookup, extracted recursive readme with root preference, placeholders,
single-mod and pure-UE4SS synthesis, embedded `--compress`/sidecar `--readme` uploads, JSON
`readmeDetailed` + original `mods[].readme`, the ⚠️ UE4SS notice + pinned version, and refusal
outside deploy. Text-mode finish line (D18: OK / partial-failure counts / early-abort
`nothing uploaded`, absent under `--json`) is pinned too. `--verbatim` (D19a-j) pins one already
packed file copied byte-for-byte with its own basename or `--name` rename (extension kept, default
readme follows), the paired readme lookup (`<filename>.md`/`.readme.md`, `<filebase>.readme.md`,
`<filebase>.md`) as `<file>.md` by default and the `--readme "<name>.md"` template, refusals
(`--compress`, missing/directory operand, outside deploy) and the text-mode finish line. Pinned by
`tests/probe_deploy.mjs` (88 checks, incl. D12b-D12f transport redaction/no-tool/mapped-vs-unmapped
scheme hints, D13-D19, D15 core auto-install
with `ModsFolderPath`, D17 notice), `tests/test_deploy_command.mjs` (25 checks),
`tests/test_deploy_upload_progress.mjs` (28 checks: curl/duck/rclone upload meters, dim-italic
`[rclone]`/`[duck]`/`[curl]` driver tag on the `Uploading` row, `uploadFallbackLine` rclone->duck
and duck->curl diagnostics, single-write
in-place redraw without an erase-first frame, clear-right-before-output wiring) and the **SLOW**
`tests/test_deploy_upload_transport.mjs` (83 checks: transport order + rclone/duck/curl arg builders,
mapped cloud scheme specs `s3`/`b2`/`azure`/`smb`/`swift`/`gcs`/`onedrive`/..., query-param
passthrough, `env_auth`, cloud credential redaction, `otherUploadTransports`, policy env knobs,
`withUploadRetry` semantics, curl batch meter, plus a local WebDAV-style HTTP server
E2E in curl-only PATH mode covering recursive component folders, loader-file skipping, parallel curl
processes, overwrite on re-deploy, transient-failure wait+retry and exhausted-retry finish lines, and
with `RCLONE_BIN` real rclone uploads incl. skip-equal, changed-file overwrite, credential
redaction and cached-binary resolution from `rclone_dir` - run it only when upload changed
fundamentally);
`probe_command_golden` is re-pinned (27/27) and `probe_command_help` passes (160/160). The 0.2.206/0.2.207/0.2.233 UE4SS deploy
paths (split copy, player `config.lua` kept / `config.default.lua` refreshed, core auto-install /
unmanaged refusal / `ModsFolderPath`, `--with-ue4ss` placement, `--compress --with-path` layouts,
pure-UE4SS artifact, remote reminder / remote `--with-path` core upload) are pinned end-to-end by
`tests/probe_ue4ss_pack_e2e.mjs` (S6/S7/S9/S10), with units in `tests/test_ue4ss_units.mjs` (112)
and `tests/test_ue4ss_core.mjs` (194).
