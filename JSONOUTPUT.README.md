# `imc --json` output layout

`--json` / `-j` is accepted on every command. Standard output is always a single valid JSON
document; human progress, warnings and errors go to **stderr**. Exit codes are unchanged by
`--json`.

Bare `imc` (no arguments) is not a JSON surface: without a `DO_SETUP` trigger it prints the human
usage screen and exits `0`; with a `DO_SETUP` file next to the binary or `IMC_DO_SETUP` it runs the
desktop first-run flow (`setup all` + extras, then the update offer / `setup repos` + `setup mods`
on later starts) and prints human text only.

This page is the reference for every command's `--json` shape: the commands overview, the general
streamed layout (streamed row list + nested `summary`), the single-document summary commands, the
unchanged info surfaces, message keys, MCP parsing and exit codes.

**Human output markers `[<Tag>]`**: the non-`--json` output of the approved commands (repack/merge,
`pack`, `deploy`, `mods extract`/`update`/`download` with names, `convert`/`--verify`, `setup
<target>`/`all`) prefixes every non-empty line with one leading `[Tag]` or composite `[Tag] [Sub]`
marker (`[Pack]`, `[Deploy]`, `[Extract]`, `[Download]`, `[Download] [Mod  i/N]` per named
download item, `[Update]`, `[Update] [Mod  i/N]` per downloaded update item, `[Convert]`,
`[Convert] [Verify]`, `[Setup] [<subcommand>]` incl. `[Setup] [all]`); stderr error lines add `[ERROR]` after the tag/sub (`[Tag] [ERROR] rest` or
`[Tag] [Sub] [ERROR] rest`, bold bright red), stderr warning lines add `[WARNING]` in bold yellow
(`console.warn` or a `Warning:`/`WARNING:` line on the error stream, redundant prefix dropped;
Pack keeps `[Pack] [WARN]`), and setup info-only blocks put `ℹ️` after the tags on the first
non-empty line with the message text bold cyan, see `COMMANDS.README.md`).
Under `--json` markers are NEVER emitted: every JSON string, warning array
and error triplet stays raw, human stderr lines are unmarked, and setup step `details[]` holds the
raw human lines logged while the step ran.

## Commands overview

Every JSON surface at a glance. "Streamed" = one valid JSON document grown line by line (rows,
`,` lines, closing `ok`/`error` and `summary`); "single" = one whole document printed at once.
The Command column links to the detailed section below.

| Command | Example invocation | Layout | List key |
| --- | --- | --- | --- |
| [Repack / merge](#json-repack) | `imc DemoMod --json` | streamed | `mods` |
| [Pack container / bundle](#json-pack) | `imc pack DemoMod --type exmod --json` | streamed | `mods` |
| [Convert](#json-convert) | `imc convert DemoMod --json` | streamed | `targets` |
| [Convert verify](#json-convert-verify) | `imc convert DemoMod --verify .\converted\DemoMod --json` | streamed | `targets` |
| [Deploy](#json-deploy) | `imc deploy DemoMod --target .\out --json` | streamed | `deployed` |
| [Mods download](#json-mods-download) | `imc mods download DemoMod --json` | streamed | `mods` |
| [Mods extract](#json-mods-extract) | `imc mods extract DemoMod --json` | streamed | `mods` |
| [Mods update (names)](#json-mods-update) | `imc mods update DemoMod --json` | streamed | `mods` |
| [Mods update (bare compare)](#json-mods-update-bare) | `imc mods update --json` | streamed | `mods` |
| [Mods update all / `*`](#json-mods-update-all) | `imc mods update all --json` | streamed | `mods` |
| [Setup (every target)](#json-setup) | `imc setup specs --json`, `imc setup all --json` | streamed | `steps` |
| [Unpack](#json-unpack) | `imc unpack DemoMod --json` | single | — |
| [Mods list / search](#json-mods-list) | `imc mods --json`, `imc mods Demo --json` | streamed | `mods` |
| [Downloads listing](#json-mods-download-list) | `imc mods download --json` | streamed | `mods` |
| [Extracted listing](#json-mods-extract-list) | `imc mods extract --json` | streamed | `mods` |
| [Repos](#json-repos) | `imc repos --json` | single, compact | — |
| [Mods meta (list)](#json-mods-meta-list) | `imc mods meta --json` | single, pretty | — |
| [Mods meta (write)](#json-mods-meta-write) | `imc mods meta all --json` | single, pretty | — |
| [Mods pin / unpin](#json-mods-pin) | `imc mods pin --json`, `imc mods pin DemoMod --permanent --json`, `imc mods unpin --json` | single, pretty | — |
| [Config](#json-config) | `imc config --json` | single, pretty | — |
| [Week](#json-week) | `imc week --json` | single, pretty | — |
| [Status](#json-status) | `imc status --json` | single, pretty | — |
| [Data](#json-data) | `imc data --json` | single, pretty | — |
| [Game updates](#json-game-updates) | `imc game updates --json` | single, pretty | — |
| [Update (list / install)](#json-update) | `imc update --json`, `imc update latest --json` | single, pretty | — |
| [Help / AI session](#json-help) | `imc help "how to pack?" --json`, `imc ai --json` | single, pretty | — |
| [Help prompts](#json-help-prompts) | `imc help --prompts --json` | single, pretty | — |

Exceptions: `imc -v` / `--version` always prints the plain version line, `imc -h` / `--help`
prints the text help (with an optional `<command|--option>` topic: only that block, or on an
unknown topic a JSON error document when `--json` is present), and `imc start` runs the MCP server
(JSON-RPC, not this layout).

## Document layout

### Streamed documents (general layout)

Multi-item action and listing commands stream one valid JSON document line by line:

```text
{"<list>": [
<item 1>
,
<item 2>
],
[<"extra": <json>>,]
"ok": <bool>,
"error": <null|triplet>,
"summary":
<compact summary object>
}
```

- The opening line is `{"<list>": [` (`mods`, `deployed`, `targets` or `steps`).
- Each item is one compact JSON object on its own line and is **independently valid JSON**.
  A line containing only `,` separates consecutive items (there is no trailing comma after the
  last item).
- After `],` optional top-level extra keys print one per line (for example `"checkedAt"` on
  `mods update`).
- `ok` and `error` stay top-level closing keys, separate from `summary`. `error` is `null` or an
  error triplet `[kind, "SOME_KEY", "msg"]`.
- `"summary":` sits alone on a line and the compact summary object is alone on the next line, so
  reading line by line, the summary line toggles to `"summary":`. The final `}` is alone.
- The whole stdout parses as one JSON object (`JSON.parse` / `ConvertFrom-Json`), and the
  summary line after `"summary":` parses independently as a JSON object.
- Human progress never leaks onto stdout while `--json` is active.
- Every list summary carries `total` (the number of items the list reports: requested operands,
  rows, targets, steps, ...; where a command also emits a filtered/`shown` subset, `total` is the
  full count).

Example (`imc mods download DemoMod MissingMod --json`, exit `2`):

```json
{"mods": [
{"ok":true,"error":null,"name":"DemoMod","archive":"C:\\imc-demo\\downloads\\DemoMod.EXMODZ","version":"2.0","author":"Tester","week":"262","repo":"http://127.0.0.1:28123/modinfo.json","mergedPack":false,"deploySignals":[],"deploySuggested":false}
,
{"ok":false,"error":["error","MOD_NOT_FOUND","Mod not found in repos: MissingMod"],"name":"MissingMod","archive":null}
],
"ok": false,
"error": null,
"summary":
{"downloaded":1,"failed":1,"total":2,"deployFailed":false}
}
```

The line `{"downloaded":1,"failed":1,"total":2,"deployFailed":false}` is independently parseable
JSON. When any operand was a non-Icarus `nxm://` link routed to the cached previous handler
(0.2.220), each forwarded success is a row
`{"ok":true,"error":null,"name":"nxm://<domain>/mods/<id>[/files/<fid>]","archive":null,"forwarded":true}`
and the summary gains `"forwarded": <count>` only when non-zero (`downloaded`/`failed` exclude
forwarded items; a failed forward counts in `failed` and carries `NXM_FORWARD_NO_HANDLER`,
`NXM_FORWARD_INVALID_CACHE` or `NXM_FORWARD_FAILED`). A forwarded-only run is `ok: true` with exit
`0`. See [url handler](wiki/pages/imc-url-handler.md) for the full forwarding contract.

### Single-document summary commands

Commands that emit one result document (no streamed list) close with the same tail concept,
printed pretty (2-space indent) with an inline `"summary": {` object:

- Action/single-result commands keep `ok` and `error` at top level, then `summary` (`unpack`).
- Summary-only info commands (`repos`, `mods meta`, `mods pin`/`unpin`) nest totals under
  `summary` and do **not** add `ok`/`error` (`repos` is compact single-line, the others pretty).

Because these are pretty multi-line documents, the summary object is not on a single standalone
line; parse the whole document instead. `pack`/`repack`, `convert`, `convert --verify` and
`deploy` are streamed documents (see above), not single-document commands.

### Rows

Every multi-item action row starts with the same basics:

- `ok` — boolean; `ok: true` implies `error: null`.
- `error` — `null` or an **error triplet** `[kind, "SOME_KEY", "msg"]`:
  - `kind` is `"warning"`, `"error"` (per-item failure), or `"abort"` (this item/run triggered the
    abort);
  - the second element is a stable upper-snake message key;
  - the third element is the human-readable message.
- `name` — the item name (mod name, archive basename, deploy artifact, setup step, convert
  target).
- payload fields — item-specific (see per-command sections).

Pack/repack and pack-container rows are objects too: `ok`, `error`, `name`, `dir`, `originInput`
(and optional `sourcePakPath` when a payload-only single-mod `.pak` input was copied byte-for-byte).
Setup step rows are objects: `ok`, `error`, `name` and `details`, a string array holding the same
human lines the step logged to the terminal (stderr under `--json`), in order.

Failure rows keep the leading keys plus `null` placeholders for payload fields they could not
produce (`archive: null`, `dir: null`, `installed: null`, `repo: null`, `container: null`,
`pak: null`). Purely informational listing rows (search/listing results) carry only payload
fields, no `ok`/`error`.

### Summary and `error`

The summary object holds counts, flags and run metadata; it never repeats the item list or
per-item messages. Closing `ok` is the command verdict. Closing `error` is `null` on normal
batch outcomes (including `ok: false` with exit `0/1/2`) and carries an `["abort", "KEY", "msg"]`
triplet only where the non-`--json` run aborts or exits on an operation error. Explicit
filter-miss/usage aborts also use a triplet (`["error", "UPDATE_FILTER_NO_MATCH", ...]` for a
`mods update` filter miss) while still completing the JSON document.

Uncaught top-level errors while a stream is open close it with
`["abort", "COMMAND_ABORTED", "<message>"]`; a single-document fallback emits
`{ok:false, error:["abort","COMMAND_ABORTED","<message>"], summary:{}}`.

### Timestamps

All `--json` timestamps are ISO 8601 strings (`new Date(...).toISOString()`, e.g.
`"2026-12-15T12:45:01.926Z"`), never raw epoch milliseconds. `mods update` reports the check time
as `checkedAt` (top-level extra before `ok`); `status`, `data`, `game updates` and `update`
already use ISO (`checkedAt`, `buildAt`, `releasedAt`, `installedAt`, `createdAt`).

## Action commands

<a id="json-repack"></a>

### 🟡 Repacking: `imc <mod> ... --json`

Example: `imc DemoMod --json` (single mod) or `imc DemoMod OtherMod --out Pack_P.pak --json`
(merge). Streams `mods` — one object row per input mod in final merge order: `{ok, error, name,
dir, originInput, sourcePakPath?}`. Exit `3` on failure. Success:

```json
{"mods": [
{"ok":true,"error":null,"name":"DemoMod","dir":"C:\\imc-demo\\extracted\\DemoMod","originInput":"DemoMod"}
],
"ok": true,
"error": null,
"summary":
{"pak":"C:\\icarus\\Icarus\\Content\\Paks\\DemoMod_P.pak","deployed":"C:\\icarus\\Icarus\\Content\\Paks\\DemoMod_P.pak","week":"262","engine":null,"modpack":null,"total":1,"warnings":[]}
}
```

Row fields: `ok` (always `true` for rows emitted after source resolution succeeded), `error:
null`, `name`, `dir` (resolved source dir), `originInput` (the operand that produced the source),
optional `sourcePakPath` (set when a payload-only single-mod `.pak` input is copied as-is).
`modpack` is omitted when absent. `total` is `packMods.length` (the inputs in the pack).
Failure closes the stream with `ok: false`, `error: ["abort","PACK_FAILED", msg]`, summary
`{"pak":null,"deployed":null,"week":"262","engine":null,"modpack":null,"total":<n>,"warnings":[...]}`
(the `bundle` variant adds `bundle: null`). Nested bundle inner builds stay silent (no second
JSON document).

**Online fallback (repack / pack)**: a mod that misses locally is downloaded from the repos
automatically (a `nexus://`/`nxm://` operand resolves online directly; unpinned constituents fall
back the same way, pinned ones never download a different version). Download progress lines go to
stderr; on a failed online attempt the deferred local-miss report and the online miss/failure lines
are warnings (`summary.warnings`), and a failed first input still closes with `PACK_FAILED`. A
free-account NexusMods 403 without `--nexusmods-allow-open` reports the needs-flag error
(`--nexusmods-allow-open`); premium/API-key downloads need no flag.

<a id="json-setup"></a>

### 🟡 `imc setup <target> --json`

Example: `imc setup specs --json`, `imc setup all --json`. Streams `steps` for every target
including `setup all` (the `setup all` chain carries the informational `rclone`, `wiki`, `autocomplete` and
`nxm-handler` rows; `duckcli` is never part of `setup all`). `setup rclone now` downloads the pinned rclone into
`rclone_dir` and reports a download/unpack/verify failure as a failed `rclone` step row (exit `3`). `imc setup autocomplete --show` is the one exception: it prints a raw
completion script and refuses `--json` (exit `1`); without `--show`, `setup autocomplete` streams
the same document and its `details` carry the wrote/already-up-to-date script and profile lines.
Exit `0` success, `3` failure (or check mismatch). `error` is `null` or
`["abort","SETUP_<STEP_UPPER_SNAKE>_FAILED","…"]` (fallback `SETUP_FAILED`). No top-level
`target`/`warnings`/`engine`. Every step row carries `details: string[]` — the human lines logged
while that step ran (same text as stderr), in order. Lines logged after the step loop (setup-all
footer, engine fingerprint, missing-pak-tool failure) are not attached to the last step.

```json
{"steps": [
{"ok":true,"error":null,"name":"specs","details":["Setup specs: EXMOD file specification written to C:\\icm\\temp\\exmod-specs.md"]}
],
"ok": true,
"error": null,
"summary":
{"target":"specs","total":1,"warnings":[]}
}
```

Setup failure:

```json
{"steps": [
{"ok":false,"error":["abort","SETUP_UE4SS_FAILED","download failed"],"name":"ue4ss","details":["Setup ue4ss: download failed"]}
],
"ok": false,
"error": [
  "abort",
  "SETUP_UE4SS_FAILED",
  "download failed"
],
"summary":
{"target":"ue4ss","total":1,"warnings":["download failed"]}
}
```

Summary: `...ctx.resultExtra` (target-specific report fields, e.g. `repak --check` `check`,
`installed`, `pinned`, `matches`; `ue4ss` status/install/uninstall fields or `action`/`code` on
failure - the direct `ue4ss` install report includes the ZIP extraction `backend`/`durationMs`),
`target`, `total` (number of step rows), `warnings`, and `engine` only on `setup all`.

<a id="json-mods-download"></a>

### 🟡 `imc mods download <names> --json`

Example: `imc mods download DemoMod MissingMod --json`. Streams `mods`. Exit `0` all ok, `1` all
failed, `2` partial (`3` when a requested post-download deploy failed).

```json
{"mods": [
{"ok":true,"error":null,"name":"DemoMod","archive":"C:\\imc-demo\\downloads\\DemoMod.EXMODZ","version":"2.0","author":"Tester","week":"262","repo":"http://127.0.0.1:28123/modinfo.json","mergedPack":false,"deploySignals":[],"deploySuggested":false,"browserOpened":true,"fileId":429}
,
{"ok":false,"error":["error","MOD_NOT_FOUND","Mod not found in repos: MissingMod"],"name":"MissingMod","archive":null}
],
"ok": false,
"error": null,
"summary":
{"downloaded":1,"failed":1,"total":2,"deployFailed":false}
}
```

Row fields: `ok`, `error`, `name`, `archive`, `version`, `author`, `week`, `repo`, `mergedPack`,
`deploySignals`, `deploySuggested`; optional `browserOpened`, `fileId`, and for a handler trigger
(`?modpack`/`#modpack`/`?modpak`/`#modpak` suffix, a `modpack` URI substring, or a `.modpak7?z`
extension) `handlerTrigger` (`"modpack"` | `"modpak"`), `triggerReason` (human text), and
`deployRoute` (`"repack"` for every modpack trigger - 7z or legacy zip `.MODPACKZ` - else `"deploy"`). A handler
trigger sets `deploySuggested: true` even when `mergedPack` is false. Failure rows carry
`archive: null` and a key (`MOD_NOT_FOUND`, `NEXUS_NEEDS_FLAG`, `DOWNLOAD_FAILED`, …). A forwarded
foreign `nxm://` success carries only `ok`, `error: null`, `name`, `archive: null`, `forwarded: true`
(no `version`/`author`/`week`/`repo` keys).

Summary: `ok` (`failed === 0 && !deployFailed`), `error` (`["abort","DEPLOY_FAILED","…"]` when a
requested deploy failed, else `null`), `downloaded`, `failed`, `total` (requested operands),
`deployFailed`, plus optional `forwarded` when > 0.

<a id="json-mods-extract"></a>

### 🟡 `imc mods extract <names> --json`

Example: `imc mods extract DemoMod MissingMod --json`. Streams `mods`. Exit `0` all extracted, `1`
all failed, `2` partial.

```json
{"mods": [
{"ok":true,"error":null,"name":"DemoMod","dir":"C:\\imc-demo\\extracted\\DemoMod","ue4ss":[],"backend":"zip-inbuild","durationMs":12}
,
{"ok":false,"error":["error","MOD_NOT_FOUND","No downloaded file found for: MissingMod (expected in C:\\imc-demo\\downloads )"],"name":"MissingMod","dir":null,"ue4ss":[],"backend":null,"durationMs":null}
],
"ok": false,
"error": null,
"summary":
{"extracted":1,"failed":1,"total":2,"durationMs":18}
```

Row fields: `ok`, `error`, `name`, `dir`, `ue4ss`, `backend` (extraction backend used, or `null` when
extraction never ran), `durationMs` (extraction time in ms, or `null`). Summary: `ok`
(`failed === 0`), `error` (`null`), `extracted`, `failed`, `total`, `durationMs` (total run time in
ms).

<a id="json-mods-update"></a>

### 🟡 `imc mods update <names> --json`

Example: `imc mods update DemoMod --json`. Streams `mods`. Exit `0` all updated, `1` all failed,
`2` partial.

```json
{"mods": [
{"ok":true,"error":null,"name":"DemoMod","installed":"1.0","repo":"2.0"}
,
{"ok":false,"error":["error","MOD_NOT_FOUND","Mod not found in repos: MissingMod"],"name":"MissingMod","installed":null,"repo":null}
],
"ok": false,
"error": null,
"summary":
{"updated":1,"failed":1,"total":2}
}
```

Row fields: `ok`, `error`, `name`, `installed`, `repo` (plus optional per-run extras such as
`pin`/`browserOpened` when applicable). Summary: `ok` (`failed === 0`), `error` (`null`),
`updated`, `failed`, `total`.

<a id="json-mods-update-bare"></a>

### 🟡 Bare `imc mods update --json`

Example: `imc mods update --json`. Compares every downloaded mod against the online repos
(informational, exit `0`). Streams `mods`; each row is a compare record (no `ok`/`error` basics).
The closing tail has the `checkedAt` extra, `ok: true`, `error: null` and a nested summary;
`total` is the number of checked mods and `shown` the number emitted after `--simple`.

```json
{"mods": [
{"name":"DemoMod","id":"Owner/DemoMod","downloadedVersion":"2.0","onlineVersion":"2.0","extractedVersion":"2.0","compares":[{"source":"downloaded","kind":"same","text":"2.0 = 2.0"},{"source":"extracted","kind":"same","text":"2.0 = 2.0"}]}
],
"checkedAt": "2026-12-19T12:45:01.926Z",
"ok": true,
"error": null,
"summary":
{"upToDate":1,"updates":0,"warnings":0,"total":1,"shown":1}
}
```

Compare row fields: `name`, `id`, `downloadedVersion`, `onlineVersion`, `extractedVersion`,
`compares:[{source,kind,text}]`, optional `pinned` (`"update"` | `"permanent"`),
`pinnedVersion`. Summary: `upToDate`, `updates`, `warnings`, `total`, `shown`.

Special cases:

- Empty store or all pinned: `{"mods": [` closes with `checkedAt`, `ok: true`, `error: null`,
  summary `{"upToDate":0,"updates":0,"warnings":0,"total":0,"shown":0}` and exit `0`.
- `-f` selecting nothing: closes with `checkedAt`, `ok: false`,
  `error: ["error","UPDATE_FILTER_NO_MATCH","No downloaded mods match the filter(s): …"]`, the zero
  summary above, exit `1`.

<a id="json-mods-update-all"></a>

### 🟡 `imc mods update all --json` (also `*`, optionally mixed with names)

Example: `imc mods update all --json`. Compares the expanded target set and re-downloads available
updates. The stream opens BEFORE any download so compare records stream as they are finished and
human download/progress lines go to stderr (never stdout). Streams `mods` (the same compare
records as bare update). The closing `summary` flattens the update-all counts after the compare
counts; here `total` is the number of expanded targets (`targets`). Exit `0` all ok/nothing to do,
`1` every candidate failed, `2` partial.

```json
{"mods": [
{"name":"DemoMod","id":"Owner/DemoMod","downloadedVersion":"1.0","onlineVersion":"2.0","extractedVersion":"1.0","compares":[{"source":"downloaded","kind":"update","text":"1.0 -> 2.0"},{"source":"extracted","kind":"update","text":"1.0 -> 2.0"}]}
],
"checkedAt": "2026-12-19T12:45:01.926Z",
"ok": true,
"error": null,
"summary":
{"upToDate":0,"updates":1,"warnings":0,"total":1,"shown":1,"targets":1,"candidates":1,"downloaded":1,"failed":0,"pinned":0,"pinnedMods":[],"updatedMods":["DemoMod"],"failedMods":[]}
}
```

Summary fields after `upToDate`/`updates`/`warnings`/`total`/`shown`: `targets`, `candidates`,
`downloaded`, `failed`, `pinned`, `pinnedMods`, `updatedMods`, `failedMods`, and
`browserOpened`/`browserOpenedMods` when a browser was opened. `ok` is
`failedMods.length === 0`; `error` is `null`. Empty targets still emit the `mods` stream with
the extra and independent `download` arrays; a filter miss uses `UPDATE_FILTER_NO_MATCH` as in
bare update (exit `1`).

<a id="json-deploy"></a>

### 🟡 `imc deploy --json`

Example: `imc deploy DemoMod --target .\out --json`. Streams `deployed` rows (one per upload
attempt). Exit `0` all uploads ok, `1` nothing deployed, `2` partial.

```json
{"deployed": [
{"ok":true,"error":null,"name":"DemoMod_P.pak","mod":"DemoMod","origin":"repacked","artifact":"DemoMod_P.pak","readme":null,"compressed":"zip","backend":"zip-inbuild","durationMs":180,"target":"game"}
,
{"ok":false,"error":["error","DEPLOY_UPLOAD_FAILED","upload failed"],"name":"Other_P.pak","mod":"Other","origin":"repacked","artifact":"Other_P.pak","readme":null,"compressed":null,"backend":null,"durationMs":null,"target":"game"}
],
"ok": false,
"error": null,
"summary":
{"withPath":false,"name":null,"verbatim":false,"readme":null,"readmeDetailed":false,"week":"262","targets":[{"target":"game","kind":"game","scheme":"local"}],"mods":[{"mod":"DemoMod","origin":"repacked","files":["DemoMod_P.pak"],"ue4ss":[],"readme":null,"backend":null,"durationMs":null}],"ue4ss":[],"errors":[],"total":2}
}
```

Row fields: `ok`, `error` (`null` or `["error","DEPLOY_UPLOAD_FAILED",msg]`), `name` (artifact
basename), `mod`, `origin`, `artifact` (basename), `readme`, `compressed` (`"7z"` | `"zip"` |
`null`), `backend`/`durationMs` (compression backend + time when `compressed` is set, else `null`),
`target`. With `--preset pak7z`/`pakz`/`exmodz` the compressed artifact basename keeps the fixed
`.MODPAK7z` / `.MODPAKZ` / `.EXMODZ` suffix regardless of an explicit `--compress` override (which
only changes the writer format reported in `compressed`). Every compressed deploy archive also
contains a basic `.EXMOD` (`IMC_Merged_Mod.EXMOD`; title `IMC Merged Mod`, `Rows` with only
`EndOfMod`, id `<owner>/<fileName>`; `--name` overrides the identity base, e.g. `w265.EXMOD`;
author/version/week come from the artifact sidecar when present, else `icarus-mod-cli` / `1.0` /
`w<week>`), flat at the archive root except `--preset exmodz` with `--with-path`, where it nests
beside the pak/readme. Direct archive deploy (handler path) ignores `.EXMOD` entries.

Summary: `ok` (`attempts > 0 && successes === attempts && modErrors.length === 0`), `error`
(`null`), `withPath` (false for a modpak preset even when `--with-path` was passed; `exmodz` keeps
`--with-path`), optional
`preset` (`"pak"` | `"7z"` | `"zip"` | `"pak7z"` | `"pakz"` | `"exmodz"`, present only when `--preset` was
given; invalid values abort with exit `1` naming the allowed values), `withUe4ss` (requested
`--with-ue4ss` operand or `null`), `name`, `verbatim`
(`true` when `--verbatim` was given: the rows carry `origin: "verbatim"`, the uploaded name is the
packed file's own basename or the `--name <base>` rename with its extension kept, and the paired
readme is `<uploaded name>.md` or the `--readme` template, which only names an existing readme and
never generates one), `readme`,
`readmeDetailed` (`true` when `--readme-detailed` was given), `week`, `targets`, `mods`, `ue4ss`,
`errors`, `total` (number of streamed `deployed` rows), optional `core` (last local game-target
auto-install action `{state, action, version, previousVersion, command, targets[]}`; `targets` is
`coreAuto` `[{target, action, version, previousVersion, ok, error?}]`), optional `coreInclude`
(`--with-ue4ss` summary `{version, asset, source, verified, sha256}`), optional `engine`. Each
`mods[]` entry also carries `backend`/`durationMs` - the extraction backend/time when the artifact
came from a source archive (`null` otherwise). With
`--readme-detailed` the generated readme is the upload source; `mods[].readme` still reports the
original paired readme path. Early aborts still
emit a valid empty `deployed` stream with `ok: false`, `error` triplet `DEPLOY_NO_TARGET` /
`DEPLOY_NO_MOD` / `DEPLOY_NO_ARTIFACTS` and the available `summary` metadata (`total: 0`). A
post-download deploy failure from `mods download` uses `DEPLOY_FAILED` on that command's closing
doc.

<a id="json-unpack"></a>

### 🟡 `imc unpack --json`

Example: `imc unpack DemoMod --json`. Single-document summary command (pretty):
`{ok, error, summary:{outDir, target, backend, durationMs}}`, exit `0` success, `1` failure.

Success:

```json
{
  "ok": true,
  "error": null,
  "summary": {
    "outDir": "C:\\imc-demo\\extracted\\DemoMod",
    "target": "C:\\icarus\\Icarus\\Content\\Paks\\DemoMod.EXMODZ",
    "backend": "zip-inbuild",
    "durationMs": 123
  }
}
```

Failure:

```json
{
  "ok": false,
  "error": [
    "abort",
    "UNPACK_NOT_FOUND",
    "no downloaded file found"
  ],
  "summary": {
    "outDir": null,
    "target": "MissingMod",
    "backend": null,
    "durationMs": null
  }
}
```

Error keys: `UNPACK_REQUIRES_MOD`, `UNPACK_URL_FETCH_FAILED`, `UNPACK_AMBIGUOUS_OPERAND`,
`UNPACK_NOT_FOUND`, `UNPACK_FAILED`. `outDir`/`target`/`backend`/`durationMs` are `null` when not
yet resolved; a failure during extraction keeps the attempted backend and elapsed time.

<a id="json-convert"></a>

### 🟡 `imc convert --json` (report)

Example: `imc convert DemoMod --format auto --json`. Streams `targets`. The written
`convert-report.json` file keeps its own shape
(`{base, mod, format, diff, targets:[...], summary:{total,converted,unchanged,incomplete,skipped,refused}, engine?}`);
only stdout uses the layout below. Exit code follows the conversion verdict (`0` ok, `1`
incomplete/refused failures, etc.).

```json
{"targets": [
{"ok":true,"error":null,"name":"mod.dds","kind":"texture","status":"converted","ops":"resize","reason":null,"forced":false,"suppressions":[],"copied":false}
,
{"ok":false,"error":["error","CONVERT_TARGET_SKIPPED","unsupported target"],"name":"other.uasset","kind":"asset","status":"skipped","ops":"none","reason":"unsupported target","forced":false,"suppressions":[]}
],
"ok": false,
"error": null,
"summary":
{"base":"C:\\icarus\\Icarus\\Content\\Paks","mod":{"name":"DemoMod","dir":"C:\\imc-demo\\extracted\\DemoMod"},"format":"exmodz","diff":"none","total":2,"converted":1,"unchanged":0,"incomplete":0,"skipped":1,"refused":0}
}
```

Row fields: `ok`, `error` (`null` or a `CONVERT_TARGET_*` triplet), `name` (target rel path),
`kind`, `status` (`converted`/`unchanged`/`incomplete`/`skipped`/`refused`), `ops`, `reason`,
`forced`, `suppressions`, optional `copied`, optional `channel`. Failure keys:
`CONVERT_TARGET_INCOMPLETE`, `CONVERT_TARGET_SKIPPED`, `CONVERT_TARGET_REFUSED`, fallback
`CONVERT_TARGET_FAILED`. Summary: `base`, `mod:{name,dir}`, `format`, `diff`, optional `engine`,
`total`, `converted`, `unchanged`, `incomplete`, `skipped`, `refused`; `ok` is
`convertExitCode(summary) === 0`.

Early exits (usage/abort) emit a single-document error via `convertAbort`:
`{ok:false, error:["abort", KEY, msg], summary:{}}` with `CONVERT_USAGE` / `CONVERT_ABORTED`.

<a id="json-convert-verify"></a>

### 🟡 `imc convert --verify --json`

Example: `imc convert DemoMod --verify .\converted\DemoMod --json`. Streams `targets`. Exit `0`
all verified, `1` mismatch/failure.

```json
{"targets": [
{"ok":true,"error":null,"name":"DemoMod_P.pak","kind":"pak","detail":""}
,
{"ok":false,"error":["error","CONVERT_VERIFY_MISMATCH","payload missing or differs"],"name":"payload mod.dds","kind":"payload","detail":"payload missing or differs"}
],
"ok": false,
"error": null,
"summary":
{"base":"C:\\icarus\\Icarus\\Content\\Paks","mod":{"name":"DemoMod","dir":"C:\\icarus\\Icarus\\Content\\Paks"},"diff":"none","outDir":"C:\\imc-demo\\converted\\DemoMod","verified":1,"failed":1,"total":2}
}
```

Row fields: `ok`, `error` (`null` or `["error","CONVERT_VERIFY_MISMATCH",detail]`), `name`,
`kind`, `detail`, optional `channel`. Summary: `base`, `mod:{name,dir}`, `diff`, `outDir`,
`verified`, `failed`, `total`; `ok` is `failed === 0`. Early exits: `CONVERT_VERIFY_USAGE`,
`CONVERT_VERIFY_NOTHING` via `convertAbort`.

<a id="json-pack"></a>

### 🟡 `imc pack ... --json` (container and bundle)

Example: `imc pack DemoMod --type exmod --json` (container), `imc pack DemoMod --preset slimm --json`
(or its alias `--preset bundle`; same `bundle` + `bundlezip` summary) or
`imc pack DemoMod Other --type bundle --json` (bundle). Streams `mods`: one object row per input
mod in final merge order — `{ok, error, name, dir, originInput, sourcePakPath?}`, the same shape
as repack rows. On failure the open stream is closed once with `ok: false`,
`error: ["abort","PACK_FAILED", msg]` and failure summary metadata. Exit `3` on failure.

Container success:

```json
{"mods": [
{"ok":true,"error":null,"name":"DemoMod","dir":"C:\\imc-demo\\extracted\\DemoMod","originInput":"DemoMod"}
],
"ok": true,
"error": null,
"summary":
{"type":"exmod","name":"DemoMod","container":"C:\\imc-demo\\packed\\DemoMod.EXMODZ","containerType":"exmodz","ext":"EXMODZ","entries":42,"bytes":123456,"backend":"zip-inbuild","durationMs":42,"withData":false,"week":"262","delta":{"tables":[]},"ue4ss":[],"core":null,"total":1,"warnings":[]}
}
```

Bundle success adds `conflicts:[{name,kept,skipped}]` and
`bundle:{mods:[...],file:"…",archives:[...]}` alongside the same fields with
`containerType:"bundlezip"`. Container summary may carry `conflicts` only when non-empty.
`core` is the `--with-ue4ss` summary `{version, asset, placement, folder, entry, verified, sha256}`
or `null`. `backend`/`durationMs` name the archive writer backend (`7z-binary` native 7-Zip binary,
`7z-inbuild` embedded 7z wasm, `zip-inbuild` Bun.Archive, `zip-native-<binary>` native zip tools
such as `zip-native-tar`/`zip-native-unzip`/`zip-native-bsdtar`/`zip-native-zip`) and its elapsed
time. `total` is always the input count (`packMods.length`).

Failure (container):

```json
{"mods": [
],
"ok": false,
"error": [
  "abort",
  "PACK_FAILED",
  "pack failed"
],
"summary":
{"type":"exmod","container":null,"containerType":"exmodz","ext":null,"entries":0,"bytes":0,"backend":null,"durationMs":null,"withData":false,"week":"262","delta":null,"ue4ss":[],"core":null,"total":1,"warnings":["pack failed"]}
}
```

Failure (bundle) includes `"bundle": null`; pak/repack failures use the pak failure summary
above with `pak: null`, `deployed: null`, `week`, `engine: null`, `modpack: null`, `total`,
`warnings`.

## Info / listing commands

<a id="json-mods-list"></a>

### 🟡 `imc mods` and `imc mods <term>` / `imc mods --repo ...`

Example: `imc mods --json` (bare listing) or `imc mods Demo --json` (search). Both stream `mods`
with informational rows (no `ok`/`error` on rows) and close with `{ok:true, error:null, summary}`.
Zero matches is a successful listing (`ok:true`, `total:0`, exit `0`).

Bare listing:

```json
{"mods": [
{"name":"DemoMod","id":"Owner/DemoMod","version":"2.0","author":"Tester","file":"http://127.0.0.1:28123/DemoMod.EXMODZ","repo":"http://127.0.0.1:28123/modinfo.json","modinfo":"http://127.0.0.1:28123/modinfo.json","registries":[{"id":"url","name":"fixture"}]}
],
"ok": true,
"error": null,
"summary":
{"search":"","total":1}
}
```

Search (`imc mods Demo --json`): `summary` carries `search:<term>`, optional
`filters:[raw,...]` when display filters were used, and `total`.

Row fields: `name`, `id`, `version`, `author`, `file`, `repo`, `modinfo`, `registries`, optional
pin fields (`pinned`, `pinnedVersion`), optional `files` with `--files`, `description` with
`--description`, `readme` with `--readme`.

<a id="json-mods-download-list"></a>
<a id="json-mods-extract-list"></a>

### 🟡 Local listings: `imc mods download --json` / `imc mods extract --json` (no operands)

Example: `imc mods download --json` and `imc mods extract --json`. Stream `mods` rows and close
`{ok:true, error:null, summary:{dir, filters, total}}` (`filters` is always an array, empty when
none).

```json
{"mods": [
{"name":"DemoMod","id":"Owner/DemoMod","author":"Tester","version":"2.0","week":"262","file":"DemoMod.EXMODZ","modinfo":"DemoMod.modinfo.json","pinned":"permanent","pinnedVersion":"2.0","repo":"http://127.0.0.1:28123/modinfo.json"}
],
"ok": true,
"error": null,
"summary":
{"dir":"C:\\imc-demo\\downloads","filters":[],"total":1}
}
```

Extract rows add `patched` and optional `bundle` and omit `repo`. `--description` /
`--readme` add the matching text fields when present.

<a id="json-repos"></a>

### 🟡 `imc repos --json`

Example: `imc repos --json`. Compact single-line document: `{repos:[...], summary:{total}}` (no
`ok`/`error`).

```json
{"repos":[{"url":"http://127.0.0.1:28123/modinfo.json","type":"url","typetitle":"Direct URL","registries":[{"id":"url","name":"fixture"}]}],"summary":{"total":1}}
```

Row fields: `url`, `type`, `typetitle`, `registries:[{id,name}]`.

<a id="json-mods-meta-list"></a>

### 🟡 `imc mods meta --json` (list)

Example: `imc mods meta --json`. Pretty single-document summary:
`{archives:[...], summary:{total, withModinfo, withReadme, missing}}` (no `ok`/`error`).

```json
{
  "archives": [
    {
      "archive": "C:\\imc-demo\\downloads\\DemoMod.EXMODZ",
      "modinfo": "C:\\imc-demo\\downloads\\DemoMod.modinfo.json",
      "readme": "C:\\imc-demo\\downloads\\DemoMod.readme.md",
      "name": "DemoMod",
      "version": "2.0",
      "author": "Tester",
      "week": "262",
      "status": "present"
    }
  ],
  "summary": {
    "total": 1,
    "withModinfo": 1,
    "withReadme": 1,
    "missing": 0
  }
}
```

Row fields: `archive`, `modinfo`, `readme`, `name`, `version`, `author`, `week`, `status`
(`present` | `missing`).

<a id="json-mods-meta-write"></a>

### 🟡 `imc mods meta <names> --json` / `imc mods meta all --json` (write)

Example: `imc mods meta all --json` or `imc mods meta DemoMod --json`. Pretty single-document
summary: `{records:[...], summary:{written, present, failed, total}}`. Exit `0` all ok, `1` all
failed, `2` partial.

```json
{
  "records": [
    {
      "archive": "C:\\imc-demo\\downloads\\DemoMod.EXMODZ",
      "modinfo": "C:\\imc-demo\\downloads\\DemoMod.modinfo.json",
      "readme": "C:\\imc-demo\\downloads\\DemoMod.readme.md",
      "name": "DemoMod",
      "version": "2.0",
      "author": "Tester",
      "week": "262",
      "repo": "http://127.0.0.1:28123/modinfo.json",
      "origin": "repo",
      "matchedBy": "name",
      "status": "written"
    }
  ],
  "summary": {
    "written": 1,
    "present": 0,
    "failed": 0,
    "total": 1
  }
}
```

Unmatched records carry `status: "unmatched"` with `null` payload fields; the all-unmatched
no-work branch emits
`{records:[{input, archive:null, status:"unmatched"}], summary:{written:0,present:0,failed:n,total:n}}`
and exits `1`.

<a id="json-mods-pin"></a>

### 🟡 `imc mods pin --json` / `imc mods unpin --json`

Example: `imc mods pin --json` (bare list), `imc mods pin DemoMod --permanent --json`,
`imc mods unpin DemoMod --json`. Pretty single-document summary (no `ok`/`error`).

Bare list:

```json
{
  "pins": [
    {
      "name": "DemoMod",
      "pinnedAt": "2026-12-15T12:45:01.926Z",
      "permanent": true,
      "version": "2.0",
      "file": "DemoMod_v2.0.EXMODZ",
      "base": "DemoMod.EXMODZ"
    }
  ],
  "summary": {
    "total": 1,
    "file": "C:\\imc-demo\\downloads\\.imc-pins.json"
  }
}
```

Unpin (`removed`, `restored` and `notPinned` are top-level; each `removed` entry is the full
former pin object, same shape as a `pins[]` row, not just a name; each `restored` entry is the
former permanent pin object plus `files` = the files moved back from `_pinned/` into the flat
downloads dir; `notPinned` lists the operands that were not in the store):

```json
{
  "pins": [],
  "removed": [
    {
      "name": "DemoMod",
      "pinnedAt": "2026-12-15T12:45:01.926Z",
      "permanent": true,
      "version": "2.0",
      "file": "DemoMod_v2.0.EXMODZ",
      "base": "DemoMod.EXMODZ"
    }
  ],
  "restored": [
    {
      "name": "DemoMod",
      "pinnedAt": "2026-12-15T12:45:01.926Z",
      "permanent": true,
      "version": "2.0",
      "file": "DemoMod_v2.0.EXMODZ",
      "base": "DemoMod.EXMODZ",
      "files": [
        "DemoMod.EXMODZ",
        "DemoMod.modinfo.json"
      ]
    }
  ],
  "notPinned": [],
  "summary": {
    "total": 0,
    "action": "unpin",
    "file": "C:\\imc-demo\\downloads\\.imc-pins.json"
  }
}
```

Pin keeps
`{pins, summary:{total, action:"pin", file, added, alreadyPinned, permanent:[{name,version,file}]}}`.
Pin row attributes: `name`, `pinnedAt`, optional `permanent`, `version`, `file`, `base`.

## Single-document info surfaces (unchanged layout)

These emit one whole JSON document (no streamed list and no `summary` nesting added).

<a id="json-config"></a>

### 🟡 `imc config --json`

Example: `imc config --json` (also `imc config --descriptions --json`, `imc config --initial --json`,
with an optional search term such as `imc config "*path*" --json`).
Pretty object of every config key with its resolved/effective value (`{key: value, ...}`);
secrets masked. `--descriptions` returns `{key: description|null, ...}`; `--initial` returns the
default values object; `--descriptions --initial` returns `{key: {description, initial}, ...}`.
A search term filters the object to matching keys/values only; no match prints `{}` on stdout and
the glob hint on stderr (still exit `0`).

`imc config set <exact_config_key> <json-compatible value> --json` returns one document:
`{ "action": "set", "key": "[key]", "value": [value], "changed": true|false }` (the key is always
written explicitly to `config.json`, even when the value equals the package default);
`imc config reset <exact_config_key> --json` returns
`{ "action": "reset", "key": "[key]", "value": [default], "alreadyDefault": true|false, "changed": true|false }`
and removes the key from `config.json`. Secret-like `value` fields are masked as `***`; an unknown
key / bad value / write failure exits `1` with the normal failure document (`ok: false`, abort
triplet).

```json
{
  "icarus_mod_manager_path": "...",
  "icarus_content_path": "...",
  "required_version": "...",
  ...
}
```

<a id="json-week"></a>

### 🟡 `imc week --json`

Example: `imc week --json`.

```json
{
  "week": "262"
}
```

<a id="json-status"></a>

### 🟡 `imc status --json`

Example: `imc status --json`.

```json
{
  "week": "262",
  "game": {
    "check": "ok",
    "appid": 1149460,
    "checkedAt": "2026-12-19T12:45:01.926Z",
    "online": {
      "buildid": "12345678",
      "week": "262"
    },
    "installed": {
      "buildid": "12345678",
      "week": "262"
    },
    "cacheHasNew": false
  },
  "engine": {},
  "extracted": {
    "dir": "C:\\icarus\\Icarus\\Content\\Paks\\Extracted",
    "newest": null,
    "mtime": null
  },
  "pak": {
    "dir": "C:\\icarus\\Icarus\\Content\\Paks",
    "newest": null,
    "mtime": null
  },
  "deployed": {
    "dir": "C:\\icarus\\Icarus\\Content\\Paks",
    "newest": null,
    "mtime": null
  },
  "needsRepack": false,
  "needsDeploy": false,
  "assetBackend": {
    "configured": "uasset-wasm2",
    "id": "uasset-wasm2",
    "name": "uasset-wasm2",
    "maxEngine": "5.1",
    "installed": true,
    "version": "1.0.0",
    "uassetApi": "1.0.0",
    "path": null,
    "error": null
  }
}
```

<a id="json-data"></a>

### 🟡 `imc data --json`

Example: `imc data --json`.

```json
{
  "week": "262",
  "update": {
    "check": "ok",
    "appid": 1149460,
    "checkedAt": "2026-12-19T12:45:01.926Z",
    "online": {
      "buildid": "12345678",
      "buildAt": "2026-12-15T00:00:00.000Z",
      "week": "262",
      "timebuildupdated": "2026-12-15T00:00:00.000Z",
      "timeupdated": "2026-12-15T00:00:00.000Z"
    },
    "installed": {
      "buildid": "12345678",
      "buildAt": "2026-12-15T00:00:00.000Z",
      "week": "262"
    },
    "cacheHasNew": false,
    "cacheBuildIds": []
  },
  "data": [],
  "depots": []
}
```

`warnings` appears only when present.

<a id="json-game-updates"></a>

### 🟡 `imc game updates --json`

Example: `imc game updates --json`.

```json
{
  "week": "262",
  "cacheDir": "C:\\imc-demo\\cache",
  "cacheBuildIds": [],
  "engine": {},
  "apps": [
    {
      "appid": 1149460,
      "kind": "client",
      "name": "Icarus",
      "configured": true,
      "check": "ok",
      "checkedAt": "2026-12-19T12:45:01.926Z",
      "error": null,
      "installed": {
        "buildid": "12345678",
        "buildAt": "2026-12-15T00:00:00.000Z",
        "week": "262",
        "source": "steam"
      },
      "available": {
        "buildid": "12345678",
        "releasedAt": "2026-12-15T00:00:00.000Z",
        "week": "262",
        "timebuildupdated": "2026-12-15T00:00:00.000Z",
        "timeupdated": "2026-12-15T00:00:00.000Z"
      },
      "cacheHasNew": false,
      "action": "none"
    }
  ]
}
```

<a id="json-update"></a>

### 🟡 `imc update --json`

Examples: `imc update --json` (list releases), `imc update latest --json` or
`imc update 0.2.219 --json` (install).

`imc update --json` prints `UpdateStatus`:
`{current, platform, arch, checkedAt, releases:[{tag,name,prerelease,publishedAt,url,assets?}]}`.
`imc update latest --json` (or `update <version> --json`) prints `InstallResult`:
`{current, selected, title, prerelease, installed, action:"installed"|"current"|"newer", target, asset, tag, releaseUrl, platform, arch, installedAt, backend, durationMs}`.
`backend`/`durationMs` name the ZIP release extraction backend/time (`null` for a bare executable
release or when nothing was installed). All timestamps ISO (`checkedAt`, `publishedAt`, `installedAt`).

```json
{
  "current": "0.2.218",
  "platform": "win32",
  "arch": "x64",
  "checkedAt": "2026-12-19T12:45:01.926Z",
  "releases": [
    {
      "tag": "v0.2.219",
      "name": "0.2.219",
      "prerelease": false,
      "publishedAt": "2026-12-19T12:00:00.000Z"
    }
  ]
}
```

<a id="json-help"></a>

### 🟡 `imc help --json` / `imc ai --json`

Example: `imc help "how do I pack a mod?" --json` (implies `--no-wait`). Single pretty document
(no constant `ok`, `kind`, `command`, `mode`, `waited`; `kind` stays only in the
`prompt_data.json` file):

```json
{
  "imc": {
    "invocation": "imc",
    "version": "0.2.219",
    "sourceRun": false
  },
  "docs": {},
  "week": {
    "live": "262",
    "target": "262",
    "date": "2026-12-19",
    "targetFriday": "2026-12-19"
  },
  "paths": {
    "gameContent": "C:\\icarus\\Icarus\\Content",
    "gameMods": "C:\\icarus\\Icarus\\Content\\Paks\\~mods",
    "configStore": "C:\\Users\\tester\\AppData\\Roaming\\icarus-cli\\config.json",
    "configDir": "C:\\Users\\tester\\AppData\\Roaming\\icarus-cli",
    "appTemp": "C:\\Users\\tester\\AppData\\Local\\Temp\\icarus-cli",
    "downloads": "C:\\icarus\\downloads",
    "extracted": "C:\\icarus\\extracted",
    "edits": "C:\\icarus\\edits",
    "pakOutput": "C:\\icarus\\paks",
    "gameData": "C:\\icarus\\game_data",
    "gameDataCache": "C:\\icarus\\game_data\\cache",
    "exmodSpecs": "C:\\icarus\\exmod-specs",
    "gameAssets": "C:\\icarus\\assets"
  },
  "pakTools": {
    "preferred": "repak",
    "pakTool": "repak",
    "repak": {
      "path": "C:\\icarus\\tools\\repak.exe",
      "installed": true
    },
    "unrealpak": {
      "path": null,
      "installed": false
    }
  },
  "question": null,
  "logs": {
    "detected": [],
    "note": null
  },
  "harnesses": [
    {
      "name": "opencode"
    }
  ],
  "editId": "help-1",
  "promptFile": "C:\\icarus\\temp\\prompt.md",
  "promptDataFile": "C:\\icarus\\temp\\prompt_data.json"
}
```

<a id="json-help-prompts"></a>

### 🟡 `imc help --prompts --json`

Example: `imc help --prompts --json`. Single pretty document
`{schemaVersion, sources, prompts:[{key, what, placeholders, text}]}` (no `ok`/`command`/`mode`):

```json
{
  "schemaVersion": 1,
  "sources": [
    "C:\\imc\\prompts"
  ],
  "prompts": [
    {
      "key": "help",
      "what": "General help prompt",
      "placeholders": [],
      "text": "..."
    }
  ]
}
```

## Message keys

Stable row error keys:

| Key | Surface | Meaning |
| --- | --- | --- |
| `INVALID_IMC_URI`, `RESERVED_IMC_URI`, `INVALID_OPERAND` | mods download | Operand/handler URI validation |
| `NEXUS_NEEDS_FLAG` | mods download/update, repack/pack online fallback | Free-account Nexus download needs `--nexusmods-allow-open` |
| `NEXUS_BROWSER_FAILED` | mods download/update | Browser capture/open failed |
| `NEXUS_RESOLVE_FAILED` | mods download/update | NexusMods metadata/file resolution failed |
| `DOWNLOAD_RESOLVE_FAILED` | mods download/update | Repository metadata/file resolution failed |
| `DOWNLOAD_FAILED`, `NO_DOWNLOAD_URL`, `NO_ARCHIVE_AT_URL` | mods download/update | Download transfer/URL errors |
| `ARCHIVE_VERIFY_FAILED`, `PIN_FAILED`, `INLINE_PAYLOAD_FAILED` | mods download | Post-download verification/pinning/inline payload |
| `AMBIGUOUS_MOD`, `MOD_NOT_FOUND`, `FILTER_NO_MATCH` | mods download/extract/update | Mod resolution outcomes |
| `RESOLVE_FAILED` | mods download/update | Generic resolution failure |
| `NEXUS_COLLECTION_UNSUPPORTED` | mods download | Nexus collection operand |
| `PATCHED_MOD_BLOCKED` | mods extract | Patched/bundled mod blocked from direct extraction |
| `EXTRACT_FAILED` | mods extract | Extraction failure |
| `UPDATE_FAILED` | mods update `<names>` | Named update failure |
| `UPDATE_FILTER_NO_MATCH` | mods update / update all | `-f` filter selected no mods (closing `error`) |
| `DEPLOY_UPLOAD_FAILED` | deploy row | One upload attempt failed |
| `DEPLOY_FAILED` | mods download closing | Requested post-download deploy failed |
| `DEPLOY_NO_TARGET`, `DEPLOY_NO_MOD`, `DEPLOY_NO_ARTIFACTS` | deploy closing | Early deploy abort |
| `UNPACK_REQUIRES_MOD`, `UNPACK_URL_FETCH_FAILED`, `UNPACK_AMBIGUOUS_OPERAND`, `UNPACK_NOT_FOUND`, `UNPACK_FAILED` | unpack closing | Unpack abort/failure |
| `CONVERT_USAGE`, `CONVERT_ABORTED`, `CONVERT_VERIFY_USAGE`, `CONVERT_VERIFY_NOTHING` | convert closing | Early convert/verify abort |
| `CONVERT_TARGET_INCOMPLETE`, `CONVERT_TARGET_SKIPPED`, `CONVERT_TARGET_REFUSED`, `CONVERT_TARGET_FAILED` | convert row | Target bucket failure |
| `CONVERT_VERIFY_MISMATCH` | convert verify row | Verified output differs/missing |
| `PACK_FAILED` | pack/repack closing | Pack/repack failed (exit 3) |
| `SETUP_<STEP_UPPER_SNAKE>_FAILED`, `SETUP_FAILED` | setup step/closing | Setup step failure (e.g. `SETUP_SPECS_FAILED`, `SETUP_UE4SS_FAILED`) |
| `COMMAND_ABORTED` | closing fallback | Uncaught command error |
| `USAGE_INVALID` | closing fallback | Invalid command/usage under `--json` |

## MCP

MCP tools call the CLI with `--json` and parse stdout. `parseCliJson` parses whole-document
stdout into one object (`structuredContent.data` is that object; e.g. `imc_setup` /
`imc_mods_download` return `{ "<list>": [...], ok, error, summary }`). A legacy NDJSON fallback
remains for any multi-line NDJSON stream. Tool descriptions document the nested `summary`,
`total`, `checkedAt`, setup step `details` and the streamed deploy/convert/pack/repack lists.
Calls made with `json: false` (or informational `imc_run` heads) return the human text output,
which carries the CLI's `[Tag]` line markers; the default `--json` path never does.

## Exit codes

Unchanged by `--json`: `0` success, `1` total failure/usage error/filter miss, `2` partial batch,
`3` setup failure/check mismatch, deploy failure, or pack failure.
