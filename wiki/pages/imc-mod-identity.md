---
type: entity
area: identity
updated: 2026-12-15
sources: [app-agents-md-2026-12-02, app-changelog-2026-12-02]
as-of: 0.2.189
---

# Generated mod identity: `type`, `id` and display URLs

The identity a build writes into its `.EXMOD` header and `mod.info` is generated, not copied. Since
0.2.170 two header fields are deliberate: an effective-mode `type` and an owner-qualified `id`; since
0.2.172 the spec `version` also carries a generated build counter and a `changed` log; since 0.2.189
the optional source display links `imageURL`/`readmeURL` ride into generated specs. All change the
bytes a previous version wrote, so a consumer must read them as defined here.

## `type`

`type` is written **immediately after `version`**, so the header starts `name`, `author`, `version`,
`type`, then the rest (`week`, `fileName`, `id`, …).

- Values: `none`, `minimal`, `exmod`, `mixed`, `patch` (the effective merged mode, never the flag
  spelling; `--recoverable false` writes `none`, auto writes its resolved choice).
- Written by: every repack's merged `<base>.EXMOD` (all modes, including `none`) and the
  `imc pack --type patch` info-only `<name>.EXMOD`.
- Not written by: the `imc pack --type exmod` spec, any `imc convert` spec, or `mod.info`.

Why: a merged spec can describe different recovery shapes; the header now names which one it is
without inspecting the package. `patch` info specs get the same field because they are the same
kind of generated document.

Code: `buildExmodDocument(identity, plans, type?)` in `app/commands/convert__core.ts` (opt-in third
argument), `packInfoSpec(identity, type?)` in `app/asset/pack_container.ts` (the patch branch passes
`'patch'`), and the merged-spec writer in `app/app/main.ts` (passes `packMode`).

## `id` and the owner ladder

`id` is written as `<owner>/<name>` into the merged repack spec, `mod.info`, a pack `.EXMOD` and a
convert `.EXMOD` (and its `mod.info`). The name is derived per output (source `id`/`fileName` for a
single mod; the output base for a merge).

`--id <value>` overrides it on **repack, `imc pack` and `imc convert` only** (refused exit `1`
elsewhere):

| value | effect |
| --- | --- |
| `owner/name` | both parts set verbatim |
| `owner/` | owner replaced, name stays derived |
| bare `name` | name replaced, owner from the ladder |

Owner precedence: explicit `--id` owner → env `IMC_MOD_ID_OWNER` → config `mod_id_owner` (shipped
default `null`) → OS user → `imc-convert`. An id that already contains `/` is preserved verbatim (never
double-prefixed) unless `--id` replaces a part; a bare source id gains `<owner>/`.

Why: a bare id (for example `Week100`) collides across authors; the qualifier makes `mod.info.id`
unique while still letting an author who already ships `owner/name` keep it.

Code: `parseModIdFlag()`, `resolveModIdOwner()`, `qualifyModId()`, `buildPackIdentity(..., idFlag)` in
`app/commands/pack.ts` and `convertIdentityFor(..., idFlag)` in `app/commands/convert.ts`; the config
key is declared in `app/package.json` and preserved on config discovery (`mod_id_owner` is user-owned,
never rewritten).

## Version build counter and `changed` (0.2.172)

The spec `version` keeps its numeric SemVer core and gains a `+<n>` build counter (`2.2` ->
`2.2+1`, `2.2+1` -> `2.2+2`, `2.2+exp` -> `2.2+exp.1`). The counter continues from the spec the
previous build left in the same output folder (convert: `--out`; pack: `repack_build/<build>`), so the
output folder is the history — there is no global counter, and clearing temp restarts at `+1`.

- Bumped only when content changed: convert per source that produced a `converted` target; pack on
  every container build. A plain repack (`imc <mod> ...`) has no pack identity, so its bump is
  prompt-only (`pack.prompt` asks the AI to do it when it edits a spec).
- 1-4 numeric components; no 3-part normalization. `a.b.c-x` sorts below `a.b.c`; `a.b.c+z` sorts
  above it (deliberate SemVer divergence for local rebuilds).
- Non-numeric versions (`All`, `beta`, empty) are never bumped and get no `changed` entry.
- `changed` is written immediately after `type` (after `version` in a type-less spec), keyed by the
  bumped version:

  ```json
  "changed": { "2.2+2": { "date": "2026-12-13", "log": ["packed \"Alpha\" as exmod"] } }
  ```

- Not written to `mod.info`; `mod.info.version` mirrors the bumped spec version (convert patch
  format, pack `patch`).

Two consequences worth keeping in mind:

- **Identity timing (pack).** `buildPackIdentity()` runs **after** `--edit`, so `author`/`version`/
  `description` are read from the spec *as the prompt session left it*, and the bump/`changed` entry
  describe the edited build. Moving the block earlier would silently drop AI edits from the identity.
- ⚠️ **IMM tolerance of the extra `changed` key is unproven** (`[needs_testing]`). `type`/`id` set the
  precedent for tolerated extra header keys, but confirm in Immersive Mod Manager before relying on it.

### The bump rule

The **modification number** is the build metadata only when it is exactly one numeric identifier
(`2.2+4` -> 4; `2.2+exp` and `2.2+exp.4` carry none — the author's metadata). `srcN`/`prevN` are the
numeric builds of the source and of the previous output spec (0 when absent/non-numeric):

| source | previous output | result |
| --- | --- | --- |
| `2.2` | none | `2.2+1` |
| `2.2` | `2.2+1` | `2.2+2` |
| `2.2+4` | `2.2+6` | `2.2+7` (max of the two, +1) |
| `2.3` | `2.2+6` | `2.3+1` (base changed -> reset) |
| `1.0.0-beta` | `1.0.0-beta+2` | `1.0.0-beta+3` |
| `1.0.0+exp` | — | `1.0.0+exp.1` (non-numeric build keeps the author's metadata) |

`sameBase` = numeric core numerically equal (missing parts = 0) **and** prerelease equal (build
ignored); the continuation only applies while that holds.

### The `changed` map

`Record<string, { date: string; log: string[] }>`, merged **source spec -> previous output -> the new
entry last** (a later duplicate key wins, so a re-run's log replaces the same version), one entry per
build, date UTC `YYYY-MM-DD`. Malformed entries are dropped, never thrown on: only `{date: string,
log: string[]}` survives. Generated `log` wording (pinned by tests):

| build | line |
| --- | --- |
| convert, table | `"<rel>: +<added> rows, ~<altered> rows, -<removed> rows, <fields> fields"` (zero parts omitted; `"<rel>: converted"` when all zero) |
| convert, asset | `"<rel>: <changedProperties> properties, +<addedProperties> added, +<addedComponents> components"` (zero parts omitted; `"<rel>: patched"`) |
| pack, single mod | `"packed \"<name>\" as <type>"` |
| pack, merged | `"packed <n> mods as <type>: A, B, C"` (rank order) |

Code: `app/mods/mod_version.ts` (pure parse/compare/bump/glob + `mergeChangedLog()`), `splitVersionPatch()` in
`app/app/main.ts` (the `+<n>` marker reader), and `mergeChangedLog()` (source -> previous output ->
new entry, later wins).

## Source display URLs (0.2.189)

`imageURL` and `readmeURL` are optional display header fields (raw icon/readme URLs) carried from the
**single source spec** into the generated `.EXMOD` headers:

- Written **immediately after `description` and before `Level2`**, only when the value is non-empty:
  `... "description": "...", "imageURL": "...", "readmeURL": "...", "Level2": "True", "Rows": [...]`.
- Written by: the `imc pack` info-only (`patch`) and delta (`exmod`) specs (`packInfoSpec()`,
  `planExmodDeltas()`) and every `imc convert` spec (`buildExmodDocument()`).
- Absent/empty values emit **no key at all**, so a spec without them stays byte-identical to before.
- Merged identities (2+ mods) never carry them: `buildPackIdentity()` reads the URLs from the single
  source spec only; the merged repack spec keeps its existing empty-string placeholders.
- Sources: `ConvertModIdentity.imageURL/readmeURL` + `buildExmodDocument()` in
  `app/commands/convert__core.ts`; `PackIdentity` + `packInfoSpec()` + `planExmodDeltas()` in
  `app/asset/pack_container.ts`; `PackSpecView`/`buildPackIdentity()` in `app/commands/pack.ts`;
  `convertIdentityFor()` in `app/commands/convert.ts`.

## Related

- [pack command](imc-pack-command.md#--id-type-and-the-owner-ladder) - where the pack side applies.
- [convert](imc-convert.md) - convert stays type-less and gains `--id`.
- [contracts](imc-contracts.md#merge-and-pack) - the binding rows for both fields.
