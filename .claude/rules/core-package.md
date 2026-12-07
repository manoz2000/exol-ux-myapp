# @wayvo-ai/core: the vendored package and its source

Read before looking up how a core API works, or before upgrading core.

`@wayvo-ai/core` is installed from the tarball committed in `vendor/` (`package.json` names the file), so
installs, CI and the Docker build need no registry token. The tarball ships core's TypeScript source next to
the compiled output:

- `node_modules/@wayvo-ai/core/src/`: how something works, at the exact version this app runs. The public
  entry points are `src/wayvo-exports/core/<barrel>/` (`ui/*`, `client`, `server`, `common`, `auth`, `hooks`,
  `ds`, …); follow their re-exports into `src/lib/` and `src/components/`. `@/components/ui/*` maps to
  `src/components/ui/*`. Core's migrations are in `node_modules/@wayvo-ai/core/migrations/`.
- `node_modules/@wayvo-ai/core/dist/`: what the app imports at run time; its `.d.ts` files decide whether a
  name is exported.
- Core's own `AGENTS.md`, `CHANGELOG.md` and `docs/` are not in the tarball. They are in core's repository
  (`wayvo-ai/core`), which not everyone working on this app can read.

Upgrading: `pnpm core:vendor <version>` downloads that version from GitHub Packages into `vendor/`, removes the
previous tarball and updates `package.json` and the lockfile; commit all three together. Only the person
upgrading needs a `read:packages` token in their user-level `~/.npmrc`. Never `pnpm add @wayvo-ai/core@<version>`:
it points the app back at the registry and breaks the token-less Docker build. Core's `pnpm sync` (from 2.18.8's
`main`) upgrades this app the same way: it runs `pnpm core:vendor <version>` here, and commits nothing.

Never edit anything under `node_modules/`. A core change is made in core's repository, published there, and
picked up here with `pnpm core:vendor`.
