---
type: entity
area: setup
updated: 2027-01-02
sources: [app-changelog-2026-12-02, 2026-12-04-todo-download-nxm-nexus, 2026-12-04-todo-imc-handler, 2026-12-16-imc-url-operand, 2026-12-23-todos-ue4ss-rework, 2027-01-01-user-handler-modpak-rework]
as-of: 0.4.249
---

# `imc://` / `nxm://` protocol handlers and merged-pack deploy prompt

`imc setup imc-handler` registers `imc://` as a **per-user OS URL-scheme (protocol) handler** that
runs `imc mods download "<uri>"`. `imc setup nxm-handler` is the **opt-in** equivalent for
`nxm://` (NexusMods "Mod manager download" links); it is never installed by `setup all`. The same
URI forms work manually. An operand is either one mod name or one `http(s)` URL. After a download
that looks like a merged mod/modpack or carries a handler trigger (0.3.248: `modpack` or
`.modpak7?z`), an interactive terminal is asked to deploy it to the detected game/gameserver target;
an `imc://`/`nxm://`-launched run holds its console open and finishes with one blank line then a green
success or red error line before exiting; a forwarded-only non-Icarus `nxm://` run instead shows only
its `Forwarded to previous nxm:// handler: ...` line and auto-closes after a live
`Closing in mm:ss...` countdown driven by config `nxm_forward_timeout` (default `"00:04"`).

- CLI targets: **`imc-handler`** (part of `setup all`) and **`nxm-handler`** (opt-in, never run by
  `setup all`). Forms: `imc setup imc-handler [--unregister] [--dry-run] [--json]` and
  `imc setup nxm-handler [<token>] [--unregister] [--dry-run] [--json]` (both `--json` forms stream
  the setup `steps` document: `{"steps":` rows + closing summary, abort triplet `error` on
  failure). User-facing text always
  says "the `imc://` protocol handler" / "the `nxm://` protocol handler" (`handler` alone is code
  jargon for a command/request function); the rejected alternative wordings are recorded in the
  [plan source.
- Both schemes share one registration command: `<exe> [prefix] mods download "%1"` (a compiled
  binary is itself; a source checkout registers absolute `bun` + `imc.ts`).
- ⚠️ `setup nxm-handler` is **opt-in** because registering `nxm://` makes imc the current user's
  handler **instead of Vortex/Mod Organizer**; `setup all` only prints what it is good for and how
  to install it. When a foreign handler was already registered (Windows/Linux), its registration is
  saved to `<app_temp_dir>/nxm_handler_restore.json` before imc replaces it, and `--unregister`
  restores it (details below).
- **Optional token (0.2.209)**: `imc setup nxm-handler <token>` saves the trimmed NexusMods API key
  to config.json as `nexusmods_apikey`; the API key is **never** backed up. `--unregister` clears
  the key and restores any saved previous handler registration (details below). Tokens are never
  echoed in output or errors.
- `nxm://` needs **no new grammar**: `mods download` already parses/validates the link (see
  [Nexus links](imc-nexus-links.md)); collections are rejected and the `key`/`expires` pair stays a
  credential, as does the stored Nexus API key.

## URI grammar

| form | meaning |
| --- | --- |
| `imc://download/<percent-encoded-mod>` | canonical: the mod is in the path, so case survives |
| `imc://<mod>` | short convenience (the OS/browser may lowercase the authority) |
| `imc:/// <mod>`, `imc:/ <mod>` | empty authority / single slash, accepted |
| `imc://https://host/file.zip`, `imc://http://…` | **one http(s) URL operand**, as provided |
| `imc://https//host/file.zip` | the browser's serialization of the above (`https` becomes the authority, the empty port is dropped) |
| `imc://https:/host/file.zip` | single-slash variant |
| `imc://download/https://host/file.zip` | URL behind the canonical prefix |
| `imc://docs/<page>` | **reserved**: the MCP resource namespace, never a download |

The scheme is matched case-insensitively and stripped once. Percent-encoding is decoded once for a
mod name and kept verbatim for a URL (no double decode). Caps: 512 chars for a mod name, 2048 for a
URL operand (and for the whole `imc://` string).

Rejected with a clear message: empty, control characters/whitespace, any non-http(s) scheme
(`imc://file://…`, `imc://javascript:…`, `imc://ftp://…`), a leading `-`/`--`, path separators or
`.`/`..` traversal (mod names), `?`/`#` junk (mod names only), a URL with no host, over-long values.

Why the path form: `new URL('imc://IMC_Merged_Mod_P')` lowercases the authority and would break
case-sensitive mod names, while `imc://download/IMC_Merged_Mod_P` keeps the original case.

## URL operands (0.2.192)

A download page may link straight to a file: `imcHref = "imc://" + AbsoluteUri` emits
`imc://https://host/file.zip`, and Chrome hands the handler
`imc://https//host/file.zip` (scheme `imc`, host `https`, empty port dropped, path `//host/…`). Both
spellings are accepted and rebuilt as `<scheme>://<tail>`, then downloaded **exactly** like
`imc mods download "https://host/file.zip"`: no repo resolution, the same `isUrlToken` →
`downloadUrlOperand` → `fetchUrlMod` path (sibling `modinfo.json`, archive verify, sidecars, pooled
download, display/redaction). Only `http`/`https` survive; every other scheme stays a grammar error,
so a page cannot hand over `file:` or `javascript:`.

Because the URL keeps its filename, merged-pack detection still sees e.g. `… modpack …` and the deploy
prompt below applies unchanged; `imc://<mod>` resolution is untouched.

## Console hold (0.2.192)

An OS-launched console is destroyed the moment the process exits, so the download lines and the
deploy prompt would flash by unread. When the invocation carried an `imc://` or `nxm://` operand
(`argvHasHandlerUri`) the run prints `Press any key to close this window...` and waits for one
keypress before exiting - on `runModsDownload`'s explicit exit **and** in `main().catch(...)` before
`process.exit(1)`, so grammar errors stay readable too (a direct `imc mods download "nxm://…"` on
the terminal is also held when stdin/stdout are TTYs). Gates: stdin **and** stdout must be TTYs and
`--json` must be off, so piped/redirected runs, the MCP surface and every probe never block. It is
purely in-CLI - no registry/`.desktop` change, so the setup steps do not need to be re-run.

Forwarded-only auto-close (0.2.226): when the run is a forwarded-only non-Icarus `nxm://` run
(`DownloadRunResult.forwardedOnly`), the same hold prints a live countdown instead of waiting for a
keypress - `\nClosing in 00:04...`, then a `\r`-updated `Closing in 00:03...` each second while
waiting 1000 ms through `00:00...`, then `\n` - and exits by itself after config
`nxm_forward_timeout` (`"mm:ss"`, minutes unbounded, default `"00:04"` = 4 s; `0` closes at once;
an invalid value warns `Ignoring invalid config.nxm_forward_timeout "<v>" - expected "mm:ss" (e.g.
"00:04"). Using default 00:04.` and falls back to the default). `parseMmSsSeconds` in
`app/core/utils.ts` parses the value; `formatCountdownClock(sec)` -> `mm:ss` and
`formatAutoCloseLine(sec)` -> `Closing in mm:ss...` are pure helpers; `holdImcUriWindow` takes
`autoCloseSec` plus injectable `wait`/`write` for tests. Non-forwarded handler runs keep
`Press any key to close this window...`; `--json`, non-TTY and MCP runs still never hold.

## Handler result line (0.2.211)

Besides the hold, every non-`--json` run started with an `imc://` or `nxm://` operand
(`argvHasHandlerUri` via `isHandlerTextRun({argv, json})`) ends with **one blank line then a single
colored result line** in the download summary and in the top-level error path (`main().catch`):

- full success: green `Downloaded mods: <operands joined ", ">`;
- forwarded foreign `nxm://` operands (0.2.220): `Forwarded to previous nxm:// handler: <operands>`,
  joined with ` | ` next to the downloaded/failed parts; a forwarded-only run is a green success
  line naming the forwarded operands - and since 0.2.226 that per-item line IS the only line shown
  (both handler text and normal text skip the closing blank + result/summary line entirely, so no
  duplicate `Downloaded mods: (none)` appears);
- failure: red `Failed to download: <failed>`; partial: `Downloaded mods: a | Failed to download: b`;
  confirmed deploy failure appends ` | Deploy failed`; nothing downloaded: `No mods downloaded`;
- a top-level `ExpectedError` prints the error message in red; an unexpected error prints
  `Main error: <message>` in red without a stack.

Pure helpers live in `app/platform/imc_window.ts`: `formatHandlerDownloadResult(downloaded, failed,
deployFailed, forwarded = [])` → `{ok, text}`, `colorHandlerResult(ok, text, color = isColorEnabled())`
(green/red via `ANSI.green`/`ANSI.red`, plain when the shared color gate is off - `NO_COLOR` wins,
`FORCE_COLOR` forces, piped runs stay plain) and `isHandlerTextRun()`. `DownloadReportOptions.argv`
lets tests inject argv; `--json` output and non-handler runs keep their layout with forwarded
operands added to the summary line. The result line and blank line still print on piped handler runs;
only the console hold is TTY-gated. Tests: `test_imc_handler.mjs` U8a-U8l (format/color/gate),
U8m-U8r (forwarded operands), U9a-U9h (countdown clock/line, `parseMmSsSeconds`, `holdImcUriWindow`
`autoCloseSec` ticks/zero-timeout/`--json` no-hold); `test_nxm_forward.mjs` F7/F7c (forwarded-only
single line) and F3d (`forwardedOnly: true`); `probe_imc_handler.mjs` P7 (e2e red line with
`FORCE_COLOR=1` and plain line with `FORCE_COLOR=0`).

## Platform registration

| platform | mechanism | scope |
| --- | --- | --- |
| Windows | `HKCU\Software\Classes\imc` with `URL Protocol=""`, `DefaultIcon`, `shell\open\command = "<exe>" <prefix> mods download "%1"` | no admin, per user |
| Linux | `$XDG_DATA_HOME/applications/imc-handler.desktop` (`MimeType=x-scheme-handler/imc;`, `Terminal=true`) + `xdg-mime default` | no root, per user |
| macOS | instructions only: an `.app` bundle with `CFBundleURLTypes` + LaunchServices is required; a bare binary cannot own a scheme | no write |

`nxm://` uses the same mechanism with its own names: Windows `HKCU\Software\Classes\nxm` (label
`URL:Icarus Mod CLI (imc) nxm:// handler`), Linux `nxm-handler.desktop` (`x-scheme-handler/nxm`),
macOS the same `.app` instructions; the command is identical (`mods download "%1"`).

`--unregister` removes only imc's own key/file for the target scheme (a missing key/file is a clean
no-op); it does not touch another app's handler except to re-apply the snapshot saved by an earlier
`nxm-handler` registration. `--dry-run` prints the exact registry values /
`.desktop` content and changes nothing. Re-running is idempotent. Executables are registered as
**absolute** paths: a compiled binary is itself; a source checkout registers `<bun.exe> <absolute
imc.ts>`. Re-run the step after moving the executable.

MCP: the typed `imc_setup` tool exposes `target: "imc-handler"` and `"nxm-handler"` (enum order
matches the help rows) plus `unregister`/`dryRun`, and since 0.2.209 a write-only string `token`
for `nxm-handler` only (trimmed/validated without echoing; refused for other targets and together
with `unregister`); `imc_run` reaches the same CLI surface. A handler download over MCP is `--json`,
so it never prompts and never holds the console - the deploy suggestion is reported as data.

`setup all` runs the `imc-handler` step on supported platforms (an unsupported platform is
information, not a setup failure). The `nxm-handler` step is **information only** inside
`setup all`: it probes registration read-only (`handlerRegistered`), prints whether `nxm://` is
registered, what it is good for, the install hint (`imc setup nxm-handler [<token>]`) and the
key/handler-restore note; it never registers the scheme and never touches config or the restore file.

## `nxm-handler` token and handler restore (0.2.209)

`imc setup nxm-handler [<token>]` couples the optional NexusMods API key to the registration:

- **Token validation** (`normalizeNxmHandlerToken`): trims the operand; rejects empty/whitespace,
  control characters, internal whitespace and values over 4096 chars. Error messages never include
  the value. It is accepted only with `nxm-handler`, refused with `--unregister`, and extra operands
  are refused (`imc-handler` takes no operands). The token is never echoed in normal output or
  errors.
- **API key**: the key is **never** backed up. When a token is given, `nexusmods_apikey` is saved to
  `config.json` (sparse store) and the runtime config updated; without a token the key is left
  unchanged.
- **Previous-handler snapshot** (non-dry-run, captured before registering): when a foreign `nxm://`
  handler is already registered, its registration is saved **once** to
  `<app_temp_dir>/nxm_handler_restore.json` (`{"version":1,"kind":"nxm-handler-restore",...}`,
  atomic write). Windows stores the full `reg.exe export` bytes (base64) of
  `HKCU\Software\Classes\nxm`; Linux stores the previous
  `xdg-mime query default x-scheme-handler/nxm` desktop id. Nothing is written when no handler was
  registered or the current handler is already imc's own; repeated registrations keep the original
  restore file. A corrupt restore file is replaced on registration when a foreign handler was
  captured (and removed when the current handler is none/imc's own); a capture error aborts the run
  before registration.
- **`--unregister`** (non-dry-run): clears `nexusmods_apikey` (`null`, which the sparse store drops
  because it matches the package default); when an `ok` restore file exists, restores the saved
  handler (Windows `reg.exe import` of the stored export; Linux `xdg-mime default <saved>
  x-scheme-handler/nxm`) and then removes the restore file. With no restore file it just removes
  imc's handler and clears the key. A corrupt restore file makes `--unregister` warn and leave
  handler/config/restore file unchanged, returning false; a failed restore keeps the restore file
  for a retry.
- **Dry-run / `setup all`**: `--dry-run` prints the planned handler/key actions and changes nothing
  (no capture, config write or restore file); `setup all` is info-only and never touches config or
  the restore file. Config/restore-file writes happen only when the handler registration step
  itself reports success.

Config-store view and `imc config` masking:
[config store](imc-config-store.md#imc-config); Nexus download rules:
[Nexus links](imc-nexus-links.md#credentials-and-redaction).

## Vortex previous handler (0.2.221)

Vortex re-registers itself as the `nxm://` handler on start unless its own "Handle Mod Manager
Download buttons" setting is off. After `setup nxm-handler` backs up a previous handler that is
Windows `Vortex.exe`, it turns that setting off so Vortex leaves the imc handler alone; `--unregister`
turns it back on after restoring the handler.

- **Executable source**: the path comes from the cached restore backup's decoded
  `shell\open\command` (`windowsBackupHandlerExe`) and is used only when its basename is `Vortex.exe`
  case-insensitively (`isVortexExe` / `vortexExeFromBackup`). A non-Vortex handler (e.g.
  `ModOrganizer.exe`) or a Linux `.desktop` backup is never touched.
- **Setting key**: `Vortex.exe --get settings.downloads` is probed; a returned
  `settings.downloads.handleProtocol = …` line selects that legacy key, otherwise the current
  `settings.nexus.associateNXM` key is used. Registration runs `Vortex.exe --set <key>=false`;
  `--unregister` runs `Vortex.exe --set <key>=true` after a successful handler restore.
- **Failures and dry-run**: a missing `Vortex.exe`, a non-zero `--get`/`--set` exit or a spawn error
  only prints a warning (`nxm:// handler: could not … Vortex nxm:// handling …`) - the imc
  registration/restore still succeeds. `--unregister` does not toggle when the restore failed; no
  restore file means no toggle. `--dry-run` prints the planned disable/re-enable line without
  launching Vortex; `setup all` stays information-only.
- **Code/tests**: `app/platform/vortex_nxm.ts` (`windowsBackupHandlerExe`, `isVortexExe`,
  `vortexExeFromBackup`, `parseVortexNxmSettingKey`, `toggleVortexNxmHandling`), wired through
  `NxmHandlerSetupDeps.toggleVortex` in `app/commands/setup_nxm_handler.ts`. Tests:
  `tests/test_vortex_nxm.mjs` (34) and `tests/test_setup_nxm_handler.mjs` X1-X26 (172 total).

## Non-Icarus `nxm://` forwarding (0.2.220)

A valid `nxm://` link that is not an Icarus link (any other NexusMods game domain, or a foreign
host) is no longer failed by the resolver: `mods download` forwards the **raw** link to the
previous `nxm://` handler that `setup nxm-handler` saved in `<app_temp_dir>/nxm_handler_restore.json`
(read-only for forwarding).

- **Icarus-only guard**: only the `icarus` game domain (case-insensitive) is handled by imc. Every
  other valid `nxm://` link forwards - including other NexusMods game domains (`skyrim`,
  `stardewvalley`, ...) even when a matching active `config.registries` `type: 'nmr'` entry exists,
  and foreign hosts (anything other than `icarus`). `icarus` links keep the normal resolver path, as
  do malformed `nxm://` links (`parseNexusLink` rejects them, e.g. a `www.nexusmods.com/icarus/...`
  host+game path) and collections - forwarding only intercepts a valid parsed `nxm://` link whose
  domain is not `icarus`.
- **Cache errors**: missing restore file → `NXM_FORWARD_NO_HANDLER` (run `setup nxm-handler` again
  while the previous handler is current, or open the link there manually);
  corrupt/unsupported-platform backup or unusable cached command → `NXM_FORWARD_INVALID_CACHE`;
  missing Linux `.desktop` entry or spawn failure → `NXM_FORWARD_FAILED`.
- **Windows launch**: decodes the saved `reg.exe export` (UTF-16LE `.reg`, BOM or not; UTF-8
  fallback), reads the default value of `shell\open\command`, splits the command with Windows
  quoting rules, substitutes `%1`/`%L` (case-insensitive) and appends the URI when the command has
  no placeholder.
- **Linux launch**: validates the saved `*.desktop` handler id, finds it in
  `$XDG_DATA_HOME/applications` (or `~/.local/share/applications`) then `$XDG_DATA_DIRS` (or
  `/usr/local/share:/usr/share`), parses `[Desktop Entry]` `Exec=`/`Name`/`Icon=`/`Path=`,
  tokenizes desktop `Exec` quoting, expands `%u`/`%U`/`%f`/`%F` with the URI once (appending it
  when none is present), handles `%%`/`%i`/`%c`/`%k` and drops deprecated codes, and runs in
  `Path=` when set.
- **Launch and credentials**: the cached handler is spawned detached with an argument array (never
  through a shell); the raw URI (including its short-lived `key`/`expires` pair) is passed as one
  argument and never stored, logged or echoed. Success is reported only after the child emits
  `spawn` (an async error such as a missing executable becomes `NXM_FORWARD_FAILED`); all
  user-facing text uses `nexusLinkDisplay`/`redactSensitiveUrl`, keeping the pair hidden.
- **Result**: a forwarded success is a successful item - not a download and not a failure:
  - `--json` row `{"ok":true,"error":null,"name":"nxm://<domain>/mods/<id>[/files/<fid>]","archive":null,"forwarded":true}`;
    the nested `summary` adds `"forwarded": <count>` only when non-zero (next to `downloaded`/
    `failed`/`deployFailed`). A failed forward is a normal failed row carrying one of the keys
    above. Exit codes follow the failed count (`0` all ok including forwarded-only, `1` all
    failed, `2` partial).
  - human handler result line: `Forwarded to previous nxm:// handler: <operands>` (joined with
    ` | ` next to `Downloaded mods:`/`Failed to download:`); a forwarded-only run prints only that
    one line (no duplicate result/summary line) and, in a held console window, auto-closes after the
    `nxm_forward_timeout` countdown (0.2.226).

Code: `app/platform/nxm_forward.ts` (`parseWindowsRegExportCommand`, `splitWindowsCommandLine`,
`expandWindowsHandlerCommand`, `buildWindowsForwardCommand`, `parseLinuxDesktopEntry`,
`splitDesktopExecLine`, `buildLinuxForwardCommand`, `linuxDesktopSearchDirs`,
`isIcarusNxmDomain`, `forwardNxmToCachedHandler`); operand selection lives in
`app/repos/downloads.ts` `downloadModsByName` (test seam `opts.forwardNxm`, computes `forwardedOnly`
for the result and skips both closing result/summary lines); restore
constants/read/write helpers (`NXM_HANDLER_RESTORE_FILE`, `nxmHandlerRestorePath`,
`readNxmHandlerRestore`, `writeNxmHandlerRestore`) live in `app/platform/imc_handler.ts` and are
re-exported from `app/commands/setup_nxm_handler.ts`. Tests: `tests/test_nxm_forward.mjs` (88:
Windows/Linux parsers + quoting, Icarus-only guard, cache error keys + redaction, real
detached-spawn smoke, download JSON/summary/exit/result-line flows); `tests/test_imc_handler.mjs`
U8m-U8r + U9a-U9h (135 total).

## Handler triggers (0.3.248)

Pure helpers in `app/platform/imc_handler.ts` classify each handler operand before it is parsed or
downloaded:

- **URI-end suffix**: `stripHandlerSuffix(raw)` removes one exact `[?#](modpack|modpak)$`
  (case-insensitive) and returns `{operand, suffix, token}`. Any other query/fragment stays intact
  (`https://h/a.zip?modpack=1` is not a trigger), and the stripped operand is what gets parsed and
  downloaded (e.g. `imc://download/Some_Mod?modpack`, `imc://https://host/a.zip#modpak`).
- **Priority** (`classifyHandlerOperand(raw)` → `{operand, trigger, reason, suffix}`):
  1. explicit URI-end suffix: `?modpack`/`#modpack` → `modpack` (`URI suffix "<token>"`);
     `?modpak`/`#modpak` → `modpak` (`URI suffix "<token>"`);
  2. substring `modpack` anywhere in the stripped operand (case-insensitive) → `modpack`
     (`URI contains "modpack"`);
  3. extension `/\.modpak7?z/i` → `modpak` (`extension <match>`, e.g. `.MODPAK7z`/`.modpakz`);
  4. otherwise `trigger: null` (ordinary download).
  A suffix wins over the filename: `.../modpack-thing.MODPAK7z?modpak` is `modpak`,
  `.../file.MODPAK7z?modpack` is `modpack`. `.MODPACKZ` by extension alone is not a trigger; the
  normal filename signal (`modpack`) already classifies it as `modpack` unless a suffix overrides it.
- Only a non-null trigger adds JSON row fields `handlerTrigger` (`"modpack"`/`"modpak"`),
  `triggerReason` (the human reason above) and `deployRoute` (`"repack"` for every `modpack`
  trigger - 7z or legacy zip `.MODPACKZ` - else `"deploy"`); `deploySuggested` is true for a trigger OR a
  merged-pack signal. `trigger == null` keeps the row unchanged. Tests:
  `test_imc_handler.mjs` U1r-U1ab / trigger cases.

## Merged-pack detection and deploy prompt

Two ORed signals, evaluated after a successful download:

1. the filename contains `modpack` or `merged_mod` (also `merged mod`/`merged-mod`, case-insensitive);
2. the archive (zip/7z/json archive kinds, sniffed via `archiveFormatForPath`; a bare `.pak` has no
   listing) contains an entry matching `Icarus/Content/Paks/mods/*Merged_Mod_P.pak` (`/` or `\`, any
   case). That is exactly the layout `imc deploy --compress --with-path` produces (the old
   `--withpath` alias).

A download is offered when it has a merged-pack signal OR a handler trigger. The route is decided
before the prompt:

- **repack + deploy**: `trigger === 'modpack'` (any `.MODPACKZ`, 7z or legacy zip; `deployRouteForTrigger`
  routes every modpack trigger here, and the archive sniff only decides how the initial unpack reads
  it) → the archive is repacked via `runRepackCommand` (`modInputs` = downloaded archive,
  `deploy:true`) and the resulting pak is deployed (`imc pack "<archive>" --deploy`). A legacy zip
  `.MODPACKZ` follows this exact path.
- **direct deploy**: everything else - `.MODPAK7z`/`.MODPAKZ` (`modpak` trigger) and ordinary
  merged-looking archives without a trigger - goes through `runDeployCommand` (`imc deploy
  "<archive>"`); containers that already hold a `.pak` deploy as-is (no merge/extract/repack).
  Deploy only collects `.pak` files + UE4SS components, so a compressed deploy archive's basic
  `IMC_Merged_Mod.EXMOD` entry is ignored and never copied into the target.
- Both routes scope the deploy host/runtime to the chosen target: `gameModsDir`, `win64Dir`,
  `ue4ssCfg` and `ue4ssRuntime` (`icarus_content_path`/`ue4ss_win64_dir`) are per target, so a
  game vs gameserver install never shares the wrong core/paths. The repack route passes the target
  through `RepackDeployTarget`; bundle inner builds never deploy.

Targets come from `DownloadHost.discoverDeployCandidates()` (default fallback: the configured game
mods dir). `main.ts` discovers: the configured content root (kind from `contentRootAppKind()` and
mod path from config), `icarusLogInstalls()` client/server installs, and Linux/Wine/Proton installs
from `discoverLinuxIcarusInstalls({ steamLibraries: findSteamLibraries() })`; first candidate per
kind wins and each carries `modsDir`, `contentPath`, `win64Dir`.

Interactive TTY only; the stdout notice is **bold green** (target/warnings yellow), blank lines
above/below, color via the shared `isColorEnabled()` (piped/`--json` stay byte-identical):

```text
Downloaded pack looks deployable: <archive>
  trigger: <reason> -> repack + deploy | direct deploy
  signal: <matched merged-pack signal>          (one line per signal)
  compat week: w<n> (current?) / caution: ...   (when known)
  target: <modsDir> (<kind>)                    (single target)
  target (game): <modsDir>                      (both targets)
  target (gameserver): <modsDir>

Deploy it now to game or download [Y/d]                  (single target; "gameserver" when server)
Deploy it now to Game/Server or download only [G/s/d]    (both targets)
```

- **Answer mapping** (`chooseDeployAnswer(key, candidates)`), single target: Enter/CR/LF,
  `y`/`Y`, `g`/`G`, `s`/`S` → deploy; `d`/`D`, `n`/`N`, Esc/any other/null → download only.
  Both targets: Enter, `g`/`G` → game; `s`/`S` → gameserver; everything else (including `y`/`Y` and
  `d`/`n`/Esc/other) → download only. The answer key is not echoed; the run prints
  `Not deployed. Deploy later with: <hint>` when declined. A confirmed deploy failure (either
  route) sets the summary's `deployFailed` and exits `3`.
- **Hints**: non-TTY prints `no terminal - not prompting. Deploy later with: <hint>`; an
  unconfigured/missing target prints `game mods dir is not configured - deploy later with: <hint>`
  (direct adds ` --target <folder>`). `<hint>` is `imc pack "<archive>" --deploy` on the repack
  route, else `imc deploy "<archive>"`.
- `--json` never prompts; the per-name record carries `mergedPack`, `deploySignals`,
  `deploySuggested` and (with a trigger) `handlerTrigger`/`triggerReason`/`deployRoute`; the
  summary carries `deployFailed`. Tests: `test_handler_deploy_prompt.mjs` (53: prompt text + answer
  keys + `deployRouteForTrigger`), `test_imc_handler.mjs` (168: trigger/suffix classification +
  detection), `probe_deploy` (105: presets/verbatim), `probe_pack_command_e2e` (156: incl. legacy
  zip `.MODPACKZ` repack, V12z).

## Compatibility week (0.2.193)

A downloaded archive whose **name** carries a `w<n>` token declares the content week it was built for:
`Icarus server modpack - w262.7z`, `Name_w260_P.pak`, `Name(w249).zip`. `compatWeekFromName()`
(`app/mods/mod_match.ts`) accepts `.7z`/`.zip`/`.pak` names only (never free text or a URL tail), a
`w` + 2-4 digits delimited on both sides, and the LAST token wins; leading zeros drop and zero is
ignored. It is a read-only REPORT: the name/version identity behind `stripImmNameSuffixes` /
`cleanIdStem` is unchanged, because carving ` - w262` out of a name would change the mod's id.
`synthesizedUrlEntry` fills `entry.week` from it only when the source entry declares no week, so the
sidecar and `--json` carry e.g. `week: "262"`.

The deploy notice adds `compat week: w<n>`, marks `(current)` when it equals `cachedContentWeek()`, and
on a mismatch prints `caution: built for w<n>, the current content week is w<m> - it may not load in
this game build`. The caution is informational: the offer, prompt, deploy path and exit codes are
unchanged, and a ready-made merged pack (`IMC_Merged_Mod_P.pak` already inside) still deploys as-is -
no merge, extract or repack.

## Security and reversibility

- Any web page can launch a registered scheme: treat the URI as untrusted, never interpolate it into
  a shell, never accept flags or path traversal. Exactly one `http(s)` URL operand is allowed (no
  other scheme); it is downloaded, never executed.
- A page can therefore trigger an arbitrary `http(s)` download. Auto-deploy stays prompt-guarded
  (default No) and the held console shows what is running - per-user only, no HKLM. The `nxm://`
  handler is opt-in only (never registered by `setup all`) and registering it replaces
  Vortex/Mod Organizer as the current user's handler; `--unregister` removes imc's own key/file and
  restores the saved previous handler registration when one was backed up.
- A non-Icarus `nxm://` link is forwarded as one raw argument (argument array, never a shell)
  to the cached previous handler saved by `setup nxm-handler`; its `key`/`expires` pair is never
  stored, logged or echoed, and user-facing text uses the credential-free display.

## Where it lives

| area | file |
| --- | --- |
| grammar (`parseImcUri`, `imcUrlOperand`, `argvHasHandlerUri`), detection, scheme table (`IMC_HANDLER`/`NXM_HANDLER`), per-scheme plans, injected-IO executor, `handlerRegistered`, previous-handler capture/restore, restore-file helpers | `app/platform/imc_handler.ts` |
| non-Icarus `nxm://` forwarding (Windows `.reg` command decode, Linux `.desktop`/XDG lookup, command quoting/field codes, detached spawn, cache validation, error keys) | `app/platform/nxm_forward.ts` |
| Vortex previous-handler toggle (exe from cached backup, `Vortex.exe --get settings.downloads` key probe, `--set <key>=false|true`) | `app/platform/vortex_nxm.ts` |
| console hold (`shouldHoldImcWindow`, `holdImcUriWindow`, countdown `formatCountdownClock`/`formatAutoCloseLine`) + handler result helpers (`formatHandlerDownloadResult`, `colorHandlerResult`, `isHandlerTextRun`); `listArchiveEntries()` | `app/platform/imc_window.ts`, `app/platform/zip_tools.ts` |
| `nxm_forward_timeout` config key + `nxmForwardTimeoutSec()` (`parseMmSsSeconds`, invalid warn + package-default fallback, passed through `ModsDownloadHost.nxmForwardTimeoutSec`) | `app/package.json`, `app/core/utils.ts`, `app/main.ts`, `app/commands/mods_download.ts` |
| setup steps (`setup_imc_handler.ts`, `setup_nxm_handler.ts` with the `setup all` info block, token validation, handler restore file, dry-run) + `setup all` + help rows | `app/commands/setup_imc_handler.ts`, `app/commands/setup_nxm_handler.ts`, `app/commands/setup__steps.ts`, `app/commands/usage.ts` |
| `imc://` intake + post-download prompt + non-Icarus `nxm://` forwarding dispatch/JSON/result lines; result line + hold call sites | `app/repos/downloads.ts` (`downloadModsByName`, `maybeOfferDeploy`), `app/commands/mods_download.ts`, `app/main.ts` (`main().catch`) |
| compat-week inference from an archive name | `app/mods/mod_match.ts` (`compatWeekFromName`) |
| deploy reuse | `app/commands/deploy.ts` (`runDeployCommand`) |
| tests | `tests/test_imc_handler.mjs` (unit, 135), `tests/test_nxm_forward.mjs` (88: forwarding parsers/XDG/Icarus-only guard/cache errors/real spawn/download flows), `tests/test_setup_nxm_handler.mjs` (172: token validation, handler snapshot/restore/dry-run/corrupt restore file, Vortex toggle), `tests/test_vortex_nxm.mjs` (34: backup exe extraction, key probe, toggle/errors), `tests/probe_imc_handler.mjs` (41), `tests/test_setup_download_progress.mjs` (27), `tests/probe_command_help.mjs`, `tests/probe_command_golden.mjs` |

## Implementation decisions

| # | decision |
| --- | --- |
| D1 | CLI target `imc-handler`; docs expand it to "`imc://` protocol handler" |
| D2 | macOS instructions-only in v1 |
| D3 | canonical `imc://download/<encoded>`; short `imc://<mod>` accepted |
| D4 | prompt default **No** |
| D5 | prompt for every `mods download` with a detected merged pack, TTY only |
| D6 | do **not** reuse the repack `--deploy` flag on download; the prompt calls deploy explicitly |
| D7 | unsupported OS in `setup all` is information, not failure |
| D8 | non-TTY: no prompt, print the `imc deploy` hint |
| D9 | `--unregister` / `--dry-run` are handler-only, reversible |
| D10 | confirmed deploy failure = exit `3`; decline/no prompt keeps the download's 0/1/2 |
| D11 | one `http(s)` URL operand accepted (raw + browser-normalized + `download/`-prefixed); downloaded through the plain URL path, percent-encoding kept, 2048-char cap |
| D12 | every non-http(s) scheme stays rejected - this **retires** the old "never accept nested schemes" rule |
| D13 | console hold for any `imc://` invocation, TTY + non-`--json` only, implemented in the CLI (no registry change) |
| D14 | the compat week is inferred from an archive name (`.7z`/`.zip`/`.pak`, delimited `w` + 2-4 digits, last token wins) as a read-only report; the identity parser stays untouched and a mismatch only adds a caution line |
| D15 | `nxm-handler` is a second target over the same scheme table/executor: opt-in only, NEVER registered by `setup all` (which prints what it is good for + the install hint), replaces Vortex/Mod Organizer, `--unregister` removes imc's own key/file and restores the saved previous handler registration; only the `icarus` domain resolves normally, while since 0.2.220 a valid non-Icarus `nxm://` link (any other game domain or foreign host) is forwarded to the cached previous handler (D19) |
| D16 | console hold is keyed on `argvHasHandlerUri` (`imc:` or `nxm:`); `nxm://` adds no new download grammar - the handler runs `mods download "%1"`, which already validates Nexus links/credentials |
| D17 | `nxm-handler` optional `<token>` saves to config `nexusmods_apikey` (the API key is never backed up); a pre-existing foreign handler registration is saved once before registration to `<app_temp_dir>/nxm_handler_restore.json` (Windows full `reg.exe export` of `HKCU\Software\Classes\nxm`, Linux previous `xdg-mime` default); repeated registrations keep the original restore file, none is written for no/own handler; `--unregister` clears `nexusmods_apikey` (`null`), restores the saved handler, then removes the restore file; a corrupt restore file aborts `--unregister` unchanged (registration replaces it when a foreign handler is captured, removes it when none/own), a failed restore keeps it; dry-run/`setup all` change nothing; token never echoed; MCP exposes it as write-only `token` |
| D18 | handler text runs (`argvHasHandlerUri`, non-`--json`) end with one blank line then one line: green `Downloaded mods: <operands>` on full success, red `Failed to download: <failed>` / partial / `Deploy failed` / `No mods downloaded` otherwise; top-level errors use the same blank line + red line (`Main error: <message>` for unexpected errors, no stack); JSON unchanged |
| D19 | (0.2.220) valid non-Icarus `nxm://` links (any parsed domain other than `icarus`, incl. other NexusMods game domains even when configured as `nmr`, and foreign hosts; `isIcarusNxmDomain`) are forwarded raw to the previous handler saved in `<app_temp_dir>/nxm_handler_restore.json` instead of resolving/failing; malformed links and collections keep existing paths; Windows decodes the saved `.reg` `shell\open\command` (`%1`/`%L`, append if absent), Linux locates the saved `*.desktop` via XDG dirs and expands `Exec` field codes; detached argv spawn, never a shell, raw URI (incl. `key`/`expires`) never logged/echoed, success only after `spawn`; errors `NXM_FORWARD_NO_HANDLER` (missing cache), `NXM_FORWARD_INVALID_CACHE` (corrupt/mismatched platform/unusable backup), `NXM_FORWARD_FAILED` (missing desktop entry/spawn failure); forwarded success = JSON `{ok:true,error:null,name,archive:null,forwarded:true}` + optional `summary.forwarded` count, exit by failed count (`0` forwarded-only), human `Forwarded to previous nxm:// handler: <operands>` |
| D20 | (0.2.221) when the cached previous handler is Windows `Vortex.exe` (basename from the backup's decoded `shell\open\command`, never hardcoded), `setup nxm-handler` runs `Vortex.exe --get settings.downloads` then `--set settings.nexus.associateNXM=false` (or `settings.downloads.handleProtocol=false` when the probe reports that legacy key) after a successful registration so Vortex does not re-register itself on start; `--unregister` sets the same key `true` after a successful handler restore; missing exe/CLI/spawn failure only warns (registration/restore still succeeds), failed restore skips the toggle, dry-run prints the plan without launching Vortex, non-Vortex/Linux backups are untouched |
| D21 | (0.2.226) forwarded-only non-Icarus `nxm://` runs (`forwardedNames.length > 0 && downloaded.length === 0 && failedNames.length === 0 && !deployFailed`) skip the closing blank + result/summary line in both handler text and normal text, so only the per-item `Forwarded to previous nxm:// handler: <shown>` line remains (JSON unchanged); `DownloadRunResult` adds `forwardedOnly?: true` only when true. An OS-launched forwarded-only console (`shouldHoldImcWindow`) replaces the keypress hold with a live `Closing in mm:ss...` countdown (`formatAutoCloseLine`, `\r` in-place updates, 1000 ms per tick) that auto-closes after config `nxm_forward_timeout` (`"mm:ss"`, default `"00:04"`; invalid values warn and fall back to the package default; `0` closes at once); non-forwarded handler runs keep `Press any key to close this window...`, `--json`/non-TTY/MCP never hold |
