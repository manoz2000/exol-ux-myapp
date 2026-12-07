# GitHub Packages Auth — Developer & CI Setup

Covers two audiences: **developers** (one-time local setup, see "Procedure") and
**CI/CD** (the `WAYVO_CORE_READ_TOKEN` secret, including the cross-org customer case,
see "CI / deploy" near the end).

> **For Cursor / an AI coding agent:** This file is an executable runbook. Read it
> in full, then perform **every step in "Procedure"** on the current developer's
> machine. The only thing you cannot do yourself is mint the GitHub token in the
> browser — pause at Step 1 and ask the developer to paste it, then continue.
> Never print, log, echo, or commit the token value. Stop and report if any
> verification step fails.

## Why this exists

This repo (and the other Wayvo repos) depend on the private package
`@wayvo-ai/core`, published to **GitHub Packages**. Installing it requires a
GitHub token with `read:packages`.

The repo's `.npmrc` only maps the scope to the registry — **it contains no token**:

```
@wayvo-ai:registry=https://npm.pkg.github.com
```

The token must live in **user-level** config, not the repo, because:

- **pnpm 10+ refuses to expand `${ENV_VAR}` auth tokens in a repo-controlled
  `.npmrc`** (security hardening — see the
  [pnpm blog, 2026-06-11](https://pnpm.io/blog/2026/06/11/env-variables-in-repository-npmrc)).
  A token written there is silently ignored, and `pnpm install` then fails to
  authenticate to GitHub Packages.
- Committing a literal token leaks it. (A classic PAT was previously hardcoded in
  this repo's `.npmrc` and had to be revoked — do not repeat that.)

Environment variables **are** still expanded in user-level config, and pnpm's own
`config set` writes to a dedicated auth file outside any repo. Either is fine; the
pnpm-native command below is the recommended path since pnpm is this project's
package manager.

---

## Procedure

> **Once per machine, not per repo.** This auth is written to user-level config
> (`~/Library/Preferences/pnpm/auth.ini` on macOS, `~/.config/pnpm/auth.ini` on
> Linux) and applies to **every** repo that pulls `@wayvo-ai/*` on that machine.
> Set it once; working on more repos needs no extra steps.
>
> GitHub Packages' npm registry accepts only a **classic** PAT or a **gh CLI**
> credential — fine-grained tokens are **not** supported (there is no `Packages`
> permission to grant on them).

### Step 1 — Authenticate to GitHub Packages (pick one)

#### Option A — GitHub CLI (recommended)

Per-user identity, nothing to create or rotate manually:

```bash
gh auth login                       # once per machine
gh auth refresh -s read:packages    # add package-read scope
pnpm config set "//npm.pkg.github.com/:_authToken" "$(gh auth token)"
```

The gh credential is long-lived, so this is effectively set-once. Re-run only if
you log out, switch machines, or your org's SAML SSO session lapses (just
`gh auth login` again — a browser click).

#### Option B — Personal classic PAT

1. <https://github.com/settings/tokens> → **Tokens (classic) → Generate new token
   (classic)**. Scope: **`read:packages`** only (no `repo`/`write`/admin).
   Expiration: 1 year (or per policy). If `wayvo-ai` enforces SAML SSO, click
   **Configure SSO → Authorize**.
2. Write it to user-level pnpm config (token stays out of shell history):
   ```bash
   read -rs GHP_TOKEN          # paste the ghp_ token, Enter (hidden)
   pnpm config set "//npm.pkg.github.com/:_authToken" "$GHP_TOKEN"
   unset GHP_TOKEN
   ```
   Re-run this one line when the PAT expires.

> **Do not** put the token in the repo `.npmrc`, and **do not** use the shared CI
> bot token here — laptops use your own identity (Option A or B).

### Step 2 — Verify (must pass)

```bash
# Should print the registry with NO "Ignored project-level auth setting" warning:
pnpm config get @wayvo-ai:registry

# Real proof: a clean install in this repo resolves @wayvo-ai/core.
pnpm install --frozen-lockfile
```

If `pnpm install` completes without a `401`/`403`/`ERR_PNPM_FETCH` on
`npm.pkg.github.com`, setup is correct.

---

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `WARN Ignored project-level auth setting ... environment variables are not expanded` | A token (or `${VAR}`) is in the **repo** `.npmrc` | Remove it from the repo `.npmrc`; keep only the `@wayvo-ai:registry=` line. Put auth in user config (Step 1). |
| `401 Unauthorized` / `ERR_PNPM_FETCH_401` on `npm.pkg.github.com` | Not authenticated, token expired/lacks `read:packages`, or you used a **fine-grained** token (unsupported by the npm registry) | Re-run Step 1 (gh auth, or a **classic** `read:packages` token). |
| `403` on a specific package | Token not SSO-authorized for `wayvo-ai`, or your account lacks read access to that repo | Click **Configure SSO → Authorize** on the token, and confirm you have access to `wayvo-ai/core`. |

## Security rules

- **Never** commit a token to any repo (`.npmrc`, code, or otherwise).
- **Never** echo/print/log the token value.
- Use a classic token with **only** the `read:packages` scope (the npm registry
  doesn't support fine-grained tokens); always set an expiration.
- If a token is ever exposed, **revoke it immediately** in GitHub settings — note
  that a committed token stays in git history even after the file is changed.

## CI / deploy — the `WAYVO_CORE_READ_TOKEN` secret

CI does the equivalent of Step 1 automatically: a
`pnpm config set "//npm.pkg.github.com/:_authToken" "$NODE_AUTH_TOKEN"` step (token
from the `WAYVO_CORE_READ_TOKEN` Actions secret) runs before `pnpm install`. See
`.github/workflows/ci.yml`.

How that secret should be provisioned depends on where the workflow runs:

### Same org as the package (`wayvo-ai` repos)
A repo in `wayvo-ai` *could* use the built-in `secrets.GITHUB_TOKEN` instead of a
PAT — it's minted per-run and never needs rotation — **but only** after granting
the consuming repo read access on the package:

> `@wayvo-ai/core` package → **Package settings → Manage Actions access** → add the
> repo with **Read**.

Then point the auth step at `${{ secrets.GITHUB_TOKEN }}` and skip the secret
entirely. (We keep `WAYVO_CORE_READ_TOKEN` by default so the same workflow works in
both same-org and cross-org repos.)

### Different org from the package (customer repos pulling `@wayvo-ai/core`) — **service-account PAT required**

This is the common case: customer CI/CD lives in the customer's GitHub org and must
download `@wayvo-ai/core` from the `wayvo-ai` org. For the npm registry, GitHub
supports **only a classic `read:packages` PAT** here:

- `GITHUB_TOKEN` is scoped to the customer's own org → **cannot** read `wayvo-ai`
  packages.
- GitHub App installation tokens are **not supported** by the npm registry
  (`npm.pkg.github.com`).
- Fine-grained tokens are **not supported** by the npm registry either.

So there is no short-lived-token option. Contain the risk instead:

1. **Use a dedicated service / bot account — never a personal token.** Create a
   GitHub user (e.g. `wayvo-ci-bot`), add it to the `wayvo-ai` org with **read
   access to `wayvo-ai/core`** (enough to read the package, nothing more). Mint the
   classic token from that bot account. This decouples customer deploys from any
   individual's account and gives one centrally-owned credential.
2. **Scope:** `read:packages` only. No `repo`, `write:packages`, or admin scopes.
   Authorize for `wayvo-ai` SSO if prompted.
3. **Expiration:** prefer **1 year** (annual rotation is tolerable; avoids an
   immortal secret). "No expiration" is defensible *only* on a locked-down bot with
   read-only package scope and only if org policy allows — never on a personal
   token.
4. **Store as an org-level secret** in the customer org so rotation touches one
   place, not every repo:
   ```bash
   gh secret set WAYVO_CORE_READ_TOKEN --org <customer-org> --app actions --body "$TOKEN"
   ```
5. **Rotation runbook:** when the token nears expiry, mint a new one from the bot
   account and re-run the `gh secret set` above per customer org. Revoke the old one.

> **Cross-org also breaks the private deploy action.** A customer-org workflow
> cannot `uses: wayvo-ai/image/.github/actions/deploy@main` (private repo, different
> org). **Vendor** the action into the repo at `.github/actions/deploy/action.yml`
> and change `uses:` to `./.github/actions/deploy`. (See the migration doc's
> Phase 2 cross-org caveat.)
