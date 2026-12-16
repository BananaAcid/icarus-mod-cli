# imc API endpoints

Direct URLs, request payloads and runnable clients for the interfaces `imc` exposes or consumes.

The main surface is the **MCP server** (`imc start mcp` / `imc start mcp-stdio`): a JSON-RPC 2.0
API that wraps every CLI command. Section 10 documents the **upstream HTTP APIs** `imc` itself
reads (registries, NexusMods, SteamCMD, GitHub releases), for reference and debugging.

- Command/flag reference: [`COMMANDS.README.md`](COMMANDS.README.md)
- Worked CLI examples: [`EXAMPLES.README.md`](EXAMPLES.README.md)
- Scheduled runs and shell recipes: [`AUTOMATION.README.md`](AUTOMATION.README.md)
- Workflows and troubleshooting: [`FAQ.README.md`](FAQ.README.md)

`imc` below means the installed executable (`imc.exe`). From a source checkout use `bun imc.ts` with
the same arguments. Examples use `http://127.0.0.1:7331/mcp`, the default bind.

---

## 1. Start the server

```powershell
imc start [mcp|mcp-stdio] [-c <overlay.json>] [--host <ip>] [--port <n>]
```

| command | transport | URL |
| --- | --- | --- |
| `imc start` / `imc start mcp` | Streamable HTTP (MCP 2025-03-26 / 2025-06-18) | `POST http://<mcp_http_host>:<mcp_http_port>/mcp` |
| `imc start mcp-stdio` | newline-delimited JSON-RPC 2.0 on stdin/stdout | none (the client launches it) |

`mcp` is the only default service, so bare `imc start` and `imc start mcp` are the same server.
`mcp-stdio` is opt-in; a bare `start` never claims stdin.

The endpoint is configured in `config.json` / the `package.json` defaults:

| key | default | meaning |
| --- | --- | --- |
| `mcp_http_host` | `"127.0.0.1"` | bind address; localhost only by default |
| `mcp_http_port` | `7331` | bind port; `0` lets the OS pick one |

A present but invalid value is reported on stderr and falls back to the default (`0` is valid); it
is never silently ignored.

`--host <ip>` / `--port <n>` override those two keys for this run (only the flag you pass wins; the
config/default covers the other). `--port` takes an integer `0-65535`. `mcp-stdio` has no HTTP
endpoint, so both flags are refused there.

```powershell
# network-visible server on a custom port, no config change
imc start mcp --host 0.0.0.0 --port 8100
# -> listens on every interface; the banner prints the loopback URL
# -> remote clients use POST http://<this-machine-LAN-IP>:8100/mcp
```

The bound URL is printed to **stderr** once listening:

```text
imc MCP server v0.1.149 - Streamable HTTP on http://127.0.0.1:7331/mcp
```

With `mcp_http_port: 0` or `--port 0`, read the actual port from that line. With `-c <overlay.json>`, the overlay
is forwarded to every tool call as `--config <file>` (and appears in `structuredContent.command`).
Relative paths in the overlay still resolve from the server's working directory.

> **No authentication.** Binding `mcp_http_host` to `0.0.0.0` (or passing `--host 0.0.0.0`) exposes
> every tool — including `imc_setup`, `imc_mods_download` and `imc_run` — to anyone who can reach the
> port. Only do that on a trusted network. The `Origin` check is a DNS-rebinding guard, not
> authentication.

The endpoint path is always `/mcp`; there is no config key for it.

---

## 2. HTTP contract

One endpoint, POST only:

```text
POST http://127.0.0.1:7331/mcp
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2025-06-18
```

- The response is a **single `application/json` document**, not an SSE stream. The MCP spec allows
  either; this server has no server-initiated messages.
- No sessions and no `Mcp-Session-Id`. Every POST is independent.
- `Accept` is not enforced, but send both media types so spec-compliant clients/proxies agree.
- `MCP-Protocol-Version` is optional. A present but unsupported value is rejected; an absent header
  is fine.
- Supported protocol revisions: **`2025-06-18`** (latest), **`2025-03-26`**, **`2024-11-05`**.
  `initialize` echoes a requested supported revision and falls back to `2025-06-18` for anything
  else.
- JSON-RPC batching is accepted for compatibility even though MCP 2025-06-18 dropped it.

### Response matrix

| condition | status | body |
| --- | --- | --- |
| valid request | `200` | one JSON-RPC response object |
| only notifications (single or batch) | `202` | empty |
| batch with at least one request | `200` | JSON array of the request responses |
| `GET` / `DELETE` / any non-POST on `/mcp` | `405` | text, `Allow: POST` |
| any other path | `404` | text naming `/mcp` |
| foreign `Origin` (not localhost) | `403` | JSON-RPC error `-32000` |
| `Content-Type` not `application/json` | `415` | text |
| malformed JSON body | `400` | JSON-RPC error `-32700` |
| empty batch `[]` | `400` | JSON-RPC error `-32600` |
| unsupported `MCP-Protocol-Version` | `400` | JSON-RPC error `-32000` |

A JSON-RPC-level error (unknown method, unknown tool, bad params) still returns **HTTP 200** with
an `error` object. Only transport problems use 4xx.

`Origin` is accepted only for `http://` or `https://` with host `localhost`, `127.0.0.1` or `::1`
(incl. `[::1]`). Node/Bun/curl send no `Origin` and are unaffected. This is a DNS-rebinding guard,
not CORS: the server sends no `Access-Control-Allow-*` headers, so a browser page on another origin
(even `http://localhost:<other-port>`) is blocked by the browser. Use Node/Bun or a same-origin
proxy from a browser.

---

## 3. JSON-RPC methods

Every message is JSON-RPC 2.0. A request has a non-null `id`; a notification omits it. The server
accepts string and number ids.

| method | params | result |
| --- | --- | --- |
| `initialize` | `protocolVersion`, `capabilities`, `clientInfo` | version negotiation + capabilities + server info |
| `notifications/initialized` | — | none (`202` over HTTP) |
| `notifications/cancelled` | — | none |
| `notifications/roots/list_changed` | — | none |
| `ping` | — | `{}` |
| `logging/setLevel` | `{ "level": "..." }` | `{}` (accepted, no level filtering) |
| `tools/list` | — | `{ "tools": [ ... ] }` |
| `tools/call` | `{ "name": "...", "arguments": { ... } }` | tool result |
| `resources/list` | — | `{ "resources": [ ... ] }` |
| `resources/read` | `{ "uri": "imc://docs/..." }` | `{ "contents": [ ... ] }` |
| `prompts/list` | — | `{ "prompts": [] }` |

The server does not enforce handshake ordering, but clients should send `initialize` and then
`notifications/initialized` as the MCP spec requires.

### 3.1 `initialize`

```json
{
  "jsonrpc": "2.0",
  "id": 1,
  "method": "initialize",
  "params": {
    "protocolVersion": "2025-06-18",
    "capabilities": {},
    "clientInfo": { "name": "curl", "version": "1.0.0" }
  }
}
```

Live response (`id` echoed, version `0.1.149`):

```json
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "protocolVersion": "2025-06-18",
    "capabilities": {
      "tools": { "listChanged": false },
      "resources": { "subscribe": false, "listChanged": false },
      "logging": {}
    },
    "serverInfo": {
      "name": "imc-mcp",
      "title": "imc MCP server",
      "version": "0.1.149"
    },
    "instructions": "Tools wrap the local `imc` CLI. Prefer the typed tools; `imc_run` executes any argv. Every call runs the real CLI in a child process. `--edit` and waiting help sessions are unavailable over MCP."
  }
}
```

`serverInfo.name` is `<binName>-mcp`, so a compiled `imc` reports `imc-mcp`. `version` tracks the
binary. `capabilities` has no `prompts` or `completions` block; `prompts/list` is still answered.

### 3.2 Handshake notification

```json
{ "jsonrpc": "2.0", "method": "notifications/initialized" }
```

No `id` means no response: HTTP `202` with an empty body.

### 3.3 `ping`

```json
{ "jsonrpc": "2.0", "id": 2, "method": "ping" }
```

```json
{ "jsonrpc": "2.0", "id": 2, "result": {} }
```

### 3.4 `logging/setLevel`

```json
{ "jsonrpc": "2.0", "id": 3, "method": "logging/setLevel", "params": { "level": "info" } }
```

Returns `{ "result": {} }`. The level is accepted but does not change output; tool logs always go to
the server's stderr, never stdout.

### 3.5 `tools/list`

```json
{ "jsonrpc": "2.0", "id": 4, "method": "tools/list" }
```

Returns all 22 tools with `name`, `title`, `description`, `inputSchema` and `annotations`
(`readOnlyHint`, `destructiveHint`, `idempotentHint`, `openWorldHint`). Schemas use
`additionalProperties: false`.

```json
{
  "jsonrpc": "2.0",
  "id": 4,
  "result": {
    "tools": [
      {
        "name": "imc_week",
        "title": "Current content week",
        "description": "Run `imc week`: the computed current Icarus content-update week.",
        "inputSchema": {
          "type": "object",
          "properties": {
            "json": { "type": "boolean", "description": "Emit machine JSON (default true; append --json)." }
          },
          "additionalProperties": false
        },
        "annotations": { "readOnlyHint": true, "openWorldHint": false }
      }
    ]
  }
}
```

### 3.6 `tools/call`

```json
{
  "jsonrpc": "2.0",
  "id": 5,
  "method": "tools/call",
  "params": {
    "name": "imc_week",
    "arguments": {}
  }
}
```

Live result:

```json
{
  "jsonrpc": "2.0",
  "id": 5,
  "result": {
    "content": [{ "type": "text", "text": "{\n  \"week\": \"261\"\n}" }],
    "structuredContent": {
      "ok": true,
      "exitCode": 0,
      "command": ["week", "--json"],
      "data": { "week": "261" }
    },
    "isError": false
  }
}
```

`arguments` may be omitted or `null`; it is treated as `{}`. Arguments are validated by the argv
builder, not by a JSON-Schema runtime: an unknown key is ignored, a wrong type is a tool error (see
§5.3).

### 3.7 `resources/list` and `resources/read`

```json
{ "jsonrpc": "2.0", "id": 6, "method": "resources/list" }
```

```json
{
  "jsonrpc": "2.0",
  "id": 6,
  "result": {
    "resources": [
      {
        "uri": "imc://docs/commands",
        "name": "imc command reference",
        "description": "Every command, flag and JSON shape.",
        "mimeType": "text/markdown"
      }
    ]
  }
}
```

See §9 for the full list. `resources/read`:

```json
{ "jsonrpc": "2.0", "id": 7, "method": "resources/read", "params": { "uri": "imc://docs/commands" } }
```

```json
{
  "jsonrpc": "2.0",
  "id": 7,
  "result": {
    "contents": [
      {
        "uri": "imc://docs/commands",
        "mimeType": "text/markdown",
        "text": "# imc — command reference\n..."
      }
    ]
  }
}
```

An unknown or unavailable URI is `-32602` with `"unknown resource: <uri>"` or
`"resource not available in this install: <file>"`.

### 3.8 `prompts/list`

```json
{ "jsonrpc": "2.0", "id": 8, "method": "prompts/list" }
```

```json
{ "jsonrpc": "2.0", "id": 8, "result": { "prompts": [] } }
```

The server exposes no MCP prompts. Use the `imc_ai_help_session` tool to write CLI help-session
files.

### 3.9 Errors and batches

| code | meaning | example |
| --- | --- | --- |
| `-32700` | parse error | malformed JSON body |
| `-32600` | invalid request | missing `jsonrpc: "2.0"` or non-string `method` |
| `-32601` | method not found | `"method": "nope"` |
| `-32602` | invalid params | unknown tool, missing `resources/read.uri` |
| `-32603` | internal error | unexpected exception while handling |

Unknown tool (HTTP 200):

```json
{
  "jsonrpc": "2.0",
  "id": 9,
  "error": { "code": -32602, "message": "unknown tool: nope" }
}
```

Unknown method (HTTP 200):

```json
{
  "jsonrpc": "2.0",
  "id": 10,
  "error": { "code": -32601, "message": "Method not found: nope" }
}
```

Batch request:

```json
[
  { "jsonrpc": "2.0", "id": 11, "method": "ping" },
  { "jsonrpc": "2.0", "method": "notifications/initialized" },
  { "jsonrpc": "2.0", "id": 12, "method": "prompts/list" }
]
```

Response is an array containing only the two request responses (notifications produce none):

```json
[
  { "jsonrpc": "2.0", "id": 11, "result": {} },
  { "jsonrpc": "2.0", "id": 12, "result": { "prompts": [] } }
]
```

A batch of only notifications returns `202`. `[]` returns `400 -32600`.

---

## 4. Tool catalog

All 22 tools map to real CLI argv. `--json` is appended by default for every command wrapper and
for `imc_run` (except `imc_help`, `imc_version` and informational `imc_run` heads such as
`--help`/`--version`). `json: false` omits it; the tool then returns the human text output in
`structuredContent.stdout`/`stderr`. Arguments map to flags as
shown; arrays become repeatable flags; `filters` becomes repeated `-f`.

| tool | CLI it runs | arguments |
| --- | --- | --- |
| `imc_help` | `--help` | none |
| `imc_version` | `--version` | none |
| `imc_config` | `config` | `descriptions`, `initial`, `json` |
| `imc_week` | `week` | `json` |
| `imc_status` | `status` | `json` |
| `imc_repos` | `repos` | `fresh`, `simple`, `json` |
| `imc_data` | `data` | `fresh`, `json` |
| `imc_game_updates` | `game updates` | `fresh`, `json` |
| `imc_mods_list` | `mods [term]` | `term`, `description`, `readme`, `files`, `simple`, `filters`, `fresh`, `json` |
| `imc_mods_download` | `mods download [mods...]` | `mods`, `out`, `simple`, `filters`, `json` |
| `imc_mods_extract` | `mods extract [mods...]` | `mods`, `out`, `unpacker`, `force`, `simple`, `filters`, `json` |
| `imc_mods_update` | `mods update [mods...]` | `mods`, `fresh`, `simple`, `names`, `filters`, `json` |
| `imc_mods_meta` | `mods meta [mods...]` | `mods`, `force`, `fresh`, `filters`, `json` |
| `imc_mods_pin` | `mods pin/unpin [mods...]` | `action`, `mods`, `permanent`, `json` |
| `imc_unpack` | `unpack <mod>` | `mod` (required), `out`, `unpacker`, `filters`, `json` |
| `imc_pack` | `<mods...>` (pack/merge) | `mods`, `out`, `deploy`, `week`, `data`, `modlist`, `force`, `forceUassets`, `forceReorder`, `mergeUassets`, `recoverable`, `recoverDataOnly`, `id`, `filters`, `json` |
| `imc_pack_container` | `pack <mods...> --type <t>` (container, no `.pak`) | `mods` (required), `type` (required), `container`, `name`, `id`, `withData`, `out`, `week`, `modlist`, `force`, `forceUassets`, `forceReorder`, `mergeUassets`, `json` |
| `imc_convert` | `convert <mod>` | `mod` (required), `week`, `depot`, `manifest`, `steamUser`, `fresh`, `format`, `diff`, `out`, `id`, `verify`, `force`, `json` |
| `imc_setup` | `setup <target>` | `target` (required), `week`, `depot`, `now`, `latest`, `force`, `check`, `unregister`, `dryRun`, `json` |
| `imc_update` | `update [version]` | `version`, `preRelease`, `json` |
| `imc_ai_help_session` | `help` / `ai` | `command`, `question`, `editId`, `prompts`, `json` |
| `imc_run` | arbitrary argv | `args` (required), `json`, `cwd`, `timeoutMs` |

Enum/format values:

- `unpacker`: `"repak"` or `"unrealpak"`.
- `format`: `"auto"` (default), `"patch"` or `"exmod"`.
- `type` (`imc_pack_container`): `"exmod"`, `"mixed"`, `"minimal"`, `"none"`/`"false"` or `"patch"`
  (required; content/layout).
- `container` (`imc_pack_container`): `"exmodz"`, `"zip"`, `"patchzip"`, `"modpackz"`, `"patch7z"`,
  `"modpack7z"` or `"7z"` (envelope only; default `exmod` → `exmodz`, `patch` → `patchzip`,
  `none|minimal|mixed` → `modpackz`; 7z envelopes need 7-Zip).
- `diff` (`imc_convert`): `"auto"` (default), `"forward"` or `"2way"`.
- `action`: `"pin"` (default) or `"unpin"`.
- `command` (`imc_ai_help_session`): `"help"` (default) or `"ai"`.
- `setup.target`: `7zip`, `repak`, `unrealpak`, `uassetapi`, `data`, `specs`, `registry.json`,
  `repos`, `mods`, `migrate`, `mergeoptions`, `imc-handler`, `opencode`, `duckcli`, `all`.
- `now` (`imc_setup`): only valid with `target: "opencode"` (appends `now`; installs the pinned
  internal OpenCode into `opencode_dir`, proves its local config is loaded, and runs the functional
  check instead of printing instructions). `force: true` with `opencode` requires `now`.
- `latest` (`imc_setup`): only valid with `target: "opencode"` and `now: true` (appends `--latest`
  before `--force`; ignores the pin and installs the latest stable OpenCode release from GitHub,
  reusing an existing binary only when its version matches the latest tag); otherwise refused.
- `week`: `true`, `"auto"`, `"bare"`, `""` → bare `--week`; an integer or numeric string →
  `--week <n>`; `false`/omitted → no flag.
- `imc_run` refuses `start` and any `--edit`; `help`/`ai` get `--no-wait` unless `--prompts`,
  `--no-wait`, `--json` or `-j` is already present. Informational heads (`--help`, `-h`, `-?`,
  `--version`, `-v`) never get `--json`.

### 4.1 Read-only status tools

Each snippet in §4.1–§4.6 is the **`params` value** for a `tools/call`; wrap it as
`{"jsonrpc":"2.0","id":N,"method":"tools/call","params": <object>}`. Every line in a block is a
complete object.

```json
{ "name": "imc_config", "arguments": { "descriptions": true } }
{ "name": "imc_week", "arguments": {} }
{ "name": "imc_status", "arguments": {} }
{ "name": "imc_repos", "arguments": { "fresh": true } }
{ "name": "imc_repos", "arguments": { "simple": true, "json": false } }
{ "name": "imc_data", "arguments": { "fresh": true } }
{ "name": "imc_game_updates", "arguments": { "fresh": true } }
```

`{"name":"imc_config","arguments":{"initial":true}}` shows the bundled defaults; add
`"descriptions": true` for the key → description map (the two combined return
`{description, initial}` per key).

### 4.2 Mod discovery and download

```json
{ "name": "imc_mods_list", "arguments": { "term": "workshop", "files": true, "filters": ["week:261"] } }
{ "name": "imc_mods_list", "arguments": { "term": "/tesla/i", "description": true } }
{ "name": "imc_mods_list", "arguments": {} }
{ "name": "imc_mods_download", "arguments": { "mods": ["Teleporter"], "out": "temp/downloads" } }
{ "name": "imc_mods_download", "arguments": { "mods": ["imc://download/IMC_Merged_Mod_P"] } }
{ "name": "imc_mods_download", "arguments": {} }
{ "name": "imc_mods_extract", "arguments": { "mods": ["Teleporter"], "unpacker": "repak" } }
{ "name": "imc_mods_extract", "arguments": {} }
{ "name": "imc_mods_update", "arguments": {} }
{ "name": "imc_mods_update", "arguments": { "names": true } }
{ "name": "imc_mods_update", "arguments": { "mods": ["all"], "fresh": true, "names": true } }
{ "name": "imc_mods_update", "arguments": { "mods": ["Teleporter"] } }
{ "name": "imc_mods_meta", "arguments": { "mods": ["Teleporter"], "force": true } }
```

- An empty `mods` array on download/extract lists the local store instead of downloading.
- `mods update` with no `mods` is the compare report; `["all"]` or `["*"]` downloads every update.
- `imc_mods_download` never prompts over MCP. A merged pack reports `mergedPack`,
  `deploySignals` and `deploySuggested` instead of asking. `week` falls back to a `w<n>` token in the
  downloaded archive name (`Icarus server modpack - w262.7z` → `"262"`) when the source entry has none.
- `filters` entries use the CLI grammar: `field:value`, comma = OR, `/re/` = regex.

### 4.3 Pins

```json
{ "name": "imc_mods_pin", "arguments": { "mods": ["Workshop Deployables"] } }
{ "name": "imc_mods_pin", "arguments": { "action": "pin", "mods": ["Workshop Deployables"], "permanent": true } }
{ "name": "imc_mods_pin", "arguments": { "action": "unpin", "mods": ["Workshop Deployables"] } }
{ "name": "imc_mods_pin", "arguments": {} }
```

`permanent` is valid only with `action: "pin"`; combining it with `unpin` is a tool error. An empty
`mods` array lists the pin store. Pinned mods are labelled in comparisons and skipped by
`all`/named updates; listings mark them `pinned`/`pinnedVersion`.

### 4.4 Unpack, pack/merge, convert

```json
{ "name": "imc_unpack", "arguments": { "mod": "Paks/mods/MyMod.pak", "out": "temp/unpacked" } }
{ "name": "imc_pack", "arguments": { "mods": ["ModA", "ModB"], "out": "temp/repacked" } }
{ "name": "imc_pack", "arguments": { "mods": ["ModA", "ModB"], "deploy": true, "week": "auto" } }
{ "name": "imc_pack", "arguments": { "mods": ["ModA"], "mergeUassets": true, "forceReorder": true } }
{ "name": "imc_pack", "arguments": { "mods": ["ModA", "ModB"], "recoverable": true, "out": "temp/repacked" } }
{ "name": "imc_pack", "arguments": { "mods": ["ModA", "ModB"], "recoverable": "patch", "out": "temp/repacked" } }
{ "name": "imc_pack_container", "arguments": { "mods": ["ModA"], "type": "exmod" } }
{ "name": "imc_pack_container", "arguments": { "mods": ["ModA", "ModB"], "type": "mixed", "out": "temp/dist" } }
{ "name": "imc_pack_container", "arguments": { "mods": ["ModA"], "type": "patch", "name": "ModA w<week>" } }
{ "name": "imc_pack_container", "arguments": { "mods": ["ModA"], "type": "none", "withData": true } }
{ "name": "imc_pack_container", "arguments": { "mods": ["ModA"], "type": "exmod", "out": "temp/dist/ModA.EXMODZ" } }
{ "name": "imc_convert", "arguments": { "mod": "MyTableMod", "format": "exmod" } }
{ "name": "imc_convert", "arguments": { "mod": "MyTableMod" } }
{ "name": "imc_convert", "arguments": { "mod": "MyMixedMod", "format": "auto" } }
{ "name": "imc_convert", "arguments": { "mod": "MyAssetMod", "format": "patch", "week": 261 } }
{ "name": "imc_convert", "arguments": { "mod": "MyMod", "depot": "1" } }
{ "name": "imc_convert", "arguments": { "mod": "MyMod", "manifest": "1234567890123456789", "steamUser": "yourname" } }
{ "name": "imc_convert", "arguments": { "mod": "MyOldDump", "week": 260, "diff": "forward" } }
```

`imc_unpack` is the raw extraction path (inspect the original content); use `imc_mods_extract` for the
mod-manager layout a pack/repack resolves.
`imc_pack` with several mods is a merge; later mods win conflicts. `recoverable` takes
`true` (auto: `exmod` when every constituent is rows-only, else `mixed`), `"false"`/`"none"`,
`"minimal"`, `"exmod"`, `"mixed"`, or `"patch"` (explicit only: the merged pak plus a flat
CrystalFerrai `.patch` set at the content root). `recoverDataOnly` is refused with
`recoverable: "patch"`. `--edit` is not available over
MCP. `imc_pack_container` is the container path (`imc pack <mods> --type <t>`): one merge, no `.pak`,
no deploy, no pak tool. `type` is required and never auto; `container` picks only the envelope
(any token with any type; default per type; 7z envelopes require 7-Zip or exit `3`). `out` ending in
`\` or `/` is a directory (gets `<name><container-ext>`); any other `out` is a file kept verbatim
(container ext appended only when the basename has none; a disagreeing ext warns in `warnings[]`);
`withData` adds the merged `data/**/*.json` dumps. A table the type cannot express fails the call
with exit `3` unless `withData` ships the dump. Result data: `{ok, type, name, container,
containerType, ext, entries, bytes, withData, week, mods[], delta, warnings[]}` where
`containerType` is the selected container token and `ext` is the actual output extension. `imc_convert` takes exactly one mod; `week` and `depot` are mutually exclusive, `depot` takes a
listing number or a folder, and no base flag means the installed build. `--base` no longer exists.
`format` is `auto` (default)/`patch`/`exmod`. `auto` decides the table half once: an
EXMOD-expressible mod writes one `<mod>.EXMOD` per source (no `.patch`, no `mod.info`), otherwise the
whole table half is the flat CF folder (`mod.info` + `*.patch` + an info-only `<mod>.EXMOD`); `patch`
always writes that folder; `exmod` always writes EXMOD. Assets never force `patch`: in both channels
every non-table file (assets, `UI/`, config JSON, ...) is copied verbatim as payload, and an asset
without a faithful `Actor` delta is carried unchanged instead of refused. The report keeps
`format: "auto"`, carries a per-target `channel` (`exmod`/`patch`) and flags carried files
`copied: true`. The source identity is carried into the `.EXMOD` header/`mod.info` (spec →
`mod.info` → `.modinfo.json` sidecar → name). `verify` replays any of the three and checks the
payload bytes. `diff` is `auto` (default), `forward` or `2way`: `auto` uses two-way only for a
proven base (explicit `depot`/`manifest`, or a base week matching the mod's declared week) and the
author-intent `forward` diff otherwise. `forward` keeps base-only rows/fields (never removes), emits
nested leaf ops, and filters the delta to the rows a shipped `.EXMOD` names. The report and `--json`
record the resolved policy as `diff` (`forward`/`2way`); `verify` replays with the matching expected
table.

### 4.5 Setup, self-update, help session

```json
{ "name": "imc_setup", "arguments": { "target": "data" } }
{ "name": "imc_setup", "arguments": { "target": "data", "week": 242 } }
{ "name": "imc_setup", "arguments": { "target": "data", "depot": "2" } }
{ "name": "imc_setup", "arguments": { "target": "repak", "check": true } }
{ "name": "imc_setup", "arguments": { "target": "opencode", "now": true } }
{ "name": "imc_setup", "arguments": { "target": "opencode", "now": true, "latest": true } }
{ "name": "imc_setup", "arguments": { "target": "opencode", "now": true, "force": true } }
{ "name": "imc_setup", "arguments": { "target": "imc-handler", "dryRun": true } }
{ "name": "imc_setup", "arguments": { "target": "imc-handler", "unregister": true } }
{ "name": "imc_update", "arguments": {} }
{ "name": "imc_update", "arguments": { "version": "latest", "preRelease": true } }
{ "name": "imc_ai_help_session", "arguments": { "command": "help" } }
{ "name": "imc_ai_help_session", "arguments": { "command": "ai", "editId": "0123456789ab" } }
{ "name": "imc_ai_help_session", "arguments": { "question": "why does my pack crash?" } }
{ "name": "imc_ai_help_session", "arguments": { "command": "help", "prompts": true } }
```

- `week` / `depot` are `setup data` only (a bare `week` is refused): unpack a stored depot's tables
  into `game_data_dir`; `week` and `depot` are mutually exclusive.
- `force` is accepted only by `setup data`, `setup all` and `setup repak`; other targets reject it.
  For `setup data`/`all` it always re-extracts the complete game data. An explicit `setup data`
  without `force` also leaves a full dump (a current dump is reused; a direct-mode marker is not
  data), while `setup all` stays marker-only in direct mode.
- `check` is `setup repak` only (read-only; do not combine with `force`).
- `unregister` / `dryRun` are `setup imc-handler` only.
- `imc_update` with no `version` lists releases. A source run reports instead of replacing itself.
- `imc_ai_help_session` adds `--no-wait` unless `prompts: true` (it never waits and never launches
  an AI either way). `question` is a bare operand answered first; the returned document carries it
  as `question` plus the resolved `Icarus.log` locations under `logs`. `prompts: true` prints the
  prompt catalog and cannot combine with `editId` or `question`.

### 4.6 Escape hatch: `imc_run`

```json
{ "name": "imc_run", "arguments": { "args": ["mods", "download", "Teleporter"] } }
{ "name": "imc_run", "arguments": { "args": ["convert", "MyMod", "--format", "exmod"], "cwd": "temp/sandbox" } }
{ "name": "imc_run", "arguments": { "args": ["--help"] } }
{ "name": "imc_run", "arguments": { "args": ["mods", "update", "all"], "timeoutMs": 600000 } }
```

`args` is the complete argv **after** the binary name. `--json` is appended unless
`"json": false` (informational heads excepted). `cwd` and `timeoutMs` are per-call; a timeout kills
the child and appends `[timed out after <n> ms]` to stderr. Refused with a tool error:
`args[0] == "start"` and any `--edit`.

---

## 5. Tool result shape

### 5.1 Normal result

```json
{
  "content": [{ "type": "text", "text": "{\n  \"week\": \"261\"\n}" }],
  "structuredContent": {
    "ok": true,
    "exitCode": 0,
    "command": ["week", "--json"],
    "data": { "week": "261" }
  },
  "isError": false
}
```

- `content[0].text` — pretty-printed parsed JSON when stdout is JSON, otherwise raw stdout (or
  stderr when stdout is empty), otherwise `(no output)`. On a non-zero exit it starts with
  `exit=<n>` and appends `[stderr]` when useful. Capped at 200,000 characters, then
  `\n...[truncated]`.
- `structuredContent.ok` — `true` iff `exitCode === 0`.
- `structuredContent.exitCode` — the CLI child's exit code (`0` ok, `1` failure, `2` partial,
  `3` setup/pack failure).
- `structuredContent.command` — the child argv, including any server-wide `--config <overlay>`
  appended **last**. Useful for reproducing the call in a terminal.
- `structuredContent.data` — present when stdout parses as JSON. NDJSON stdout (e.g. named
  `mods download/update`) becomes an **array**; a single document stays an object.
- `structuredContent.stdout` / `stderr` — present instead of `data` when stdout is not JSON.
- `isError` — mirrors a non-zero CLI exit. It does **not** mean the HTTP/JSON-RPC layer failed.

A non-zero CLI exit is a normal JSON-RPC result with HTTP `200`. Do not treat it as a transport
error.

### 5.2 JSON off

Call it with `"json": false`:

```json
{ "name": "imc_week", "arguments": { "json": false } }
```

```json
{
  "content": [{ "type": "text", "text": "261" }],
  "structuredContent": { "ok": true, "exitCode": 0, "command": ["week"], "stdout": "261\n" },
  "isError": false
}
```

### 5.3 Tool errors vs JSON-RPC errors

| failure | shape |
| --- | --- |
| unknown tool name | JSON-RPC error `-32602`, HTTP `200` |
| missing/invalid `arguments` field | tool result `{content:[{type:"text",text:"<message>"}], isError:true}` — **no `structuredContent`** |
| CLI exits non-zero | tool result with `isError:true`, `structuredContent.exitCode`, text prefixed `exit=<n>` |
| transport (bad JSON, wrong path, bad origin) | HTTP 4xx, JSON-RPC error or text |

Examples of the middle row: `imc_unpack` without `mod`, `imc_setup` without `target`,
`imc_pack_container` without `type`, `imc_mods_pin` with `permanent` + `unpin`, `imc_run` with an
empty `args` or `start`.

An invalid setup target such as `"bogus"` is **not** an argv-builder error: it reaches the CLI and
returns `isError: true`, `exitCode: 1`, with the CLI's JSON error in `data` and a text body starting
`exit=1`.

---

## 6. curl examples

The bash examples below assume `BASE=http://127.0.0.1:7331/mcp` (set once in §6.1).

### 6.1 Baseline (bash / zsh / Git Bash)

```bash
BASE=http://127.0.0.1:7331/mcp

curl -s "$BASE" \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"curl","version":"1.0.0"}}}'
```

Send JSON from a file (avoids quoting problems; `--data-binary` keeps newlines):

```bash
curl -s "$BASE" \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  --data-binary @payload.json
```

Heredoc, one request per invocation:

```bash
curl -s "$BASE" \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  --data-binary @- <<'JSON'
{
  "jsonrpc": "2.0",
  "id": 21,
  "method": "tools/call",
  "params": { "name": "imc_week", "arguments": {} }
}
JSON
```

### 6.2 Windows PowerShell

PowerShell aliases `curl` to `Invoke-WebRequest`. Use `curl.exe` for the real client:

```powershell
$base = 'http://127.0.0.1:7331/mcp'
$body = @{
  jsonrpc = '2.0'
  id      = 21
  method  = 'tools/call'
  params  = @{ name = 'imc_week'; arguments = @{} }
} | ConvertTo-Json -Depth 10

curl.exe -s $base `
  -H 'Content-Type: application/json' `
  -H 'Accept: application/json, text/event-stream' `
  --data-binary $body
```

Native PowerShell, no curl:

```powershell
$body = @{
  jsonrpc = '2.0'
  id      = 21
  method  = 'tools/call'
  params  = @{ name = 'imc_week'; arguments = @{} }
} | ConvertTo-Json -Depth 10

$res = Invoke-RestMethod -Uri 'http://127.0.0.1:7331/mcp' -Method Post `
  -ContentType 'application/json' -Body $body
$res.result.structuredContent.data
```

For a file payload: `--data-binary "@C:\path\payload.json"` (the `@` must be inside the quotes in
PowerShell).

### 6.3 Call a tool and read the data

```bash
curl -s "$BASE" \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":22,"method":"tools/call","params":{"name":"imc_mods_list","arguments":{"term":"workshop","filters":["week:261"]}}}' \
  | jq -r '.result.structuredContent.data'
```

On Windows without `jq`, pipe to `ConvertFrom-Json`:

```powershell
... | ConvertFrom-Json | ForEach-Object { $_.result.structuredContent.data }
```

### 6.4 Notification (expect `202`)

```bash
curl -i -s "$BASE" \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","method":"notifications/initialized"}'
```

```text
HTTP/1.1 202 Accepted
```

### 6.5 Transport errors

```bash
# 405 + Allow: POST
curl -i -s "$BASE"

# 404
curl -i -s http://127.0.0.1:7331/other

# 415
curl -i -s "$BASE" -H 'Content-Type: text/plain' -d '{}'

# 400 -32700
curl -i -s "$BASE" -H 'Content-Type: application/json' -d '{oops'

# 403 -32000
curl -i -s "$BASE" -H 'Origin: https://example.com' \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"ping"}'
```

---

## 7. JavaScript `fetch` client

Works in Bun and Node 18+ (global `fetch`). No SDK, no session id, no SSE parsing: one POST per
message. For a browser, put a same-origin proxy in front: the server validates `Origin` but sends
no CORS headers, so direct cross-origin `fetch` is blocked by the browser.

```js
class ImcMcpClient {
  constructor(url = 'http://127.0.0.1:7331/mcp') {
    this.url = url;
    this.nextId = 1;
  }

  async post(message) {
    const res = await fetch(this.url, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        accept: 'application/json, text/event-stream',
      },
      body: JSON.stringify(message),
    });
    if (res.status === 202) return null;
    const text = await res.text();
    if (!res.ok) throw new Error(`HTTP ${res.status}: ${text}`);
    return text ? JSON.parse(text) : null;
  }

  async request(method, params) {
    const msg = await this.post({ jsonrpc: '2.0', id: this.nextId++, method, params });
    if (msg?.error) throw new Error(`${msg.error.code}: ${msg.error.message}`);
    return msg.result;
  }

  async notify(method, params) {
    await this.post(params === undefined
      ? { jsonrpc: '2.0', method }
      : { jsonrpc: '2.0', method, params });
  }

  async initialize(clientInfo = { name: 'imc-js', version: '1.0.0' }) {
    const result = await this.request('initialize', {
      protocolVersion: '2025-06-18',
      capabilities: {},
      clientInfo,
    });
    await this.notify('notifications/initialized');
    return result;
  }

  listTools() {
    return this.request('tools/list');
  }

  callTool(name, args = {}) {
    return this.request('tools/call', { name, arguments: args });
  }

  readResource(uri) {
    return this.request('resources/read', { uri });
  }
}
```

Usage:

```js
const imc = new ImcMcpClient();
const info = await imc.initialize();
console.log(info.serverInfo);            // { name: 'imc-mcp', title: 'imc MCP server', version: '...' }

const week = await imc.callTool('imc_week');
console.log(week.structuredContent.data); // { week: '261' }

const mods = await imc.callTool('imc_mods_list', {
  term: 'workshop',
  filters: ['week:261'],
  json: true,
});
console.log(mods.structuredContent.data);

const { tools } = await imc.listTools();
console.log(tools.length);               // 22
```

Raw single call without the class:

```js
const res = await fetch('http://127.0.0.1:7331/mcp', {
  method: 'POST',
  headers: {
    'content-type': 'application/json',
    accept: 'application/json, text/event-stream',
  },
  body: JSON.stringify({
    jsonrpc: '2.0',
    id: 1,
    method: 'tools/call',
    params: { name: 'imc_status', arguments: {} },
  }),
});
const msg = await res.json();
if (msg.error) throw new Error(`${msg.error.code}: ${msg.error.message}`);
const { ok, exitCode, data } = msg.result.structuredContent;
```

Handling tips:

- `res.status === 202` means the message was a notification; there is no JSON body.
- A tool-level failure is `msg.result.isError === true`, not an HTTP error.
- A JSON-RPC failure is `msg.error`; an unknown tool is `-32602`.
- `data` may be an array (NDJSON commands) or absent (non-JSON output goes to `stdout`/`stderr`).
- Do not retry a mutating tool automatically; `imc_mods_download`, `imc_pack`, `imc_pack_container`
  and `imc_setup` change files.

---

## 8. stdio transport

```powershell
imc start mcp-stdio [-c <overlay.json>]
# from a source checkout
bun imc.ts start mcp-stdio
```

Same protocol surface, newline-delimited JSON on stdin/stdout:

- One complete JSON-RPC message per line; no `Content-Length` framing.
- **stdout is protocol only.** Logs, progress and child-process output go to stderr. Never parse
  stderr as protocol.
- A message with no `id` gets no line back.
- EOF on stdin stops the server after queued messages finish.
- The server prints a banner to stderr:
  `imc MCP server v0.1.149 - stdio transport`.

Minimal Node/Bun client:

```js
import { spawn } from 'node:child_process';
import readline from 'node:readline';

const child = spawn('bun', ['imc.ts', 'start', 'mcp-stdio'], {
  cwd: '<checkout>/app',        // absolute path is safest
  stdio: ['pipe', 'pipe', 'inherit'],
});

const rl = readline.createInterface({ input: child.stdout });
rl.on('line', (line) => {
  const msg = JSON.parse(line);
  if (msg.id === 1) {
    // initialized: send the notification, then list tools
    child.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n');
    child.stdin.write(JSON.stringify({ jsonrpc: '2.0', id: 2, method: 'tools/list' }) + '\n');
  }
  if (msg.id === 2) {
    console.log(msg.result.tools.length); // 22
    child.stdin.end();
  }
});

const init = {
  jsonrpc: '2.0',
  id: 1,
  method: 'initialize',
  params: {
    protocolVersion: '2025-06-18',
    capabilities: {},
    clientInfo: { name: 'stdio-js', version: '1.0.0' },
  },
};
child.stdin.write(JSON.stringify(init) + '\n');
```

Client registration:

```jsonc
// OpenCode (opencode.json / opencode.jsonc)
{
  "mcp": {
    "imc": {
      "type": "local",
      "command": ["bun", "<checkout>/app/imc.ts", "start", "mcp-stdio"],
      "enabled": true
    }
  }
}
```

```jsonc
// Claude Desktop / generic mcpServers
{ "mcpServers": { "imc": { "command": "imc", "args": ["start", "mcp-stdio"] } } }
```

---

## 9. MCP resources

`resources/list` exposes the local READMEs as `text/markdown`. A resource appears only if its file
exists next to the app directory, so a compiled binary shipped without the docs legitimately lists
only what it has (often nothing).

| URI | file | content |
| --- | --- | --- |
| `imc://docs/commands` | `COMMANDS.README.md` | every command, flag and JSON shape |
| `imc://docs/examples` | `EXAMPLES.README.md` | worked end-to-end examples |
| `imc://docs/automation` | `AUTOMATION.README.md` | PowerShell/Bash weekly loops |
| `imc://docs/faq` | `FAQ.README.md` | workflows, mod formats, troubleshooting |
| `imc://docs/wiki` | `wiki/index.md` | wiki router: contracts, codemap, changelog |

`resources/read` returns `{contents:[{uri, mimeType:"text/markdown", text}]}`. These `imc://docs/*`
URIs are **reserved** and are never treated as downloads by the `imc://` protocol handler.

---

## 10. Upstream APIs `imc` reads

These are **not** MCP endpoints. They are the public HTTP APIs the CLI uses for repos, metadata,
downloads, game updates and self-update. Documented so a client author can reproduce or debug what
`imc` reports. Treat them as read-only and respect each service's terms and rate limits.

Common headers used by `imc`: `User-Agent: icarus-mod-cli`; `Accept: application/vnd.github+json`
on `api.github.com`; `Accept: application/json` on NexusMods.

### 10.1 Repo registry (Firestore, gist, readme)

**Primary — Firestore REST (no key):**

```text
GET https://firestore.googleapis.com/v1/projects/projectdaedalus-fb09f/databases/(default)/documents/meta/repos?pageSize=300
```

In a shell, quote the URL (`curl "https://…/databases/(default)/…"`); the parentheses are shell
syntax otherwise.

The parser accepts the Firebase list document, a bare array, or `{repos:[...]}`:

```json
{
  "name": "projects/projectdaedalus-fb09f/databases/(default)/documents/meta/repos",
  "fields": {
    "list": {
      "arrayValue": {
        "values": [
          { "stringValue": "https://github.com/owner/repo" },
          { "stringValue": "mij->https://github.com/other/repo" }
        ]
      }
    }
  },
  "createTime": "2024-01-01T00:00:00Z",
  "updateTime": "2024-06-01T00:00:00Z"
}
```

In the Firebase shape each cell is a `stringValue` holding a URL; a bare array or `{repos:[...]}`
may also hold `{ "url": "...", "type": "<parser-id>" }` objects. Registered parser ids are `mij`
(GitHub `modinfo.json`), `cfr` (CrystalFerrai readme), `mir` (ModInfo Repository), `lrp` (local
folder) and `nmr` (NexusMods). `rj`, `gist` and `lrf` are registry ids, not parser ids. A retired
`repoid` key is still read with a warning; write `type`.

The active registry sources are the ordered `config.registries` entries (`{type, url, name}`; the
store value replaces the bundled list wholesale, `[]` = none). This public document has been
observed returning `403` on some networks. For `rj`, `imc` then uses its cached raw `repos.json`
document, then Icarus Mod Manager's own `repos.json` — there is no third-party fallback.

**Gist comments registry:**

```text
GET https://api.github.com/gists/5dc703c5cf73a41291bdcee400a8ca38/comments?per_page=100&page=1
```

Response is a GitHub comment array; only `body` is read:

```json
[
  { "body": "REPO->mij->https://github.com/owner/repo" },
  { "body": "REPO->https://github.com/another/repo" }
]
```

Marker grammar: `REPO->[<parserid>->]<url>` (case-insensitive `REPO->`, whitespace allowed after
it). Pages advance while a page returns 100 comments; the first short/empty page stops.

**Whole-repo readme (CrystalFerrai):**

```text
GET https://github.com/CrystalFerrai/IcarusMods/blob/main/Release/readme.md
```

`imc` normalizes GitHub `blob`/`raw` URLs to the raw host before fetching:

```text
GET https://raw.githubusercontent.com/CrystalFerrai/IcarusMods/main/Release/readme.md
```

### 10.2 GitHub `modinfo.json`

For a GitHub repo, `imc` tries raw URLs under `refs/heads/<branch>/`:

```text
GET https://raw.githubusercontent.com/<owner>/<repo>/refs/heads/main/modinfo.json
GET https://raw.githubusercontent.com/<owner>/<repo>/refs/heads/master/modinfo.json
```

also the filename variants `modinfo.json`, `ModInfo.Json`, `ModInfo.json`, `modinfo.Json`, then the
repo's default branch (from `GET https://api.github.com/repos/<owner>/<repo>`, cached 24 h).

Document shape:

```json
{
  "mods": [
    {
      "name": "SuperTeslaCoil",
      "author": "SalJam",
      "version": "1.2",
      "week": "261",
      "compatibility": "ALL",
      "description": "Short summary shown in listings.",
      "imageURL": "https://example.com/image.png",
      "readmeURL": "https://raw.githubusercontent.com/owner/repo/refs/heads/main/README.md",
      "files": {
        "exmodz": "https://example.com/SuperTeslaCoil.EXMODZ",
        "pak": "https://example.com/SuperTeslaCoil.pak"
      }
    }
  ]
}
```

`files` values may be absolute URLs or paths relative to the modinfo document. A remote document
declaring `file://` references is rejected (a remote repo cannot point at local files). A per-mod
`readmeURL` wins over the repo-level readme.

### 10.3 NexusMods (GraphQL v2 + v1 download link)

Discovery is anonymous; only the download link needs a key.

```text
POST https://api.nexusmods.com/v2/graphql
Accept: application/json
Content-Type: application/json
```

Body: `{ "query": "<query>", "variables": { ... } }`.

Game id:

```json
{
  "query": "query($domain: String!) { game(domainName: $domain) { id name domainName } }",
  "variables": { "domain": "icarus" }
}
```

Paged mods (server caps a page at 80 nodes even when `count` is 100):

```json
{
  "query": "query($domain: String!, $count: Int, $offset: Int) { mods(filter: {gameDomainName: [{value: $domain, op: EQUALS}]}, count: $count, offset: $offset) { totalCount nodes { modId name version author summary pictureUrl adultContent status } } }",
  "variables": { "domain": "icarus", "count": 80, "offset": 0 }
}
```

Files for one mod:

```json
{
  "query": "query($modId: ID!, $gameId: ID!) { modFiles(modId: $modId, gameId: $gameId) { fileId name version category uri primary sizeInBytes detectedFileExtension } }",
  "variables": { "modId": "1234", "gameId": "5678" }
}
```

Full description for `--readme`:

```json
{
  "query": "query($modId: ID!, $gameId: ID!) { mod(modId: $modId, gameId: $gameId) { modId name version author summary description } }",
  "variables": { "modId": "1234", "gameId": "5678" }
}
```

HTTP `200` with a non-empty `errors[]` is a GraphQL failure, not a success. If the data is missing,
treat it as a failure too.

Download link (v1, key required):

```text
GET https://api.nexusmods.com/v1/games/<domain>/mods/<modId>/files/<fileId>/download_link.json
apikey: <IMC_NEXUS_API_KEY or credentials.json nexus.apiKey>
```

A website-minted `nxm://` link can instead pass `?key=<key>&expires=<expires>` (one-time
credentials; never store or log them). Response is a URL list:

```json
[{ "URI": "https://.../download?..." }]
```

or `{ "urls": [ ... ] }`. Status handling: `401` bad key, `403` free account (use the website's
"Mod manager download" or import manually), `410` expired link, `429` rate limit. API keys are
never printed in `imc` output.

### 10.4 SteamCMD game updates

```text
GET https://api.steamcmd.net/v1/info/1149460     # Icarus client
GET https://api.steamcmd.net/v1/info/2089300     # dedicated server
```

The public-branch record nests at `data.<appid>.branches.public` (documented) or
`data.<appid>.depots.branches.public` (observed for the dedicated server):

```json
{
  "data": {
    "1149460": {
      "branches": {
        "public": {
          "buildid": "27051540",
          "timebuildupdated": 1764892800,
          "timeupdated": 1764892800
        }
      }
    }
  }
}
```

`buildid` is coerced with `Number()` (strings are common); epochs are **seconds**. Invalid or
missing values are ignored. `imc` caches both success and failure for `steamcmd_cache_timeout`
(default `"00:10"`, i.e. 10 minutes); `imc data --fresh` replaces the cache only when the fresh
fetch succeeds.

### 10.5 GitHub releases (self-update)

```text
GET https://api.github.com/repos/BananaAcid/icarus-mod-cli/releases?per_page=30
GET https://api.github.com/repos/BananaAcid/icarus-mod-cli/releases/latest
GET https://api.github.com/repos/BananaAcid/icarus-mod-cli/releases/tags/v<version>
```

Fields used: `tag_name`, `name`, `body` (release notes), `published_at`, `prerelease`, `draft`,
`html_url`, and `assets[]` with `name`, `browser_download_url`, `size`, `digest`
(`sha256:<hex>`, absent on older assets). The list endpoint includes pre-releases; `/releases/latest`
does not, which is why `imc update --pre-release` uses the list. Override the API base for tests
with `IMC_UPDATE_API` (default `https://api.github.com`).

### 10.6 Pinned tool downloads

| tool | URL |
| --- | --- |
| repak v0.2.3 (Windows x64) | `https://github.com/trumank/repak/releases/download/v0.2.3/repak_cli-x86_64-pc-windows-msvc.zip` |
| repak v0.2.3 (Linux x64) | `https://github.com/trumank/repak/releases/download/v0.2.3/repak_cli-x86_64-unknown-linux-gnu.tar.xz` |
| 7-Zip 26.06 (Windows) | `https://github.com/ip7z/7zip/releases/download/26.06/7z2606-extra.7z` |
| 7-Zip 26.06 (Linux x64, arm64, x86, arm) | `.../26.06/7z2606-linux-x64.tar.xz`, `.../7z2606-linux-arm64.tar.xz`, `.../7z2606-linux-x86.tar.xz`, `.../7z2606-linux-arm.tar.xz` |
| 7-Zip 26.06 (macOS arm64, x64) | `.../26.06/7z2606-mac.tar.xz`, `.../7z2606-mac-x64.tar.xz` |
| UnrealPak | `https://github.com/Jimk72/Icarus_Software/raw/main/UnrealPak.zip` |

`setup repak` and `setup 7zip` download the pinned asset for the current OS/arch into the app temp
folder. repak v0.2.3 publishes nothing for macOS or arm64, so those platforms fall back to UnrealPak
or report the unsupported target. `setup repak`, `setup 7zip`, `setup opencode now` and
`setup unrealpak` stream to disk and show the same live
`Downloading <tool> ... <MB> / <MB> (<pct>%)` stderr activity line as `imc mods download` on an
interactive TTY (`--no-progress` / `IMC_NO_PROGRESS=1` turns it off; piped and `--json` runs never
show it).

### 10.7 `imc://` protocol handler (local, not HTTP)

`imc setup imc-handler [--unregister] [--dry-run]` registers the per-user OS scheme handler, which
runs `imc mods download "<uri>"`.

| form | meaning |
| --- | --- |
| `imc://download/<percent-encoded-mod>` | canonical; preserves case |
| `imc://<mod>` | short form (authority may be lowercased by the OS/browser) |
| `imc:///<mod>`, `imc:/<mod>` | empty authority / single slash, accepted |
| `imc://https://host/path`, `imc://http://host/path` | one http(s) URL operand, as provided - downloaded exactly like `imc mods download "<url>"` |
| `imc://https//host/path` | the browser's serialization of the above (scheme `imc`, host `https`, empty port dropped) - same download |
| `imc://download/https://host/path` | URL behind the canonical prefix |
| `imc://docs/<page>` | reserved for MCP resources, never a download |

The URL operand keeps the URL verbatim (percent-encoding included, no double decode); only `http` and
`https` are accepted, and a host is mandatory. Query strings/fragments are legal in the URL form (they
are not legal in a mod name).

Rejected: empty values, control characters, any non-http(s) scheme (`imc://file://...`,
`imc://javascript:...`, `imc://ftp://...`), a leading `-` or `--`, path separators, `.`/`..` traversal,
`?`/`#` junk (mod names only), over-long values (512 chars for a mod name, 2048 for a URL). Registration
is per-user (Windows `HKCU`, Linux `.desktop` + `xdg-mime`); macOS is instructions-only. `--dry-run`
prints the exact plan and changes nothing; `--unregister` removes only imc's own key/file.

When the invocation carried an `imc://` operand, the command keeps its console open after finishing
(`Press any key to close this window...`) so the download lines and the merged-pack deploy offer stay
readable. `--json` runs and non-TTY stdin/stdout never wait.

---

## 11. Quick reference

| item | value |
| --- | --- |
| default endpoint | `http://127.0.0.1:7331/mcp` |
| method | `POST` only |
| content type | `application/json` |
| response | single JSON document (`200`) or empty (`202`) |
| protocol versions | `2025-06-18`, `2025-03-26`, `2024-11-05` |
| server name | `imc-mcp` |
| tools | 22 (21 command wrappers + `imc_run`) |
| auth | none |
| sessions / SSE | none |
| stdio | `imc start mcp-stdio`, newline-delimited JSON |
| logs | stderr only |

For a first request, send `initialize`; then `notifications/initialized`; then `tools/list` or
`tools/call`. A complete minimal round trip:

```bash
BASE=http://127.0.0.1:7331/mcp
curl -s "$BASE" -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"curl","version":"1.0.0"}}}'
curl -s "$BASE" -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","method":"notifications/initialized"}'
curl -s "$BASE" -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"imc_week","arguments":{}}}'
```

## License and third-party notices

`imc` is MIT-licensed. Third-party code and code ported or derived from a third-party source -
including the Apache-2.0 **CrystalFerrai/IcarusModManager** `cfp` patch channel - are listed with
their copyright notices and full license texts in
[THIRD-PARTY-NOTICES.md](https://github.com/BananaAcid/icarus-mod-cli/blob/main/THIRD-PARTY-NOTICES.md).
`LICENSE` and `THIRD-PARTY-NOTICES.md` ship with every release.
