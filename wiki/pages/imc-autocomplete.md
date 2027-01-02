---
type: entity
area: setup
updated: 2026-12-27
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.3.243
---

# Shell completions (`app/autocomplete/`, `imc setup autocomplete`)

Shell completion/autosuggest for `imc` ships **inside the binary**: one shared data spec
(`app/autocomplete/spec.json`) and four shell templates (`imc.bash`, `imc.zsh`, `imc.fish`,
`imc.ps1`; PowerShell 7 `pwsh` and Windows PowerShell 5.1 `powershell` share `imc.ps1`). Renderers
and install logic live in `app/core/autocomplete.ts`; the CLI step is
`app/commands/setup_autocomplete.ts`.

## Completion data and templates

- **Single source of truth** — `spec.json` (`schemaVersion`, `program: "imc"`, `globalFlags`,
  `choices`, `flags`, `enums`, `contexts`):
  - `choices` groups candidates (`{value, desc}`) for the root commands, `setup` targets,
    `autocomplete` shells, `start` services, `mods` subcommands, `ue4ss` modes, `update` operands,
    pack presets/types/containers, `config` operands (`set`, `reset`), merge-option flags, etc. The root group is `commands` (help
    order: `help`, `ai`, `start`, `config`, `week`, `repos`, `data`, `status`, `update`, `game`,
    `unpack`, `mods`, `convert`, `deploy`, `pack`, `setup`).
  - `flags` maps every flag to `{desc, value: "none" | "required" | "optional"}`.
  - `enums` maps value flags to their values (`--format`, `--unpacker`, `--preset`, `--type`,
    `--container`, `--diff`, `--pin-version`, `--week`, `--image`, ...).
  - `contexts` keys are `root`, `repack` (bare `<mod>` fallback), a command, or `"<command> <subcommand>"`;
    each has `args` (choices group), `flags` and/or `subcommands` (parent args and `"cmd sub"` drift
    guard). `config set`/`config reset` subcontexts offer no args and hide `--descriptions`/`--initial`.
- **Validation** — `buildAutocompleteModel()` throws on a spec typo at import/render time:
  unknown global/enum/context flags, invalid value kinds, unknown choice groups, unknown context
  keys, malformed subcontext keys, a declared subcommand without its `"key sub"` context, a
  subcontext missing from the parent args, and tabs/newlines in candidate text. `AUTOCOMPLETE_MODEL`
  is the built-in model from `spec.json`.
- **Templates** carry the shell-specific functions; the generated data block replaces the
  `# __IMC_DATA__` marker at render time (`renderAutocompleteScript(shell)`):
  - **bash** — `_IMC_COMMANDS`/`_IMC_SUBCONTEXTS`/`_IMC_VALUE_FLAGS` (space-padded ANSI-C strings),
    `declare -A _IMC_CTX_ARGS`/`_IMC_CTX_FLAGS`/`_IMC_ENUMS`, `_IMC_GLOBAL_FLAGS`;
    `complete -o default -F _imc_complete imc`.
  - **zsh** — same resolver and data names via `typeset -A`; uses 1-based positional arrays,
    `compadd -d descs -a vals`, `_files` fallback and `compdef _imc_complete imc` (autoloads
    `compinit` when missing).
  - **fish** — `function __imc_data <key>` switch emitting `word\tdesc` lines, plus
    `_IMC_KNOWN_CMDS`/`_IMC_SUBCONTEXTS`/`_IMC_VALUE_FLAGS`/`_IMC_ARG_CTXS`; `__imc_scan`,
    `__imc_complete`, and `__imc_file_context` (allows file completion only when the context has
    no candidates).
  - **PowerShell** — `$global:ImcCompletionData` hashtable (`KnownCommands`, `SubContexts`,
    `ValueFlags`, `GlobalFlags`, `Args`, `Flags`, `Enums`), `function global:__ImcComplete` and
    `Register-ArgumentCompleter -Native -CommandName imc`. A one-element candidate list uses the
    unary-comma form `@(,@('w', 'd'))` because PowerShell flattens a nested one-pair literal to two
    strings.

## Resolver grammar

The same algorithm is the reference `resolveAutocompleteCandidates(model, cur, prior)` and the
per-shell `_imc_resolve`/`__imc_scan` implementation (`prior` = tokens before the cursor, program
name removed):

1. Scan prior tokens: a value flag (`required` or `optional`) sets `skipNext` (the next token is
   its value unless that token starts with `-`, in which case it is parsed as the next flag).
   Non-flag tokens are positionals.
2. Context: no positional → `root`; first positional = a known command → that command (and a
   known second positional `"cmd sub"` → that subcontext); an **unknown first positional** →
   `repack` fallback at depth 1 (bare `imc <mod> --out ...`).
3. If a value flag expects its value: offer that flag's `enums` only (if any).
4. Else if the current word starts with `-`: context flags (non-root) + global flags.
5. Else if the positional count equals the context depth: that context's `args` choices.
6. Otherwise the shell's default file completion applies (`complete -o default`, zsh `_files`,
   fish `__imc_file_context`, PowerShell's native default).

Prefix filtering is case-sensitive in bash/zsh/fish and ordinal-ignore-case in PowerShell, matching
each shell's normal completion behaviour.

## `imc setup autocomplete` command

- **Grammar** — `imc setup autocomplete [bash|zsh|fish|pwsh|powershell|all] [--show] [--json]`.
  The operand is trimmed/lowercased; omitted = the OS default shell (Windows: `powershell`;
  elsewhere the `$SHELL` basename when it is `bash`/`zsh`/`fish`/`pwsh`, else `bash`). `all`
  expands to the OS set — Windows: `powershell, pwsh, bash, zsh, fish`; other OSes:
  `bash, zsh, fish, pwsh`.
- **Installs** — writes the rendered script to `%LOCALAPPDATA%\imc\autocomplete\imc.<ext>`
  (Windows; fallback `<home>\AppData\Local`) or
  `${XDG_DATA_HOME:-~/.local/share}/imc/autocomplete/imc.<ext>` (elsewhere). Profile-backed shells
  get ONE managed block (`# >>> imc autocomplete >>>` … `# <<< imc autocomplete <<<`) dot-sourcing
  the script in `.bashrc`, `.zshrc`, or the PowerShell profile — Windows:
  `Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1` for `powershell` and
  `Documents\PowerShell\Microsoft.PowerShell_profile.ps1` for `pwsh`; elsewhere
  `${XDG_CONFIG_HOME:-~/.config}/powershell/Microsoft.PowerShell_profile.ps1` for both. Fish is a
  drop-in at `${XDG_CONFIG_HOME:-~/.config}/fish/completions/imc.fish` with no profile edit.
  `upsertAutocompleteBlock()` replaces an existing block in place (CRLF-aware after the end marker),
  preserves bytes outside the markers, repairs a start without an end marker by replacing from the
  marker on, and is idempotent. An identical script is not rewritten (`already up to date`); the
  profile logs `created profile` / `updated profile` / `already installed`. Installed scripts embed
  a `spec.json` snapshot; re-run `imc setup autocomplete [<shell>|all]` after an update to refresh.
- **`--show`** — prints ONLY the rendered script to stdout (no log lines, no files, no JSON) for
  redirection (`imc setup autocomplete --show > auto.txt`). It takes a single shell (not `all`),
  works for `powershell` on any OS, and cannot be combined with `--json` (exit `1`). With no operand
  it prints the OS default shell's script.
- **Refusals** — `--show` on any other setup target, an unknown shell, more than one operand,
  `--show all`, `--show --json`, installing `powershell` (Windows PowerShell 5.1) off Windows, and
  `--force` all exit `1`; I/O failures log `could not write <path>` / `could not update <path>` and
  return `false` (exit `3`); with `all`, the remaining shells still install after one fails. The
  install logs `[Setup] [autocomplete] installed (<shells>) - restart the shell to load the
  completions` in human mode (`Setup autocomplete: installed ...` on `--json` stderr).
- **Inside `setup all`** — the step is **info-only**: it logs the
  `imc setup autocomplete <shell>|all` install hint and the shell list and returns true without
  editing any script, rc or profile file. The step sits between `wiki` and `nxm-handler`.
- **MCP** — `imc_setup` accepts `shell` (`bash|zsh|fish|pwsh|powershell|all`) and `show` (boolean);
  both are refused for other targets, and `show: true` requires `json: false` (the tool pushes
  `--show` but never `--json`).

## Assets in the AOT binary

The `--asset` idea is not a Bun flag. The templates are imported as **text modules**
(`import bashTemplate from '../autocomplete/imc.bash' with { type: 'text' }`, typed in
`app/types/text_assets.d.ts`; `spec.json` is a JSON module import) and Bun bundles their contents
into the source run and the compiled single binary. The real `builder/build_bun.mjs` AOT + trim
build (without `--ue5`) and the compiled binary's `setup autocomplete --show` output were verified
after this change; the scripts are byte-identical to source renders (no sidecar `.bash`/`.ps1` files
are shipped). `imc setup autocomplete` touches no network.

## Design decisions

- **Shared data: yes, shared script: no.** All five targets consume the same `spec.json` and the
  same resolver algorithm; only the template shell glue differs. `pwsh` and `powershell` share the
  `imc.ps1` template verbatim. Bash and zsh share the same data block names (different `declare` vs
  `typeset` declaration), while fish needs its own list/`__imc_data` form.
- **AI-PROMPT-Template: not shipped.** Completions are deterministic from `spec.json`; there is no
  LLM-generated completion prompt. AI help/discovery stays on `imc help`/`imc ai` and the local
  wiki; the hardcoded completion spec stays tied to the help text through
  `tests/test_autocomplete.mjs` (spec flags/commands/targets/shells must appear in `imc -h`) and
  the help golden.
- **`setup all` never edits shell config** — like `wiki`/`nxm-handler`, it only reports the install
  hint; a direct `imc setup autocomplete` is the explicit opt-in.

## Completion tests
`tests/test_autocomplete.mjs` (200 checks): spec validation, resolver cases (root, repack fallback,
subcontexts, positional args, value-flag enums, optional value flags, prefix filter; `config`
operands `set`/`reset` + `config set`/`config reset` subcontexts hiding display-only flags),
rendered scripts (marker replaced, data names consistent, config data injected, PowerShell
one-element nesting), target/shell helpers, win32/unix/XDG install paths, profile block/upsert
idempotency + CRLF + broken marker, `runSetupAutocomplete` in-memory IO (`--show`, default shell,
bash idempotent, rc preserved, fish drop-in, `all` per OS, unsupported `powershell`, write
failures, `setup all` info-only), spec↔`imc -h` sync, and CLI `--show`/refusal behavior. `test_setup_steps.mjs`
pins the `setup all` order; `test_mcp_server.mjs` covers MCP `shell`/`show`;
`probe_command_help.mjs` and the golden pin the help text. See [testing](imc-testing.md).
