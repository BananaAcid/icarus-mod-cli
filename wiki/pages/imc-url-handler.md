---
type: entity
area: setup
updated: 2026-12-16
sources: [app-changelog-2026-12-02, 2026-12-04-todo-download-nxm-nexus, 2026-12-04-todo-imc-handler, 2026-12-16-imc-url-operand]
as-of: 0.2.193
---

# `imc://` protocol handler and merged-pack deploy prompt

`imc setup imc-handler` registers `imc://` as a **per-user OS URL-scheme (protocol) handler** that
runs `imc mods download "<uri>"`. The same URI forms work manually. An operand is either one mod name
or one `http(s)` URL. After a download that looks like a merged mod/modpack, an interactive terminal
is asked whether to deploy it; an `imc://`-launched run holds its console open before exiting.

- CLI target: **`imc-handler`**. User-facing text always says "the `imc://` protocol handler"
  (`handler` alone is code jargon for a command/request function).
- `nxm://` stays **input only**: no handler is installed, and `nxm-handler` is not part of
  `setup all` (see [Nexus links](imc-nexus-links.md)).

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
deploy prompt would flash by unread. When the invocation carried an `imc://` operand the run prints
`Press any key to close this window...` and waits for one keypress before exiting - on
`runModsDownload`'s explicit exit **and** in `main().catch(...)` before `process.exit(1)`, so grammar
errors stay readable too. Gates: stdin **and** stdout must be TTYs and `--json` must be off, so
piped/redirected runs, the MCP surface and every probe never block. It is purely in-CLI - no
registry/`.desktop` change, so `setup imc-handler` does not need to be re-run.

## Platform registration

| platform | mechanism | scope |
| --- | --- | --- |
| Windows | `HKCU\Software\Classes\imc` with `URL Protocol=""`, `DefaultIcon`, `shell\open\command = "<exe>" <prefix> mods download "%1"` | no admin, per user |
| Linux | `$XDG_DATA_HOME/applications/imc-handler.desktop` (`MimeType=x-scheme-handler/imc;`, `Terminal=true`) + `xdg-mime default` | no root, per user |
| macOS | instructions only: an `.app` bundle with `CFBundleURLTypes` + LaunchServices is required; a bare binary cannot own a scheme | no write |

`--unregister` removes only imc's own key/file (a missing key/file is a clean no-op).
`--dry-run` prints the exact registry values / `.desktop` content and changes nothing.
Re-running is idempotent. Executables are registered as **absolute** paths: a compiled binary is
itself; a source checkout registers `<bun.exe> <absolute imc.ts>`. Re-run the step after moving the
executable.

MCP: the typed `imc_setup` tool exposes `target: "imc-handler"` plus `unregister`/`dryRun`; `imc_run`
reaches the same CLI surface. A handler download over MCP is `--json`, so it never prompts and never
holds the console - the deploy suggestion is reported as data.

`setup all` runs the step on supported platforms. An unsupported platform is information, not a
setup failure.

## Merged-pack detection and prompt

Two ORed signals, evaluated after a successful download:

1. the filename contains `modpack` or `merged_mod` (also `merged mod`/`merged-mod`, case-insensitive);
2. the archive (`.zip`/`.exmodz`/`.exmod`; a bare `.pak` has no listing) contains an entry matching
   `Icarus/Content/Paks/mods/*Merged_Mod_P.pak` (`/` or `\`, any case). That is exactly the layout
   `imc deploy --compress --withpath` produces.

Interactive TTY only, showing the archive, the matched signal and the target folder:

```text
Deploy it now? [y/N]
```

Default **No**. Yes runs the normal deploy path to the configured game mods dir; a confirmed deploy
failure exits `3`. No/non-TTY prints `imc deploy "<archive>"`. `--json` never prompts; the per-name
record and the summary carry `mergedPack`, `deploySignals`, `deploySuggested` (and `deployFailed` in
the summary). The notice block is a **human result**, so it goes to stdout like the rest of the
`mods download` report (stderr is painted red by Bun and reserved for negative outcomes). The
notice is **bold green** and the question **yellow**, each with a blank line above and below; the
color gate is the shared `isColorEnabled()`, so piped/`--json` runs stay byte-identical.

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
  (default No) and the held console shows what is running - per-user only, no HKLM, no `nxm` key.

## Where it lives

| area | file |
| --- | --- |
| grammar (`parseImcUri`, `imcUrlOperand`, `argvHasImcUri`), detection, plans, injected-IO executor | `app/platform/imc_handler.ts` |
| console hold (`shouldHoldImcWindow`, `holdImcUriWindow`); `listArchiveEntries()` | `app/platform/imc_window.ts`, `app/platform/zip_tools.ts` |
| setup step + `setup all` + help rows | `app/commands/setup_imc_handler.ts`, `app/commands/usage.ts` |
| `imc://` intake + post-download prompt; hold call sites | `app/repos/downloads.ts` (`downloadModsByName`, `maybeOfferDeploy`), `app/commands/mods_download.ts`, `app/main.ts` (`main().catch`) |
| compat-week inference from an archive name | `app/mods/mod_match.ts` (`compatWeekFromName`) |
| deploy reuse | `app/commands/deploy.ts` (`runDeployCommand`) |
| tests | `tests/test_imc_handler.mjs` (unit), `tests/probe_imc_handler.mjs`, `tests/probe_command_help.mjs`, `tests/probe_command_golden.mjs` |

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
