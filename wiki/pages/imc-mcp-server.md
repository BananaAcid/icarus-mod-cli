---
type: entity
area: mcp
updated: 2026-12-27
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2026-12-19-json-layout-spec, 2026-12-19-json-layout-spec-extension, 2026-12-23-todos-ue4ss-rework]
as-of: 0.3.243
---

# imc MCP server (`imc start mcp`)

The CLI exposed to AI agents over the Model Context Protocol. `imc start` hosts the long-running
services: bare `imc start` starts every **default** service, and `mcp` (Streamable HTTP) is currently
the only one. `mcp-stdio` serves the same protocol surface over stdio but is **opt-in** — a client
launches it directly, so the bare form never starts it (that would hand a stray `start` the
terminal's stdin). The command surface stays the grammar's — the server owns no CLI parsing of its
own.

## Transports

| service | transport | endpoint |
| --- | --- | --- |
| `mcp` (default, started by bare `imc start`) | Streamable HTTP (MCP 2025-03-26 / 2025-06-18) | `POST http://<mcp_http_host>:<mcp_http_port>/mcp` |
| `mcp-stdio` (opt-in only) | newline-delimited JSON-RPC 2.0 on stdin/stdout | none (a client launches the process) |

Streamable HTTP, one POST endpoint (fixed path `/mcp`):

- A JSON-RPC request returns ONE `application/json` document (the spec allows JSON or SSE; JSON needs
  no stream state and every client must accept it). A notification — or a batch with no request —
  returns `202 Accepted` with no body.
- `GET`/`DELETE` return `405` (`Allow: POST`): no server-initiated streams and no sessions.
- Guards: foreign `Origin` → `403` (DNS rebinding); non-JSON `Content-Type` → `415`; malformed JSON
  → `400` (`-32700`); an unsupported `MCP-Protocol-Version` → `400`; any other path → `404`.
- Needs Bun (`Bun.serve`); every source run and the compiled binary are Bun, and `mcp-stdio` is the
  fallback for any other host. Compiled binaries between 0.1.117 and 0.2.183 were built with
  `trim.remove` dropping `serve`, so their `imc start mcp` exited `ERR_FEATURE_REMOVED`; 0.2.184 keeps
  `serve` (see [build and versioning](imc-build-and-versioning.md#single-binary-build-bun-build---compile)).

Endpoint config: `mcp_http_host` (default `127.0.0.1`, localhost only) and `mcp_http_port` (default
`7331`; `0` = OS picks). `--host <ip>` / `--port <n>` on `imc start mcp` override them for one run
(the config/default covers whichever flag is absent); `--port` takes `0-65535`, and `mcp-stdio`
refuses both flags because it has no HTTP endpoint. The bound URL is logged to stderr (`0.0.0.0`
binds every interface but the banner prints the loopback URL). `0.0.0.0`
exposes the server with **no authentication** — trusted networks only. A present but invalid value is
reported to stderr and falls back to the default (never silently ignored); port `0` is valid.

## Server shape

- **One grammar**: a tool call spawns the real CLI (`imc ... --json`) and returns stdout, stderr and
  the exit code. There is no second implementation of a command, flag or JSON shape.
- **Typed tools + escape hatch**: one tool per command surface (below) and `imc_run` for any argv.
  `imc_run` refuses `start` (no nested server) and `--edit` (no keyboard); a waiting `help`/`ai`
  session is auto-converted to `--no-wait`.
- **`-c/--config` is session-wide**: `imc start mcp [-c <overlay>]` (and `mcp-stdio`) forwards the
  overlay to every child. Relative paths still resolve from the server's working directory.
- **Resources**: the local `COMMANDS`/`EXAMPLES`/`AUTOMATION`/`FAQ` READMEs plus `wiki/index.md` are
  exposed as `imc://docs/*` `text/markdown` (`imc://docs/wiki` for the wiki). A compiled binary
  without the files beside it simply lists none.

## Tool catalog

| tool | CLI |
| --- | --- |
| `imc_help`, `imc_version` | `imc --help [topic]` (optional `topic`: only that command/option entry block), `imc --version` |
| `imc_config` | `imc config ["<search term>"] [--descriptions] [--initial]`, `imc config set <exact_config_key> <json>`, `imc config reset <exact_config_key>` (fields `search`, `action: "set"\|"reset"`, `key`, raw-JSON `value`) |
| `imc_week`, `imc_status`, `imc_repos`, `imc_data`, `imc_game_updates` | the matching read-only commands |
| `imc_mods_list` | `imc mods [term]` |
| `imc_mods_download` / `imc_mods_extract` / `imc_mods_update` / `imc_mods_meta` | `imc mods <sub> ...` |
| `imc_unpack` | `imc unpack <mod>` |
| `imc_pack` | `imc <mod> ...` (repack/merge) |
| `imc_pack_container` | `imc pack <mod> ... (--type <t> \| --preset <p>)` (container, no `.pak`; `type` or `preset` required; preset aliases `exmod`/`patch`/`bundle`/`modpack`) |
| `imc_convert` | `imc convert <mod>` |
| `imc_setup` | `imc setup <target> [now] [--force]` (incl. `imc-handler`/`nxm-handler` `[--unregister] [--dry-run]`, `ue4ss [now] [--force] [--uninstall]`; `now` only valid with `opencode`/`ue4ss`, and refused with `uninstall` on `ue4ss`; `nxm-handler` is info-only inside `all`) |
| `imc_update` | `imc update [latest\|version]` |
| `imc_ai_help_session` | `imc help\|ai --no-wait ["<question>"]`, or `imc help --prompts` with `prompts:true` |
| `imc_run` | any argv (except `start` / `--edit`) |

`imc_config` is the one read/write typed tool (`readOnlyHint: false`, `destructiveHint: false`):
display/search accepts `search` (plus `descriptions`/`initial`), while `action: "set"` needs `key` +
raw JSON `value` and `action: "reset"` needs `key`; conflicting fields (action with
search/descriptions/initial, missing key/value, value on reset) are rejected when building argv.
`set` writes the key explicitly even when the value equals the package default; only `reset`
removes it. The result JSON masks secret-like values exactly like the CLI.

Each typed tool accepts its command's flags plus `json` (default true). A non-zero exit is a tool
result with `isError: true` and the CLI's stderr in the text — never a JSON-RPC transport error.
`structuredContent` is `{ok, exitCode, command, data}` when stdout parses as JSON (whole-document
stdout from every command, including the streamed `{"mods":[...]}` / `{"deployed":[...]}` /
`{"targets":[...]}` / `{"steps":[...]}` documents with closing `ok`/`error`/`summary`, becomes
one object; a legacy NDJSON stdout falls back to an array).

`imc_mods_download` also accepts `imc://download/<mod>` / `imc://<mod>` operands. A merged-pack
download is offered for deploy only on a TTY, so an MCP call (always `--json`) never prompts; the
records carry `mergedPack` / `deploySignals` / `deploySuggested` instead.

## Binding rules

- **`mcp` is the default, `mcp-stdio` is opt-in.** `START_ALL_SERVICES` = `['mcp']`; a bare
  `imc start` never starts a stdio service, because the client must own that stdin.
- **All commands and flags stay reachable.** A new CLI surface is either added as a typed tool or
  remains reachable through `imc_run`; the catalog must never become the only grammar. The typed
  `imc_setup` target enum mirrors the `imc setup` help rows in order (probe check 18).
- **A new README resource is added twice.** `resourceList` and `readResource` keep separate lists; a
  file in only one is invisible or unreadable. See command docs sync.
- **stdout is protocol-only.** Any log or child output written to stdout corrupts a stdio session;
  use stderr. `IMC_MCP=1` is set for every child. The HTTP transport keeps stdout empty and logs only
  to stderr.
- **No interactive surface.** `--edit` is a hard error in an MCP child (`IMC_MCP=1` guard in
  `main()`), and `help`/`ai` runs only with `--no-wait`. The terminal remains the way to pause.
- **`imc start` grammar is narrow.** Only an optional service name plus `-c/--config`, and (for
  `mcp`) the HTTP bind overrides `--host`/`--port`; every other flag or operand is refused, not
  ignored. `--host`/`--port` are refused with `mcp-stdio`.
- **The HTTP shape is fixed**: POST-only `/mcp`, JSON responses, `202` for notifications, `405` for
  GET/DELETE, and the Origin/protocol/content-type guards above. No sessions, no SSE.
- **Config values are never silently ignored**: an invalid `mcp_http_host`/`mcp_http_port` is
  reported on stderr and falls back to its default.
- **Child processes use an argument array** (never a shell string), matching the pack/extraction
  rule in [imc-pack-flow](imc-pack-flow.md#archive-extraction-backends-v10044-no-powershell).

## Client registration

```jsonc
// OpenCode - remote Streamable HTTP (run `imc start mcp` yourself first)
{ "mcp": { "imc": { "type": "remote",
  "url": "http://127.0.0.1:7331/mcp", "enabled": true } } }
```

```jsonc
// OpenCode - stdio (the client launches the server)
{ "mcp": { "imc": { "type": "local",
  "command": ["bun", "<checkout>/app/imc.ts", "start", "mcp-stdio"], "enabled": true } } }
```

Replace `<checkout>` with the path to the imc checkout (`bun` accepts forward slashes).

```jsonc
// Claude Desktop / generic mcpServers (stdio)
{ "mcpServers": { "imc": { "command": "imc", "args": ["start", "mcp-stdio"] } } }
```

## Where the code lives

| piece | file |
| --- | --- |
| protocol loop, catalog, argv builders, child runner, stdio transport, HTTP handler/boot | `app/platform/mcp_server.ts` (`runMcpServer`, `handleMcpHttpRequest`, `runMcpHttpServer`, `MCP_HTTP_PATH`, `MCP_SUPPORTED_PROTOCOL_VERSIONS`) |
| service lists, `start` grammar, HTTP endpoint normalization, service boot | `app/commands/start.ts` (`START_ALL_SERVICES`, `START_EXTRA_SERVICES`, `parseStartHead`, `startCommandProblem`, `resolveStartHttpEndpoint`, `runStartCommand`) |
| `start` parse call, `--host`/`--port` parsing, problem throw, `IMC_MCP` guard, `MAIN_COMMANDS` entry + `mcpHttp` host context | `app/main.ts` |
| unit battery (protocol + HTTP handler) | `tests/test_mcp_server.mjs` |
| `start` grammar / service split / endpoint config (unit) | `tests/test_start_command.mjs` |
| stdio e2e probe | `tests/probe_mcp_e2e.mjs` |
| Streamable HTTP e2e probe | `tests/probe_mcp_http_e2e.mjs` |

See also: [API endpoint reference](../../APIENDPOINTS.README.md) (direct URLs, JSON-RPC payloads,
curl and `fetch` clients), [overview](imc-overview.md),
[contracts](imc-contracts.md), [testing](imc-testing.md).
