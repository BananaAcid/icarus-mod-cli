---
type: synthesis
area: repos
updated: 2026-12-19
sources: [app-changelog-2026-12-02, app-agents-md-2026-12-02, 2026-12-04-todo-download-nxm-nexus]
as-of: 0.2.210
---

# Mod source survey — NexusMods only (2026-12-03)

**Decision:** ship **only NexusMods** as an external mod source. It is the `nmr` registry /
parser, titled **"NexusMods Registry"**, implemented in 0.1.120 (see
[repos and mergeoptions](imc-repos-and-mergeoptions.md#nexusmods-registry-nmr)). Every other
catalogue below was evaluated and is **not planned**: either ICARUS is absent there, or the source
is deliberately parked rather than adding another parser surface.

| source | ICARUS content? | status / why |
| --- | --- | --- |
| **NexusMods** (domain `icarus`) | yes — live catalogue | **shipped** as `nmr`; anonymous discovery, API key required for every download |
| Project Daedalus Firestore `mods` | 552 docs, already `ModEntry`-shaped | parked: one request for the whole catalogue would be cheaper than walking 51 repos, but its document ids are unstable and the project owner controls the shape; the `rj` repo walk stays the source |
| GitHub Releases / committed files (`ghr`/`ghc`) | many authors | parked: `mij` already covers repos that publish `modinfo.json`; release-only repos would need a new parser |
| CurseForge | **no ICARUS game entry** | N/A — no game id to query |
| Steam Workshop | **ICARUS has no Workshop** | N/A — the developer states no official mod support; Workshop was called not economically viable |
| Thunderstore | no `icarus` community | N/A — BepInEx/Unity games only |
| mod.io | no `icarus` game | N/A — game must be registered and the API needs a key |
| ModDB | 1 mod (FreeBuild, 2023) | ignore — no public API |
| Modrinth | Minecraft/JVM only | N/A |
| Nexus **Collections** | 2 ICARUS collections | later — a mod-list import, not a source |

## Constraints that stay binding

- **Discovery is anonymous** over GraphQL v2 (`POST https://api.nexusmods.com/v2/graphql`);
  `game`, `mods`, `mod`, `modFiles` all answer without an `apikey`, so search/listing/metadata stay
  keyless. The v1 REST read routes still return `401`, so v1 is used **only** for `download_link`.
  Both Nexus endpoints send `Application-Name: icarus-mod-cli` + `Application-Version: <current
  release>` (Nexus API docs).
- **Every download needs an API key** (`download_link`), even a full `nxm://` link: the pair only
  authorizes the free-account download on top of the `apikey` header. Precedence: env
  `IMC_NEXUSMODS_APIKEY` > config `nexusmods_apikey` > legacy env `IMC_NEXUS_API_KEY` >
  `<app dir>/credentials.json`; free key from `https://www.nexusmods.com/settings/api-keys`.
  Without a key the resolver stops before any request and prints the free-key URL plus the mod page
  and manual / "Mod manager download" instructions (the manual line names `downloads_dir`, where
  the browser archive belongs). A free account without a pair gets `403` from `download_link`
  (premium gate), so the free path is the mod page plus the manual / full-link route.
- **Quota is shared and must be budgeted:** 2,500 requests / 24 h, then 100/hour. File and
  description resolution are lazy (only at download/`--readme`) and cached separately, never during
  a listing.
- **ToS:** the key is personal and never embedded or redistributed; link to the mod page, do not
  rehost files.
- **Adult-content rows are included and flagged** (`nexusAdultContent`); callers filter if they want.
- P2 is split: the `nxm://` **intake** shipped in 0.1.125 (`mods download` accepts the official link,
  its key pair is treated as a credential and never stored; rules in
  [Nexus link operands](imc-nexus-links.md)); the opt-in per-user `nxm://` handler shipped in
  0.2.208 (`imc setup nxm-handler`, never run by `setup all`). 0.2.209 fixed the live path: a full
  `nxm://` link with the API key downloaded successfully (opaque CDN UUID 7z), and the downloader now
  saves a meaningful filename with the canonical extension (offline-tested; live CDN headers not yet
  captured). `imc setup nxm-handler ["<token>"]` can also store the API key (never backed up) and
  snapshot/restore a pre-existing handler registration.

## Related

- Implementation and parser details: [repos and mergeoptions](imc-repos-and-mergeoptions.md#nexusmods-registry-nmr).
- Registry/type split: [repos and mergeoptions](imc-repos-and-mergeoptions.md#parsers-repoparsers).
- `registry:` filtering: [search and selectors](imc-search-selectors.md#filter-model).
