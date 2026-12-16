---
type: entity
area: deploy
updated: 2026-12-12
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.2.171
---

# imc deploy (upload/copy without repacking)

`imc deploy [<mod> ...] [--target [<target>] ...] [--compress [7z|zip] [--withpath]] [--name <base>] [--readme [<template>]]`
moves **already-built** `.pak` artifacts to a folder or remote host. It never packs, merges or
touches the game-data path; the pack flow's `--deploy` flag stays the copy-after-build shortcut.

## Grammar

- The `deploy` keyword is consumed only as the command head; every non-flag token after it is a
  `<mod>` operand. `--target`, `--compress`, `--withpath`, `--name` and `--readme` are deploy-only:
  on any other surface they are refused, as are pack/mods/setup/convert flags and `--modlist`.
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
- `--withpath` is only valid together with `--compress` (it changes the archive layout, nothing
  else); `--withpath` alone is a usage error.
- `--name` applies to one artifact: it is rejected with several `<mod>` operands, and at runtime
  with an artifact that contains more than one `.pak`.

## Resolution order (one artifact per `<mod>`)

1. A typed path: a `.pak`, a folder containing `.pak`s, or an archive whose payload contains one.
2. `pak_output_dir` (repacked).
3. `extracted_dir` - valid only when the matching folder actually contains a `.pak`.
4. `downloads_dir` - a direct `.pak` first; a downloaded `.EXMODZ`/`.zip` is unpacked to a temp
   folder to find its `.pak` (unpacking, not repacking).
5. An online `mods download` through the injected host callback.

With no `<mod>`, deploy takes the newest `.pak` in `pak_output_dir` (the "last repacked mod").
Several equally-good local candidates are listed and the mod fails; deploy never silently picks
one. A readme is paired with the first `.pak` and uploaded as `<pak file name>.readme.md`.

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

## Compression

`--compress` bundles the artifact's `.pak` files plus its readme inside one archive per artifact;
the readme inside is `<pak>.readme.md`. The archive is written outside its staging folder (the
staging folder is deleted before upload), and its temp name never leaks into the uploaded file
name. An explicit `7z` without a 7-Zip binary is an error; only the bare form may fall back to zip.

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

`--withpath` (compress only) stores the pak files and the readme under
`Icarus/Content/Paks/mods/` inside the archive, so extracting the archive at the game (or server)
root installs the mod directly; without it the archive payload stays flat. The four path levels
are fixed - the flag does not mirror a custom `icarus_content_mod_path`.

## Credentials

`--target` URLs may carry `user:pass@`; the real URL drives curl/ssh, but every display surface -
human target lines, error text and `--json` - redacts the userinfo (`user:pass@` removed, child
errors additionally scrubbed). Transfers happen with the credential-bearing URL; it is never logged.

## Output and exit codes

- Human lines go to stdout, warnings/errors to stderr (normal `--json` split).
- `--json` is ONE final `{ok, command:"deploy", withPath, name, readme, week, targets[], mods[], deployed[], errors[], engine?}` document.
  `engine` (the cached `imc status` fingerprint) is present only when a target is the configured game
  mods dir; a `refuse` verdict prints a "may not load in this game build" warning. URL/folder uploads
  omit it.
- Exit `0` all uploads succeeded, `1` nothing deployed (or a usage error), `2` partial success.

## Code and wiring

`app/commands/deploy.ts` owns the grammar check (`deployCommandProblem`), the artifact resolver,
target classification, curl/ssh/scp/sftp/duck uploads, compression, `runDeployCommand()` and the
shared `--name` resolver (`resolveNamedBase()`, also used by `imc pack`). It
follows the [command-module contract](imc-module-layout.md#module-boundaries): no `main.ts` import; paths,
the sevenzip setting and the online downloader arrive through `DeployHostContext`. `main.ts` keeps
the head parse, the `--target`/`--compress`/`--withpath`/`--name`/`--readme` flags, the
cross-command guard, `DEPLOY_HOST`, the `MAIN_COMMANDS` entry and the `setup duckcli` step.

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
explicit-TLS attempt. Pinned by `tests/probe_deploy.mjs` (34 checks); `probe_command_golden` is
re-pinned (26/26) and `probe_command_help` passes (310/310).
