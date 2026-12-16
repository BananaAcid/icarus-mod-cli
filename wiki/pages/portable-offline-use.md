---
type: entity
area: portable
updated: 2026-12-16
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.2.199
---

# Portable and offline use

`imc` is a single executable with no installer and no service. A USB stick, a network share or a
locked-down machine can run it fully offline as long as the game data, your archives and the tools
are already local. This page collects the settings that make that self-contained; `imc config` is
always the authority for the effective value and where it came from.

## Keep the install self-contained

Put beside `imc` (the "app dir"):

- `FAQ.README.md`, `COMMANDS.README.md`, `AUTOMATION.README.md`, `EXAMPLES.README.md` and `wiki/` —
  the AI help session and the MCP resources read them local-first;
- `config.json` — sparse overrides (below);
- `prompts.json` — optional prompt overrides (deep-merged over the packaged templates);
- `registry.json` — optional local repo list;
- `repak`/`7z` — or let `imc setup` fetch them while you still have network.

`config.json` next to `imc` pins everything to the folder:

```json
{
  "permissible_path_overwrite": "appdir",
  "app_temp_dir": ".cache"
}
```

`permissible_path_overwrite: "appdir"` makes `config.json`/`prompts.json`/`registry.json` live next
to `imc` instead of `~/.config` or `%LOCALAPPDATA%`. `app_temp_dir` resolves against the app dir, and
its sub-folders resolve against it: `downloads`, `extracted`, `game_data`, `edits`, `repacked`,
`convert` (the defaults are in `EXAMPLES.README.md`).
The whole folder then travels as one unit. The config ladder is unchanged —
[config store](imc-config-store.md#the-ladder-binding).

## Tools

`imc setup repak`, `imc setup 7zip` and `imc setup unrealpak` download the missing tools (on an
interactive TTY with the same live byte-count stderr activity line as `imc mods download`); on an
offline machine, place them first and point at them:

```json
{
  "sevenzip_path": "tools\\7z.exe",
  "unrealpak_path": "tools\\UnrealPak.exe",
  "pak_tool": "repak"
}
```

`pak_tool` picks the primary backend (`repak` default, `unrealpak` opt-in); the other stays as a
fallback. `imc setup` itself needs network only for the download steps.

## Only the downloads folder

Copy archives into `<app_temp_dir>\downloads\` (default `.cache\downloads`). With no operand,
`imc mods download` lists that store, `imc mods extract` lists the extracted store, and `imc mods`
searches both; `imc unpack <name-or-path>` unpacks by name or path. Nothing here contacts a repo.
`imc mods download <repo name>` still needs a configured source — a manually copied archive used as
`imc <archive>` works offline.

## Local and network repositories

`imc setup registry.json` seeds a demo `registry.json` next to `imc`; edit its `repos[]` list. Each
entry is `{url, type}`, and a `file://` URL (or a UNC share) is a repository directory:

```json
{
  "schemaVersion": 1,
  "repos": [
    { "url": "file:///D:/mods/Icarus-Mods", "type": "mij" },
    { "url": "file://server/share/icarus-mods", "type": "mij" }
  ]
}
```

`mij` reads the repo's `modinfo.json` and relative readmes anchor on that directory. Keep
`permissible_path_overwrite: "appdir"` so the registry file travels with the install. `imc repos`
prints the merged source list. Types and the `mij`/`mir`/`cfr` parsers:
[registries](imc-repos-and-mergeoptions.md#registries-registries).

## AI help with a local model (OpenCode + Ollama)

`imc help` / `imc --edit` launch an entry from `config.ai_agents`; the prompt is passed with
`{prompt}` or `{prompt_file}`. A local model keeps the whole session offline:

1. Install [Ollama](https://ollama.com), pull a coding model, and start it:
   `ollama pull qwen3:8b` then `ollama serve`.
2. OpenCode V2 discovers Ollama at `http://127.0.0.1:11434` automatically. Select
   `ollama/qwen3:8b` with `/models`, or set it in `opencode.json(c)` in the folder you run `imc`
   from (the AI's working directory is your current directory):

   ```jsonc
   {
     "$schema": "https://opencode.ai/config.json",
     "model": "ollama/qwen3:8b"
   }
   ```

   For a remote/proxied Ollama, set `providers.ollama.settings.baseURL` to its OpenAI-compatible
   URL including `/v1`. No OpenCode account is needed for local models.
3. Add a matching `ai_agents` entry to `config.json`:

   ```json
   {
     "ai_agents": [
       { "name": "opencode (local)", "cmd": "opencode run {prompt}" }
     ]
   }
   ```

   The shipped default is `opencode --standalone --prompt {prompt}`; use whichever non-interactive
   form your installed OpenCode accepts. `imc setup opencode` only reports the external + local
   internal installs/versions (marking the used one) and prints the short `Then set it up:` steps
   or the full install/setup guidance; the explicit `imc setup opencode now [--latest]`
   downloads and configures the internal OpenCode (`config.opencode_dir`, preconfigured for the free
   DeepSeek model, kept local to IMC - never in a global config folder; it needs network once - also
   `--latest` resolves the latest release from GitHub). `now` proves that local config is discovered
   (`debug config --standalone` names the config document + model) and launches/checks the internal
   binary with `--standalone` forced (unless the template already has `--standalone`/`--server`) and
   `OPENCODE_CONFIG_DIR=<opencode_dir>/config`, so the shared OpenCode background service never
   applies its global config instead.

## What still needs network

`imc update`, `imc mods download <repo name>`, Nexus downloads, repo fetches and the download steps
of `imc setup`. Everything that reads local archives/folders, the game-data cache or a built `.pak`
— pack, convert, deploy, `status`, `data`, `week` — runs offline. `imc deploy` can target a local
folder or `file://` path; see [deploy](imc-deploy.md).

## Related

- [AI help session](imc-help-session.md) — prompt provenance and `imc help --prompts`.
- [MCP server](imc-mcp-server.md) — `imc://docs/wiki` and the other local doc resources.
- [Config store](imc-config-store.md) — the three-layer ladder and cache invariants.
- [Repositories](imc-repos-and-mergeoptions.md) — registry types and parsers.
