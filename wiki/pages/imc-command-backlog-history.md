---
type: archive
area: commands
updated: 2026-12-02
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.1.109
---

# Command ergonomics history — v0.1.109

The shipped half of the [completed command-output record](imc-command-backlog.md) (moved from
`app/TODO_COMMAND_OPTIMIZATION.md` on 2026-12-02). What actually landed is in the 0.1.109 changelog
entry; this page keeps the workarounds that were retired and the order the work shipped in.

## Former workarounds (resolved in v0.1.109)

- Pack/merge now emits `{ok, pak, deployed, …}`; scripts no longer derive the output path from
  `config --json` plus the exit code.
- `config --json` now includes resolved absolute `paths`; helpers no longer re-implement the
  relative-path ladder.

> [!warning] Superseded (0.1.115)
> The `paths` block was replaced by top-level `gameMods` and `permissiblePath`; the other
> directories are relative config values again. See
> [config store](imc-config-store.md#imc-config).
- `mods download <names>` / `mods extract <names>` / `mods update <names>` stream NDJSON with all
  human lines on stderr.
- `imc status` provides the repack/deploy verdict instead of hand-comparing mtimes.

## Priority order (as shipped in v0.1.109)

1. **Universal `--json` + refuse instead of ignore** — `week`, pack/merge, `mods extract <names>`,
   `unpack`, `mods update <names>`, setup.
2. **Stream the multi-item commands** (T2) — NDJSON for download/extract/update; single documents
   kept where probes pin them.
3. **Error-safe streaming** (T3) — stderr-only errors, no stdout corruption.
4. **`imc config --json` resolved paths** — `appTemp`, `downloads`, `extracted`, `repacked`,
   `gameMods`.
5. **`imc status --json`** — first-class "needs repack / needs deploy".
6. **TTY progress line** (T4) — stderr-only, opt-out, no effect on JSON.
7. **`setup --json`** (T5) — per-step document for every target.
