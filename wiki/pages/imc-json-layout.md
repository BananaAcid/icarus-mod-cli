---
type: entity
area: json
updated: 2026-12-19
sources: [2026-12-19-json-layout-spec, 2026-12-19-json-layout-spec-extension]
as-of: 0.2.225
---

# `--json` general layout

**Decided 2026-12-19 (user); implemented in 0.2.219 for every command.** `--json` / `-j` is
accepted on every command; stdout is always machine-only and human progress, warnings and errors
go to **stderr**. Exit codes are unchanged by `--json`. Per-command examples and the full message
key table are in [`JSONOUTPUT.README.md`](../../JSONOUTPUT.README.md).

## Streamed document layout

Every multi-item command streams **one valid JSON document** on stdout with the domain list first
(same convention as `mods search`):

```text
{"<list>": [
<row 1>
,
<row 2>
],
<optional top-level extra keys, one per line, each ending in a comma>
"ok": <bool>,
"error": <null|triplet>,
"summary":
<compact summary object>
}
```

- **List keys**: `mods` (`mods download/extract/update` named/bare/all, local listings, `mods`
  list/search), `deployed` (`deploy`), `targets` (`convert`/`convert --verify`), `steps`
  (`setup <target>`, incl. `setup all`).
- **Rows**: one compact JSON object on its own line, **independently valid JSON**. A line
  containing only `,` separates consecutive rows (no trailing comma after the last row).
  Action rows start `ok` (boolean), `error` (`null` or `[kind, msgkey, message]`), `name`, then
  payload fields; failure rows keep `null` placeholders for unavailable payload fields (e.g.
  `archive:null`, `dir:null`, `installed:null`, `repo:null`, `container:null`, `pak:null`).
  Informational listing rows (`mods` list/search, local download/extract listings) carry only
  payload fields, no `ok`/`error`. Compare rows (`mods update` bare/all) carry
  `{name, id, downloadedVersion, onlineVersion, extractedVersion, compares[]}` and optional
  `pinned`/`pinnedVersion`. Pack/repack `mods` rows are objects
  `{ok, error, name, dir, originInput, sourcePakPath?}` (one per input mod in final merge order,
  `sourcePakPath` only when a payload-only single-mod `.pak` input is copied as-is); `setup` step
  rows are `{ok, error, name, details}` where `details` is the string list of human lines logged
  while that step ran (same text as stderr, in order).
- **Error triplet** `[kind, "SOME_MSG_KEY", "msg"]`: message type, stable upper-snake key, human
  text. Row kinds: `"warning"`, `"error"` (per-item failure), `"abort"` (the item/run triggered
  the abort). Main's top-level active-stream catch closes with `["abort","COMMAND_ABORTED",msg]`.
- **Extras**: optional top-level keys after `],` before `ok` (e.g. `mods update` prints
  `"checkedAt": "<ISO>"`).
- **`ok` and `error` stay top-level closing keys**, separate from `summary`. `error` is `null`
  on normal batch outcomes (including `ok:false` from per-item failures / non-zero batch exits)
  and a triplet only where the non-`--json` run aborts or exits on an operation error (e.g.
  `DEPLOY_FAILED` on download, `DEPLOY_NO_TARGET`/`DEPLOY_NO_MOD`/`DEPLOY_NO_ARTIFACTS`,
  `PACK_FAILED`, `UPDATE_FILTER_NO_MATCH`, `SETUP_<STEP>_FAILED`).
- **Summary**: `"summary":` sits alone on a line and the compact summary object is alone on the
  next line, so that line is independently valid JSON; the final `}` is alone. The summary holds
  counts, filters, flags and run metadata; it never repeats the item list or per-item messages.
  Every list summary carries `total`: the number of rows/targets/steps/operands (downloads
  `operands.length`, deploy `deployedRows`, mods meta write `records`, pack/repack
  `packMods.length` on every summary branch including failures, setup `setupSteps.length`), and
  `mods update` reports the checked `total` next to the emitted `shown` (`total` = expanded
  targets for `update all`).
- Under `--json` direct `console.log` from helpers is redirected to stderr (`withJsonSafeLog` /
  `captureJsonConsole`) so stdout stays pure JSON; a pack failure hook tracks its own final-emitted
  flag because `jsonStreamOpen` sets `JSON_EMITTED`.

## Single-document summary commands

Commands that emit one result document (no item list) use the same tail concept printed pretty
(2-space indent) with inline `"summary": {`:

- Action results keep top-level `ok` and `error`, then `summary`: `unpack`
  (`{ok, error, summary:{outDir, target}}`), `convert` early aborts (`{ok:false, error, summary:{}}`).
- Summary-only info commands nest totals under `summary` and add no `ok`/`error`: `repos`
  (compact single line `{repos, summary:{total}}`), `mods meta` (`{archives, summary:{...}}` /
  `{records, summary:{...}}`), `mods pin`/`unpin` (`{pins, summary:{...}}`; unpin adds top-level
  `removed` full former pin objects - same shape as `pins[]` rows - plus `restored` (former
  permanent pin objects + `files` moved back) and `notPinned`).
- Because these are pretty documents, the summary object is not on a standalone line; parse the
  whole document.

## Unchanged info surfaces (no `summary` wrapper)

`config`, `week`, `status`, `data`, `game updates` and `update` keep their own whole-document
JSON shapes. `help --json` / `ai --json` drop the constant `ok`, `kind`, `command`, `mode`,
`waited` fields from stdout (`kind:"help"` stays only in `prompt_data.json`);
`help --prompts --json` keeps `{schemaVersion, sources, prompts}`.

## Streamed action commands

- `mods download <names>`: summary `{downloaded, failed, total, deployFailed}` (`total` =
  requested operands); `error` is `DEPLOY_FAILED` only when a requested deploy failed.
- `mods extract <names>`: summary `{extracted, failed, total}`; `error` always `null`.
- `mods update <names>`: summary `{updated, failed, total}`; `error` always `null`.
- Bare `mods update`: compare rows; extra `checkedAt` (ISO 8601); `ok:true`, `error:null`,
  summary `{upToDate, updates, warnings, total, shown}` (`total` checked, `shown` after
  `--simple`). Empty store closes with zero counts, exit `0`; a `-f` filter miss closes `ok:false`,
  `["error","UPDATE_FILTER_NO_MATCH",msg]`, zero summary, exit `1`.
- `mods update all`/`*`: same document; the stream opens **before** downloads (compare rows emit
  as they finish, human download/progress lines wrapped in `withJsonSafeLog` stay on stderr);
  `ok = failedMods.length === 0`, `error:null`, summary flattens update-all counts after the
  compare counts: `{upToDate, updates, warnings, total, shown, targets, candidates, downloaded,
  failed, pinned, pinnedMods, updatedMods, failedMods}` (`total` = expanded targets) plus
  optional `browserOpened`/`browserOpenedMods` when non-zero. No `updateAll` key.
- `deploy`: `deployed` rows `{ok, error, name, mod, origin, artifact, readme, compressed,
  target}` (`DEPLOY_UPLOAD_FAILED`); summary `{withPath, name, readme, week, targets, mods, ue4ss,
  errors, total, core?, engine?}` (`total` = streamed `deployed` rows). Early aborts still close
  a valid empty stream with `DEPLOY_NO_TARGET`/
  `DEPLOY_NO_MOD`/`DEPLOY_NO_ARTIFACTS`.
- `convert`: `targets` rows `{ok, error, name, kind, status, ops, reason, forced, suppressions,
  copied?, channel?}` (`CONVERT_TARGET_INCOMPLETE/SKIPPED/REFUSED`, fallback `CONVERT_TARGET_FAILED`);
  summary `{base, mod, format, diff, engine?, total, converted, unchanged, incomplete, skipped,
  refused}`; `ok = convertExitCode(summary) === CONVERT_EXIT_OK`. `convert-report.json` keeps its
  own file shape. `convert --verify`: `targets` rows `{ok, error, name, kind, detail, channel?}`
  (`CONVERT_VERIFY_MISMATCH`), summary `{base, mod, diff, outDir, verified, failed, total}`.
  Early exits emit `{ok:false, error:["abort",KEY,msg], summary:{}}` (`CONVERT_USAGE`,
  `CONVERT_ABORTED`, `CONVERT_VERIFY_USAGE`, `CONVERT_VERIFY_NOTHING`).
- `pack` / `repack` / bare repack: `mods` object rows `{ok, error, name, dir, originInput,
  sourcePakPath?}` in final merge order; success metadata under `summary` (container `{type, name,
  container, containerType, ext, entries, bytes, withData, week, delta, ue4ss, total, conflicts?,
  warnings}`, bundle adds `bundle:{mods,file,archives}` and always `conflicts:[]`, repack pak
  `{pak, deployed, week, engine, modpack?, total, warnings}`); `total` is `packMods.length` on
  every summary branch; failure closes with `ok:false`, `["abort","PACK_FAILED",msg]`, exit `3`,
  and null container/pak placeholders (with `total`). Nested bundle inner builds stay silent (no
  second document).
- `setup <target>` (incl. `setup all`): `steps` rows `{ok, error, name, details}` (`details` =
  human lines logged while that step ran); summary `{...resultExtra, target, total, warnings,
  engine?}` (`total` = `setupSteps.length`, `engine` only on `setup all`); lines logged after the
  step loop (footer, fingerprint, pak-tool failure) never leak into the last step's `details`;
  step aborts use `SETUP_<STEP_UPPER_SNAKE>_FAILED` (fallback `SETUP_FAILED`).

## Info / listing commands

- `imc mods` bare listing and `imc mods <term>` search: streamed `mods` rows, close `ok:true`,
  `error:null`, summary `{search, filters?, total}` (`search` `""` for bare; `filters` when display
  filters were used). Zero matches is a successful listing (exit `0`, `total:0`).
- Local listings (`mods download --json` / `mods extract --json` with no operands): streamed
  `mods` rows, close `ok:true`, `error:null`, summary `{dir, filters, total}` (`filters` always
  an array).

## Timestamps

All `--json` timestamps are ISO 8601 strings (`new Date(...).toISOString()`), never raw epoch ms.
`mods update` reports the check time as top-level `checkedAt`; `status`, `data`, `game updates`
and `update` already use ISO strings (`checkedAt`, `buildAt`, `releasedAt`, `installedAt`,
`createdAt`).

## MCP

MCP tools call the CLI with `--json` and parse stdout. `parseCliJson` parses whole-document
stdout into one object (`structuredContent.data` is that object, e.g. `{mods:[...], ok, error,
summary}`; `imc_setup` returns `{steps:[...], ok, error, summary}`). A legacy NDJSON fallback
remains for any multi-line NDJSON stream. `structuredContent.ok` is `exitCode === 0`.
