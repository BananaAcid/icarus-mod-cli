# Index

**Start here.** About to change behaviour? Read [contracts](pages/imc-contracts.md) first — it names
the one home page for every binding rule. Otherwise open the page for your area below. This file is a
**router**, not a summary: every page is either listed here or linked from a listed page.

Published wiki for `imc` — internal working notes (raw sources, codemap, changelog archive, agent
instructions and process preferences) are intentionally not part of this folder.

## I want to…

| I want to… | read |
| --- | --- |
| know what must not break | [contracts](pages/imc-contracts.md) → the home page it names |
| change a command, help text or dispatch | [overview](pages/imc-overview.md) → [module layout](pages/imc-module-layout.md) |
| add a command module, move code out of `main.ts`, or single-source a helper | [module layout](pages/imc-module-layout.md) |
| look up a flag, default or JSON shape / script a weekly loop | [overview](pages/imc-overview.md) → [json layout](pages/imc-json-layout.md) → `app/COMMANDS.README.md` / `app/AUTOMATION.README.md` |
| change merge or pack safety | [merge rules](pages/imc-merge-rules.md) → [contracts](pages/imc-contracts.md) |
| touch config, caches or game data | [config store](pages/imc-config-store.md) / [data cache](pages/imc-data-cache.md) |
| add a repo source, parser or merge option | [repos and mergeoptions](pages/imc-repos-and-mergeoptions.md) |
| add or fix a selector / id / filter | [search and selectors](pages/imc-search-selectors.md) → [mod resolution](pages/imc-mod-resolution.md) |
| download from a pasted Nexus link or CDN URL | [Nexus link operands](pages/imc-nexus-links.md) → [URL operands](pages/imc-search-selectors.md#url-operands-explicit-https-only) |
| download/update a free-account NexusMods file through a visible browser (`-n`) or pick a Nexus file/type (`@file:`/`@type:`) | [NexusMods browser-assisted downloads](pages/imc-nexus-browser-update.md) |
| pin a mod so an update cannot replace it | [pinning mods](pages/imc-mod-pins.md) |
| register `imc://` links / opt-in register `nxm://` "Mod manager download" links / deploy a downloaded modpack / take a page's `imc://https://…` button | [imc:// handler](pages/imc-url-handler.md) |
| get shell completions / change completion data or templates | [shell completions](pages/imc-autocomplete.md) → `app/autocomplete/spec.json` |
| change the pack flow or extraction | [pack flow](pages/imc-pack-flow.md) → [scripts and CF](pages/imc-scripts-and-cf.md) |
| build a container instead of a `.pak` (`imc pack`, `.EXMODZ`/`.MODPACKZ`) | [pack command](pages/imc-pack-command.md) → [pack flow](pages/imc-pack-flow.md) |
| change archive extraction/creation backends (native 7-Zip / 7z wasm, `Bun.Archive`, native ladder) | [archive backend](pages/imc-archive-backend.md) → [research](pages/imc-archive-backend-research.md) |
| set or understand the generated `type`, `id`, `version` or `changed` in an EXMOD/`mod.info` | [generated mod identity](pages/imc-mod-identity.md) |
| rebuild a merged pack / read its recipe or ledger | [repackability](pages/imc-repackability.md) → [pack flow modes](pages/imc-pack-flow.md#merged-output-modes-01159) |
| upload/copy built mods without repacking | [deploy](pages/imc-deploy.md) |
| convert a whole-file mod to `.patch`/`.EXMOD` | [convert](pages/imc-convert.md) → [tables](pages/imc-convert-tables.md) → [assets](pages/imc-convert-assets.md) → [scripts and CF](pages/imc-scripts-and-cf.md) |
| stop an old dump from deleting newer game rows (`--diff`) | [convert diff policy](pages/imc-convert.md#base-trust-and-the-diff-policy---diff) → [table removals](pages/imc-convert-tables.md#removals-and-missing-fields) |
| judge why convert has no `--base` / how depots are stored | [convert hardening](pages/imc-convert-hardening.md) → [convert base ladder](pages/imc-convert.md#base-ladder) |
| author/debug a cooked-asset `Actor` patch or cook a Blueprint mod | [uasset authoring](pages/uasset-authoring-and-patching.md) → [scripts and CF](pages/imc-scripts-and-cf.md#crystalferrai-patch-channel-cfp) |
| work on HTTP, self-update or weeks | [http and update](pages/imc-http-and-update.md) / [week and steamcmd](pages/imc-week-and-steamcmd.md) |
| run or write a test | [testing](pages/imc-testing.md) → [build and versioning](pages/imc-build-and-versioning.md) |
| cut a release / bump the version | [build and versioning](pages/imc-build-and-versioning.md) |
| ask imc for AI help / generate a help prompt | [AI help session](pages/imc-help-session.md) → [internals](pages/imc-help-session-internals.md) → `app/COMMANDS.README.md` |
| run portably or fully offline (USB, network share, Ollama) | [portable and offline use](pages/portable-offline-use.md) |
| expose imc to an agent / change `imc start mcp` | [MCP server](pages/imc-mcp-server.md) |
| name a bundle/pack correctly, or place a config file | [terminology](pages/imc-terminology.md) |
| plan UE4SS, Palworld or other UE games | [UE4SS support](pages/imc-ue4ss-support.md) |
| pack/bundle/extract/repack/deploy UE4SS mod components | [UE4SS assets](pages/imc-ue4ss-assets.md) → [pack command](pages/imc-pack-command.md) / [deploy](pages/imc-deploy.md) |
| plan for the UE5 engine change / pick an asset backend | [UE5 asset backend](pages/imc-ue5-asset-backend.md) → [engine research](pages/imc-engine-compat-research.md) → [pack flow](pages/imc-pack-flow.md#engine-and-pak-gate-01136) |
| judge a repak/IoStore/pak-version change or a UE5 launch risk | [pak-tool readiness](pages/imc-pak-tool-readiness.md) |

## Entities — the `imc` project

| Page | Summary |
| --- | --- |
| [imc-contracts](pages/imc-contracts.md) | Rule registry: every binding rule → its one home page → the version it became binding. |
| [imc-overview](pages/imc-overview.md) | What `imc` is: shape, runtime rules, command surface, config ladder, links. |
| [imc-command-backlog](pages/imc-command-backlog.md) | Completed output/JSON/automation design record: what shipped, T1-T5 decisions, JSON coverage (T5 setup `--json` shape superseded by 0.2.212 NDJSON streaming, then all `--json` surfaces by the general layout in 0.2.217-0.2.219 [json layout](pages/imc-json-layout.md)). |
| [imc-json-layout](pages/imc-json-layout.md) | General `--json` layout (binding, implemented 0.2.219 for every command; 0.2.222 adds object pack/repack rows, setup `details[]`, summary `total`, streamed `update all`): streamed commands print one valid JSON document with the domain list (`mods`/`deployed`/`targets`/`steps`) streamed as rows, `,` delimiter lines, optional extras, top-level `ok`/`error`, and `summary` on its own line followed by the compact summary object; summary-only single-doc commands nest totals under `summary`; unchanged info surfaces and ISO timestamps. |
| [imc-module-layout](pages/imc-module-layout.md) | One file per command surface: the `commands/` + domain-folder layout, the no-`main.ts`-import rule and its two host-context shapes, verbatim moves, single-sourced helpers + the rejected dedupes, the source-text test retarget rule, open items (`FLAG_SCOPES`, P2). |
| [imc-build-and-versioning](pages/imc-build-and-versioning.md) | `x.x.<build>` version scheme, released builds, single-binary build, gates, file discipline. |
| [imc-config-store](pages/imc-config-store.md) | Three-layer config ladder, package-derived defaults (single source in `package.json` `config`), sparse writes, discovery preservation, `nxm_forward_timeout`, cache invariants, pooling, `game_data_path`. |
| [imc-week-and-steamcmd](pages/imc-week-and-steamcmd.md) | Content-week math (`calcWeek*`), release cutover, the steamcmd check module, `game updates`. |
| [imc-data-cache](pages/imc-data-cache.md) | `use_data_directly` on-demand game data, `imc data`, `imc week`. |
| [imc-mod-resolution](pages/imc-mod-resolution.md) | Resolver tiers, extracted-first pack gather, filename sanitizer, `mods update`/`meta`, listings. |
| [imc-search-selectors](pages/imc-search-selectors.md) | `-f` filter grammar, ids, the fixed operand resolution order, URL operands, `--files`, inline `--image`/`-i` previews. |
| [imc-mod-pins](pages/imc-mod-pins.md) | Persistent `mods pin`/`unpin` store and `@release`/`@asset` download pins: where honoured, resolution rules, edge cases. |
| [imc-merge-rules](pages/imc-merge-rules.md) | The five safety rules, F1–F10, EXMOD dependency ordering (D1–D3), payload conflict handling, IMM parity findings. |
| [imc-scripts-and-cf](pages/imc-scripts-and-cf.md) | laanp `*_Script.txt` (F-06) and the CrystalFerrai `cfp` patch/actor channel. |
| [imc-convert](pages/imc-convert.md) | `imc convert`: whole-file mod → `.patch`/`.EXMOD`/`auto` (default, all-or-nothing: pure EXMOD or the whole CF fallback), the base ladder (installed-build default, `--depot`/`--week`), `--diff auto|forward|2way` (proof → removals, else author intent), buckets/exit codes, diff-aware `--verify`, the post-output `--edit` review, the flat D8 folder (`mod.info` + `*.patch` + info-only EXMOD), EXMOD spec filter, scope, non-goals, history. |
| [imc-convert-tables](pages/imc-convert-tables.md) | `imc convert` table targets: row/field identity, add/alter (leaf ops in `forward`), removal/kept-row policy by `--diff`, EXMOD limits, the all-or-nothing `--format auto`. |
| [imc-convert-assets](pages/imc-convert-assets.md) | `imc convert` asset targets: `uw_asset_json`, complete-or-refuse `Actor` diff, SCS injection, self-check. |
| [uasset-authoring-and-patching](pages/uasset-authoring-and-patching.md) | Upstream cook workflow and UAssetAPI Actor/AssetCopy mechanics; how `imc` maps the patch types; the Node/TS options the embedded backend superseded. |
| [imc-repos-and-mergeoptions](pages/imc-repos-and-mergeoptions.md) | Registries (incl. NexusMods `nmr`), `config.registries`, repo parsers, `mir` documents, IMM Merge Options. |
| [imc-mod-source-survey](pages/imc-mod-source-survey.md) | Why NexusMods is the only shipped external source; evaluated/not-planned catalogues; key/quota/ToS constraints. |
| [imc-nexus-links](pages/imc-nexus-links.md) | `nexus://` marker vs official `nxm://` link: grammar, API-key requirement, free-account path, download filename/extension fix, credential redaction, error matrix, opt-in `setup nxm-handler` token/handler-restore pointer. |
| [imc-nexus-browser-update](pages/imc-nexus-browser-update.md) | `--nexusmods-allow-open`/`-n` scope and needs-flag error, headed CDP/BiDi browser flow and capture layers, dedicated profile/teardown/platform, `nexusmods_browser`, `@file:`/`@type:` selector rules, sidecar memory, JSON notices, errors, tests. |
| [imc-nexus-browser-update-record](pages/imc-nexus-browser-update-record.md) | Companion design record for NexusMods browser-assisted downloads: divergences from the retired plan, open real-account acceptance items, test/probe coverage, sources. |
| [imc-url-handler](pages/imc-url-handler.md) | `imc setup imc-handler` (in `setup all`) and opt-in `nxm-handler` (never in `setup all`, optional `["<token>"]` saved to config, previous-handler snapshot/restore): per-user scheme registration, URI grammar (mod name or one http(s) URL operand), platform matrix, the press-any-key console hold (forwarded-only non-Icarus `nxm://` windows show only one line and auto-close via the `nxm_forward_timeout` countdown, 0.2.226), the blank-line + green/red handler result line (0.2.211), merged-pack deploy prompt; non-Icarus `nxm://` forwarding to the previous handler cached by `setup nxm-handler` (0.2.220); Vortex previous-handler toggle so Vortex does not overwrite the imc handler on start (0.2.221). |
| [imc-autocomplete](pages/imc-autocomplete.md) | Shell completions for bash/zsh/fish/pwsh/powershell (0.2.238): ONE shared `app/autocomplete/spec.json` rendered into embedded text templates (`with { type: 'text' }`, pwsh+powershell share `imc.ps1`), resolver grammar (root, subcontexts, unknown-first-positional `repack` fallback, value-flag enums, flags, positional depth), per-shell renderers, per-user install paths + idempotent managed profile block / fish drop-in, `imc setup autocomplete [<shell>|all] [--show] [--json]` (info-only in `setup all`, `--show` rules, refusals, MCP `shell`/`show`), AOT asset verification, and the decisions (shared data yes; AI prompt template no). |
| [imc-ue4ss-support](pages/imc-ue4ss-support.md) | `imc setup ue4ss [latest\|<version>] [--pin\|--unpin] [--force] [--uninstall]`: dynamic GitHub release catalog with built-in verified 4.0.0 fallback, v4 layout (`<Win64>/dwmapi.dll` + `<Win64>/ue4ss/`), pin store `ue4ss_core_version`, status/install/`--pin`/`--unpin`/`--force`/`--uninstall` safety, exit codes, `setup all` hook, legacy flat layout reported only; historical 2026-12-03 research decisions (superseded parts marked). |
| [imc-ue4ss-assets](pages/imc-ue4ss-assets.md) | UE4SS components across `imc pack` (canonical `ue4ss/Mods/<Name>/`; 0.2.231 root-as-component: a folder/archive root directly containing `Scripts/*.lua`/`dlls/*.dll` is itself a component, zero payload, no `.EXMOD` synthesis), `--type bundle`/`.bundle.zip` + `.bundle.json` (contiguous numbering, copy-as-is `.pak`, pure-UE4SS not a merge contributor), shared loader filter + extraction drop, no-merge `mods extract` normalization, repack side carry + bundle attribution, the readme ⚠️ UE4SS notice, `--with-ue4ss` verified core inclusion, and `imc deploy` (component copy, root folder/archive stem naming, local mirror prune protecting `config.lua`, core auto-install/`ModsFolderPath`, skipped inner archives, `--with-path` layout matrix, remote core upload/reminder). |
| [imc-ue5-asset-backend](pages/imc-ue5-asset-backend.md) | UE5 engine-change readiness: candidate backends, the verified .NET 10 wasi-wasm result, the implemented `ref/uasset-wasm2` UAssetAPI backend and its operation parity, the embedded jco bundle (0.1.142, no sidecar), the 0.1.143 `app/ue4`/`app/ue5` split with the `--ue5` build switch (UE5 bundle excluded from compiled binaries by default), the 0.1.137 `asset_backend` selector/`setup uassetapi` wiring (report-only since 0.1.145), the 0.1.138-0.1.139 per-build engine/pak fingerprint on `status`/`game updates`/`setup all`, blocker status, distribution shapes. |
| [imc-engine-compat-research](pages/imc-engine-compat-research.md) | Condensed record of the retired `TODOS_uasset_engine.md`: Week 261 trigger, measured UE4.27/V11 baseline, per-layer UE5 impact, re-cook strategies, detection/warning design, optimisation principles, phase status and open questions. |
| [imc-pak-tool-readiness](pages/imc-pak-tool-readiness.md) | repak/UnrealPak readiness: V11 ceiling, no V12/IoStore, the UE5.6+ loose-`_P.pak` discovery change, when a new download is needed, and the live checks at UE5 launch. |
| [imc-pack-flow](pages/imc-pack-flow.md) | Pack flow, naming, merged output modes (`--recoverable`), modbundles, UE4SS side carry + `--deploy` core auto-install, extraction (`ue4ss/Mods/<Name>/`), `--edit` pause and AI launch (`config.harnesses` detect, `IMC_HARNESS_CMD`, OpenCode CLI resolution). |
| [imc-pack-command](pages/imc-pack-command.md) | `imc pack`: container output without a `.pak` (types/extensions incl. `bundle`, `--preset` mod-manager pairs `jkimm`/`cfimm`/`slimm`/`imcmm` with field-wise flag overrides, per-type content matrix, delta regeneration, `--name`, `--with-data`, `--with-path`, `--with-ue4ss`, JSON, refusals, `ue4ss/Mods/<Name>/` components, readme notice) and `.MODPACKZ` as a ZIP-shaped archive. |
| [imc-mod-identity](pages/imc-mod-identity.md) | Generated `.EXMOD`/`mod.info` identity since 0.2.170: the effective-mode `type` field, the owner-qualified `id`, `--id` grammar/scope, the owner ladder and `mod_id_owner`. |
| [imc-repackability](pages/imc-repackability.md) | Design record of the retired repackability plan: IMM ground truth, the 0.1.155 root causes, decisions D1-D21, what P0-P3 shipped, and the 0.1.159 mode supersession. |
| [imc-convert-hardening](pages/imc-convert-hardening.md) | Design record of the 0.2.161-0.2.166 convert hardening: decisions D1-D26 (D22 superseded by `--diff`, D9 and half of D8 by the all-or-nothing `auto`, the asset clause of D25 by the payload carry), the depot store/`.depotinfo.json` shape, base-selection matrix, test IDs T1-T24, slices S1-S8 and the `--base` migration. |
| [imc-deploy](pages/imc-deploy.md) | `imc deploy`: upload/copy built `.pak`s and/or UE4SS components without repacking; resolution tiers, target transports (rclone first from PATH or cached `rclone_dir` set by `imc setup rclone now`, duck then curl fallback), component deploy + mirror prune + core auto-install/`ModsFolderPath`, skipped inner archives, `--with-ue4ss`, compression, `--with-path` (alias `--withpath`) compressed/uncompressed layout matrix, readme notice. |
| [imc-archive-backend](pages/imc-archive-backend.md) | Archive backend decision: `config.archive_backend` (`wasm` default / `native`), native 7-Zip first with embedded `zesven` 7z wasm fallback, `Bun.Archive` + `node:zlib.ZipFile` for ZIP-shaped containers, terminal password/CRC/corrupt errors vs fallback, backend/timing output contract (canonical labels `7z-binary`/`7z-inbuild`/`zip-inbuild`/`zip-native-<binary>`, `backend`/`durationMs`, `(backend <name>, <ms> ms)`), code map, tests, open decisions. |
| [imc-archive-backend-research](pages/imc-archive-backend-research.md) | Condensed retired `RESEARCH_7z_wasm.md`: verdict, streaming ABI, codec/AES/create/extract matrices, 1.44 GB low-RAM proof, `Bun.Archive` 2 GiB benchmarks, ZIP zstd caveats. |
| [imc-archive-backend-research-notes](pages/imc-archive-backend-research-notes.md) | Licence/crate table (zesven + linked crates), 14 caveats, open decisions, prototype/probes and the spent `TODOS_CURRENT_7zip.md` session record. |
| [imc-help-session](pages/imc-help-session.md) | `imc help`/`imc ai`: CLI-help distinction, flags, the optional question, `Icarus.log` diagnosis paths, session files, no-AI flow (detect commands, OpenCode resolution), `setup opencode [now] [--force] [--latest]` info (availability/local state/versions) vs pinned/latest internal install, local-first docs (five, incl. wiki), the `--prompts` catalog and the repack `--edit` debug handoff. |
| [imc-help-session-internals](pages/imc-help-session-internals.md) | Help-session prompt data / `--json` / `--prompts`, question + log resolver, implementation map, tests, D1–D22 decisions, open follow-ups. |
| [portable-offline-use](pages/portable-offline-use.md) | Self-contained install: appdir config, tools, downloads-only workflow, local/network registries, and OpenCode + Ollama offline. |
| [imc-mcp-server](pages/imc-mcp-server.md) | `imc start [mcp\|mcp-stdio]`: Streamable HTTP (default) + stdio transports, typed tool catalog + `imc_run`, resources, no-interactive rules. |
| [imc-http-and-update](pages/imc-http-and-update.md) | `net.ts` transport contract and `imc update` self-update. |
| [imc-testing](pages/imc-testing.md) | Gates, exit codes, automation contract (streamed `{"mods":[]}`/`{"steps":[]}` document layout + summary), output-stream convention (two-row pip/uv-style TTY download progress block), logging, environment pitfalls. |
| [imc-terminology](pages/imc-terminology.md) | Binding names: modbundle, merged mod, modpack, mergepack; Config-Locations. |
