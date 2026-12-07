# Exol OMS import and server-action boundaries

Application changes use the existing `core-1.7.4` branch, starting at
`f5f460e03bde22d0cc46606f3e6a208ef060f28c`. The pre-existing core upgrade and action-pattern guidance are retained; the user then installed
core 1.7.9, which supplies the Command Center and chat feature exports. Shared core is a read-only reference. The migration follows the equivalent changes in other Wayvo apps without cherry-picking them.

## Scope and compatibility

- Root layout providers, shared hooks/components, feature pages, templates, compatibility shims,
  and browser prebundling use verified narrow package exports. Aliased and type-only bindings remain intact.
- Exol has no PageShell override: the old alias pointed directly to core. Core PageShell remains
  the same component. An AST guard also checks renamed PageShell imports and the absence of `ui-orig`.
- Local development maps all 33 used core entrypoints, including providers, hooks,
  Command Center, chat, boot, routes, layouts, and AI, into core `src` to share contexts. Production uses public package exports.
- Registry handlers already lacked `use server`; their logic, signatures, role declarations,
  transactions, rate limits, and return values remain unchanged. Regression coverage now includes
  locally imported implementations as well as `defineAction` placement.
- The login shim re-exports the original core actions through login/password-reset subpaths.
  The removed wrappers did nothing except await/return the delegated result with identical arguments.
  Exol's custom login screen, authenticated-source redirect, and `CLOUDIO_LOGIN_URL` redirect remain.
- Only the demo form RPC retains `use server`. Its internal helper retains the same IP-based,
  shared, fail-closed rate limit, token validation, sign-in metadata, error handling, and result.
  The helper and Next server configuration use `server-only`; the reusable token helper remains usable by Node scripts.

## Remaining core entrypoints

Core 1.7.9 supplies narrow Command Center page and registry exports through
`/ui/command-center` and `/ui/command-center/registry`, plus chat exports through `/ui/chat`.
The original broad exports and these entrypoints resolve to the same symbols. The two metrics
pages remain available only from the broad compatibility barrel: `MetricsIndexPage` and
`MetricDetailPage`. [`import-boundaries-exceptions.json`](../../../src/test/import-boundaries-exceptions.json)
records their exact runtime call sites; the AST regression test rejects additional broad imports.
No deep dist imports were introduced. Shared core was not changed in this task.

The secure sidebar now imports `ChatProvider` and `SidebarHistory` from `/ui/chat`, which no
longer reaches the Command Center page barrel through a broad UI import. Residual fanout is
measured below rather than inferred from the source layout.

## Equivalence checks

AST comparison against the original revision found zero non-import statement differences in
261 application files (excluding tests, declaration files, generated templates, and the two
intentional action-module edits). The moved demo result type, rate-limited helper, and form RPC
have identical AST declarations. Generated template changes only adjust import paths while
preserving aliases. The login shim changes only pure delegation into exact re-exports.

## Measurement protocol

Separate detached benchmark worktrees use their own frozen-lockfile dependency installations,
initially absent `.next` directories, and the same private environment snapshot. Original source
uses its original 1.7.4 tarball lock; the dependency-only control overlays the final package and
lockfile onto original source. The optimized build uses final source and the same final lock.
Dependencies use pnpm’s `--package-import-method=copy` because `set-version.js` writes
inside installed core; this prevents hardlinked store files from changing another checkout.
No Next cache is copied and the user's original `.next` is preserved.

All installs, required checks, commit hooks, and builds use the host's shared verification lock.
`measure-build.py` records aggregate action/worker counts, manifest bytes, Next trace timings,
macOS `time` peak process RSS, and separately sampled summed process-tree RSS. The latter may
count shared memory multiple times and is not macOS physical footprint. Logs remain private;
full manifests, action IDs, and encryption keys are never published.

All measured builds passed with Node v24.19.0, Next 16.3.5, pnpm 11.5.3, and Git 2.54.0.
The production command uses an 8 GiB V8 heap limit. Settings were unchanged:
`experimental.cpus: 2`, React Compiler enabled, server source maps enabled, standalone output,
and Turbopack filesystem caching enabled. `webpackBuildWorker` was unspecified. TypeScript
build errors are ignored by Next's config, so the separate passing `pnpm typecheck` is essential.

## Results

| Measurement | Original, core 1.7.4 | Dependency-only, core 1.7.9 | Final, core 1.7.9 |
|---|---:|---:|---:|
| Source revision | `f5f460e` | `f5f460e` | `3a4d620` |
| Node actions | 83 | 15 | 11 |
| Edge actions | 0 | 0 | 0 |
| Node action-worker mappings | 7,477 | 1,058 | 45 |
| Edge action-worker mappings | 0 | 0 | 0 |
| Maximum workers for one action | 105 | 105 | 18 |
| Manifest bytes | 1,159,943 | 163,991 | 9,805 |
| Turbopack trace (seconds) | 51.150 | 54.040 | 52.075 |
| Total Next trace (seconds) | 60.731 | 64.125 | 62.715 |
| `pnpm build` wall (seconds) | 65.127 | 68.586 | 66.617 |
| Peak process RSS, `time` (GiB) | 9.436 | 8.717 | 8.530 |
| Largest sampled process RSS (GiB) | 9.434 | 8.550 | 8.371 |
| Peak summed process-tree RSS (GiB) | 11.376 | 9.122 | 9.003 |

The original, dependency-only, and final builds each started without `.next`. The control and
final used an identical 1.7.9 lockfile (SHA-256
`b7a1194c63442cc22c425da2a0ba18a6aedd983ff72f6d1f729fdd18e8f1ceab`); only the
control's package and lockfile differed from original source. Their private `.env` snapshots
were byte-identical. `measurements.jsonl` records exact bytes, versions, worker settings,
dirty paths before each build, and all timings. It also retains the 1.7.8 dependency-only and
intermediate source measurements for the earlier release.

Core 1.7.9 alone reduced the original manifest from 1,159,943 to 163,991 bytes and mappings
from 7,477 to 1,058. Holding core 1.7.9 and the lockfile fixed, Exol's source changes then
reduced the manifest to 9,805 bytes and mappings to 45. Relative to the original, those final
metadata reductions are 99.15% and 99.40%. The intermediate 1.7.8 source revision
`c2bea76` still had 960 mappings and a 150,731-byte manifest because Command Center and chat
lacked narrow exports at that time.

Total Next trace time was 60.731 seconds original versus 62.715 seconds final; the final run
was 1.410 seconds faster than the dependency-only control but 1.984 seconds slower than the
original. Peak process RSS measured 9.436 GiB original, 8.717 GiB control, and 8.530 GiB
final. The process-tree sums were also lower in these runs. These are single builds in a shared
host environment: fresh `.next` directories rule out reuse of Next's build cache, but do not
control OS filesystem caches or host scheduling. The measurements establish the metadata
reduction; they do **not** establish a repeatable build-time or memory improvement.

### Remaining action reach

| Actions | Count | Worker mappings | Reach |
|---|---:|---:|---|
| `getSuggestions` | 1 | 18 | Command Center page group |
| `genColumns`, `getTableNames`, generator default | 3 | 9 | Generator plus two metric pages |
| Authentication and password actions | 6 | 17 | Login/SSO/forced-password pages; two also reach metric pages |
| `continueDemoLoginAction` | 1 | 1 | Demo form page |

The Command Center feature barrel still groups 18 pages around `getSuggestions`. The two
metric pages' required broad `/ui` imports bring code generation and some auth actions into
those routes. No action reaches all 105 page workers as it did in the dependency-only control.
Removing genuine browser actions would break their RPC contract; further reduction depends on
new core metric entrypoints or more focused Command Center page exports.

## Verification and cleanup

`pnpm format`, `pnpm typecheck`, `pnpm lint:all`, and the full `pnpm test --run` passed with
core 1.7.9: 104 tests across 12 files, including real Chromium tests. Coverage includes the
registry/action boundaries, the two exact broad-import exceptions, renamed PageShell imports,
custom login redirects, demo login rate limiting and sign-in, and inbound partner roles.
TypeScript resolved 712 overlapping broad/narrow core exports to the same declaration symbols;
all 33 locally used core entrypoints resolved to core source. Commit hooks and all measured
production builds passed. Generated `src/lib/app-info.js` timestamps were excluded from commits.
All five temporary benchmark worktrees were removed after preserving the aggregate results.
