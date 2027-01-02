---
type: entity
area: terminology
updated: 2027-01-02
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02, 2027-01-01-user-handler-modpak-rework]
as-of: 0.3.248
---

# Terminology — modbundle / modpack / mergepack

Names are load-bearing: use them exactly, and ask the user when a case seems to fall between them.
The distinction is **internal/development vocabulary**; user-facing text may stay looser.

| term | meaning | notes |
| --- | --- | --- |
| **modbundle** | ANY archive containing multiple mods — the extraction-time container | marker `.modbundle.json` (never `.modpack.json`); code/logs use `...ModBundle...` / "Mod bundle ..." |
| **merged mod** | a SINGLE mod merged against the game data | the per-file merge result |
| **modpack** | INTERNAL/DEV: several mods COMBINED, before the game-data merge | EXTERNALLY, users/readmes may call both the combined and the game-merged form a "modpack" — do not force the distinction |
| **mergepack** | INTERNAL/DEV ONLY: a modpack AFTER it was merged against the game data | what the multi-mod pack flow produces (`IMC_Merged_Mod_P.pak`); artifact names stay unchanged |
| **`.MODPACKZ`** | the only modpack **container**, **7z**-shaped, written by `imc pack` (mixed/minimal/none) by default; `--container` can pick any of `.EXMODZ`/`.zip`/`.patch.zip`/`.bundle.zip`/`.MODPACKZ`/`.patch.7z`/`.7z`; legacy zip `.MODPACKZ` files still read (unpacked as zip) by magic sniffing and repack + deploy like 7z on a modpack trigger | payload + `.modpack.json` recipe (`mixed`: `_imc/` rebuild sources); never a `.pak`, never deployed directly; a modpack-triggered handler download repacks + deploys it; [pack command](imc-pack-command.md) |
| **`.MODPAK7z` / `.MODPAKZ`** | small handler-deployable archives written by `imc deploy --preset pak7z` (7z) / `pakz` (zip): `.pak`(s) + `ue4ss/` components + readme at the archive root | input-only for pack/unpack (not `imc pack --container` tokens); ignore `--with-path`; [deploy](imc-deploy.md#deploy-presets-03248) |

The marker filename is part of the contract: a modbundle writes `.modbundle.json`, and discovery
treats it as the source of truth for the root/child split. See
[pack flow](imc-pack-flow.md#modbundles-and-embedded-archives-v0164) for the extraction rules.
`.MODPACKZ` is not a modbundle marker: it is one mod (or one merge) serialized as a container, and
`imc unpack`/`imc mods extract`/repack read it like `.EXMODZ`/`.zip`.

## Config-Locations

**Config-Locations** are the directories where a `config.json` store may live:

1. `<appDir>` — next to the app (the default when nothing else exists).
2. `~/.config/<package.json name>` — the home fallback.
3. the per-user data dir — `%LOCALAPPDATA%\<name>` on Windows,
   `~/Library/Application Support/<name>` on macOS, `$XDG_DATA_HOME/<name>` (or
   `~/.local/share/<name>`) elsewhere.

The base is selected once at bootstrap by `permissibleBaseIn()`:

- `config.permissible_path_overwrite` = `"appdir"` | `"home"` | `"sysappdata"` pins it (the
  store's own value overrides the package.json default; the `--config` overlay is never consulted);
- otherwise an **existing** `config.json` wins in the order home → per-user data dir → app dir;
- otherwise the first **writable** location in the order app dir → home → per-user data dir.

`permissiblePath(rel)` resolves any companion path (and the app-temp fallback) against that one
selected base. A store in a non-appdir base is created as a thin `{}` on first start.

The `--config <file>` overlay is read-only and is **not** a Config-Location; it is deep-merged last
and never persisted.

Companion files that belong with configuration — notably `prompts.json` and `registry.json` — are
looked up in every Config-Location. `prompts.json` files merge over the packaged copy
(`app/prompts.json`); the packaged copy is the last-resort default. `registry.json` is read from the
first location that has a real file.

## Sources

Binding decision: `wiki/sources/app-agents-md-2026-12-02.md` §"Terminology (modbundle / modpack /
mergepack)" (user decision, 2026-11-23). Config-Locations is the current name for the store
directories described there and in the config-store comments of `app/main.ts`; the third
(per-user data) tier and `permissible_path_overwrite` were added 2026-12-03.
