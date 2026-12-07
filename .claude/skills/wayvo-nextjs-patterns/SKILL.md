---
name: wayvo-nextjs-patterns
description: Create Next.js pages with PageShell and PageLayoutTemplate, server actions with useQuery/useMutation, and API routes. Use when creating new pages, page-content files, server actions, API routes, multi-tab detail pages, or master/detail workspace pages with collapsible sections.
---

> **App-specific overrides:** this skill is synced from `@wayvo-ai/core` — do not edit it in an
> app. This repo's own conventions live in `.cursor/rules/project.mdc`, which wins on conflict.

# Wayvo Next.js Patterns

Worked examples for pages, server actions and API routes. The rules: `.cursor/rules/page-pattern.mdc`
(pages and page access), `.cursor/rules/action-pattern.mdc` (actions),
`.cursor/rules/multi-tab-detail-page-pattern.mdc` and `.cursor/rules/permissions-pattern.mdc`.

- Page hooks, table and search columns, `PageTabs`: [page-structure.md](page-structure.md)
- Actions, client hooks, cache, errors, policies: [actions-reference.md](actions-reference.md)
- Detail pages with tabs: [multi-tab-reference.md](multi-tab-reference.md)
- One entity with collapsible related sections: [master-detail-workspace-reference.md](master-detail-workspace-reference.md)

## New page checklist (permissions first)

1. Give the page's resource `view`, `export` and `manage` in `src/lib/common/permissions.ts`, with
   `defaultRoles`.
2. Run `pnpm wayvo grants:new --write` for the grant migration.
3. The sidebar entry requires `APP_PERMISSIONS.<resource>.view` (detail pages too, with `hidden: true`).
4. The DataSource's `access` uses `view` to read, `manage` to write, `export` to export; an action
   requires `view` when it only reads and `manage` when it changes anything.
5. A control the user may not use stays visible and disabled: `requires={P}` on the control, or
   `useMissingPermission(P)` for the reason.

Details: `page-pattern.mdc` → "Page Access".

## Page: `page.tsx` + `page-content.tsx`

```
src/app/(secure)/module/feature/
├── page.tsx              # PageShell + dynamic import
├── page-content.tsx      # PageLayoutTemplate
├── hooks/                # use-store.ts, use-table-columns.tsx, use-smart-search-columns.ts
└── components/           # edit-form.tsx, …
```

`PageShell` already has an `ErrorBoundary` and `Suspense`; add neither.

```typescript
// page.tsx
'use client';

import { use } from 'react';
import { PageShell } from '@wayvo-ai/core/ui/components';
// App wrapper: if src/components/core/page/page-shell.tsx exists in this repo,
// import PageShell from '@/components/core/page/page-shell' instead.
import dynamic from 'next/dynamic';

const PageContent = dynamic(() => import('./page-content'), { ssr: false });

// Route params are a promise: unwrap with use(). Drop `params` on a page without them.
export default function DetailPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = use(params);
  return (
    <PageShell title="Detail Page" noPadding>
      <PageContent id={id} />
    </PageShell>
  );
}
```

```typescript
// page-content.tsx
'use client';

import { Boxes } from 'lucide-react';
import { useStore } from '@wayvo-ai/core/client';
import { PageLayoutTemplate } from '@wayvo-ai/core/ui/components';
import type { Entity } from '@/lib/common/ds/types/module/Entity';
import EditForm from './components/edit-form';
import useSmartSearchColumns from './hooks/use-smart-search-columns';
import useTableColumns from './hooks/use-table-columns';

export default function PageContent() {
  const store = useStore<Entity>({
    page: 'entity-page', datasourceId: 'Entity', alias: 'entity-list',
    limit: 20, includeCount: true, autoQuery: true,
  });
  const tableColumns = useTableColumns(store);
  const smartSearchColumns = useSmartSearchColumns();

  return (
    <PageLayoutTemplate
      title="Entities"
      subTitle="Manage your entities"
      icon={<Boxes className="size-12 text-muted-foreground" />}
      store={store}
      smartSearchColumns={smartSearchColumns}
      tableColumns={tableColumns}
      pageId="entity-page"
      itemId="entity-id"
      editForm={<EditForm store={store} />}
      getDefaultRow={() => ({ status: 'draft' })}
      addNewButtonText="Add Entity"
    />
  );
}
```

## Server action

For charts, reports, aggregations, multi-table reads and mutations with logic. The client calls
`useQuery` / `useMutation` → `POST /api/action` → the registered `defineAction`.

- `defineAction({ name, requires, input, handler })` is the one registration: `input` a zod tuple
  (positional) or object (named params) schema, `handler(client, session, ...params)`. `requires` is
  a permission or `AUTHENTICATED`, never a role.
- Never put a `defineAction` (or a handler only it uses) in a `'use server'` module, and never pass a
  `withDBSessionAction(...)` as its `handler`: that is the separate direct Server Action channel.
- Never import registry files from client components. `useQuery` status is
  `'loading' | 'success' | 'error'` (not `'pending'`); `error` may be a string.

```typescript
// src/app/(secure)/module/feature/action.ts
import type { Session } from '@wayvo-ai/core/auth';
import { AUTHENTICATED } from '@wayvo-ai/core/common';
import { defineAction, type PgPoolClient } from '@wayvo-ai/core/server';
import { z } from 'zod';

export const getDashboardStats = defineAction({
  name: 'getDashboardStats',
  requires: AUTHENTICATED, // or a permission
  input: z.tuple([z.string().optional().meta({ title: 'Date range' })]),
  handler: async (client: PgPoolClient, session: Session, dateRange?: string) => {
    const result = await client.query('SELECT ... FROM table WHERE user_name = $1', [session.user.userName]);
    return { total: result.rows.length, items: result.rows };
  },
});

// src/lib/server/actions/module/index.ts — spread into APP_ACTIONS (src/lib/server/actions/index.ts),
// which goes on ServerConfig.actions
export const MODULE_ACTIONS = [getDashboardStats] as const;
```

```typescript
import { useQuery } from '@wayvo-ai/core/client';

function Dashboard({ dateRange }: { dateRange?: string }) {
  const result = useQuery('getDashboardStats', dateRange);
  if (result.status === 'loading') return <Loader />;
  if (result.status === 'error') return <ErrorMessage message={result.error} />;
  return <Chart data={result.data} />;
}
```

Writes use `useMutation('actionName', { … })` (actions-reference.md).

## API route (sparingly)

Only for webhooks, public endpoints, file streaming and external integrations.

```typescript
import type { Session } from '@wayvo-ai/core/auth';
import { type PgPoolClient, withDBSessionRoute } from '@wayvo-ai/core/server';

export const POST = withDBSessionRoute(async function callback(client: PgPoolClient, session: Session, req: Request) {
  const body = await req.json();
  return Response.json({ status: 'OK', data: body });
});

export const runtime = 'nodejs';
```

A dynamic route passes a template name for its rate limit bucket
(`withDBSessionRoute(handler, { name: '/api/thing/:id' })`); catch blocks return
`createErrorResponse(e, session)`.

## Which to use

| Use case | Solution |
|---|---|
| CRUD, paginated lists | DataSource + `useStore` |
| Charts, aggregations, SQL reports | action + `useQuery` |
| Mutations with logic | action + `useMutation` |
| Webhooks, file streaming | API route |

## Logging and IDs

No `console.*` on the server; use `logger`. New persisted ids are `generateUUID()` (UUIDv7), never
from `uuid`.

```typescript
import logger from '@wayvo-ai/core/server/logger';
import { generateUUID } from '@wayvo-ai/core/common';

logger.info('Saved entity', { id: generateUUID() });
```
