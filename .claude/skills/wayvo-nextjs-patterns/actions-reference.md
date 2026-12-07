# Server Actions Reference

Worked examples. Rules, option types, overriding a core action, parallel reads and the workflow
Call Action step: `.cursor/rules/action-pattern.mdc`.

## Definitions

One declaration per action. `input` is a zod tuple (positional args, matching the handler) or an
object (one named-params arg, for 3+ params); every policy lives on the definition, with no
separate access, rate-limit or log map and no codegen.

```typescript
// src/app/(secure)/module/feature/action.ts
import type { Session } from '@wayvo-ai/core/auth';
import { AUTHENTICATED, UserError } from '@wayvo-ai/core/common';
import { authorize, defineAction, type PgPoolClient } from '@wayvo-ai/core/server';
import { z } from 'zod';
import { APP_PERMISSIONS } from '@/lib/common/permissions';

interface SalesDataPoint { date: string; revenue: number; orders: number }

// An existing function as the handler
async function fetchSalesChart(
  client: PgPoolClient,
  session: Session,
  startDate: string,
  endDate: string,
  groupBy: 'day' | 'week' | 'month',
): Promise<SalesDataPoint[]> {
  const result = await client.query<SalesDataPoint>(
    `SELECT DATE_TRUNC($3, order_date) AS date, SUM(total_amount) AS revenue, COUNT(*) AS orders
       FROM orders
      WHERE order_date BETWEEN $1 AND $2
        AND customer_id = ANY (SELECT customer_id FROM user_customers WHERE user_id = $4)
      GROUP BY 1 ORDER BY 1`,
    [startDate, endDate, groupBy, session.user.id],
  );
  return result.rows;
}

export const getSalesChart = defineAction({
  name: 'getSalesChart',
  requires: AUTHENTICATED,
  input: z.tuple([
    z.string().meta({ title: 'Start date' }),
    z.string().meta({ title: 'End date' }),
    z.enum(['day', 'week', 'month']).meta({ title: 'Group by' }),
  ]),
  handler: fetchSalesChart,
});

// An inline handler with an ownership check
export const updateEntityStatus = defineAction({
  name: 'updateEntityStatus',
  requires: APP_PERMISSIONS.entities.manage,
  input: z.tuple([z.string().meta({ title: 'Entity id' }), z.enum(['active', 'inactive'])]),
  handler: async (client: PgPoolClient, session: Session, entityId: string, status: 'active' | 'inactive') => {
    const entity = await client.query('SELECT user_id FROM entity WHERE id = $1', [entityId]);
    // Same answer for "missing" and "not yours"
    if (!entity.rows[0] || (entity.rows[0].user_id !== session.user.id && !authorize(session, APP_PERMISSIONS.entities.manage))) {
      throw new UserError('Entity not found');
    }
    const result = await client.query(
      'UPDATE entity SET status = $1, updated_at = NOW() WHERE id = $2 RETURNING *',
      [status, entityId],
    );
    return result.rows[0];
  },
});
```

Input schemas:

- Every object schema, at any depth, is `z.strictObject({...})`, never `z.object`: an undeclared key
  is a `UserError`, never silently dropped. Boot fails otherwise.
- `z.any()` marks an unchecked param; `z.unknown()` does not work (`unknown` is not assignable to a
  typed handler param). `z.custom()`, `z.instanceof()`, `z.record(…, z.any())` and `z.looseRecord`
  are unchecked the same way.
- A `defineAction` never lives in a `'use server'` module (Next rejects non-async-function exports
  there); wrap an existing function as `handler: existingFn` in a plain module.

## Requirements and policies

`requires` is a permission (`definePermissions`; `.cursor/rules/permissions-pattern.mdc`) or
`AUTHENTICATED` (any signed-in, non-guest user), never a role. `PUBLIC` is refused: an action
reachable before sign-in is an API route. A refusal is HTTP 403, `code: 'PERMISSION_REQUIRED'`, with
the permission's key.

| Field | Purpose |
|---|---|
| `output?` | Zod schema the handler's return must satisfy at compile time; not applied at runtime |
| `description?` | Workflow Call Action label / MCP description |
| `secretParams?: true` | Keep params out of activity and debug logs |
| `rateLimit?` | `RateLimitRule`; the `perAction` config tier when absent |
| `workflowCallable?: true` | Offer it to the workflow Call Action step; each tuple element needs `.meta({ title })` (checked at boot) |
| `feature?` | `'commandCenter' \| 'commandCenterDashboard' \| 'flow'`: inert unless that feature is on |
| `overrides?: true` | Replace a core action of the same name (`getCoreActionHandler(name)` reaches the original) |

## Registering

```typescript
// src/lib/server/actions/module/index.ts
import { getSalesChart, updateEntityStatus } from './entity-actions';

export const MODULE_ACTIONS = [getSalesChart, updateEntityStatus] as const;
```

Spread each module's list into `APP_ACTIONS` (`src/lib/server/actions/index.ts`) on
`ServerConfig.actions`. Core registers its own actions; never list them in `APP_ACTIONS`. A
duplicate name, core vs app or within the app, fails boot.

## Client

```typescript
import {
  invalidateQueries, invalidateQuery, prefetchQuery, useMutation, useQuery, useQueryWithOptions, useSuspenseQuery,
} from '@wayvo-ai/core/client';

// Fetch
const result = useQuery('getSalesChart', startDate, endDate, 'month');
if (result.status === 'loading') return <Loader />;
if (result.status === 'error') return <ErrorMessage message={result.error} />;
return <Chart data={result.data} />;

// Fetch with options (options first, then the params)
const metrics = useQueryWithOptions('getDashboardMetrics', {
  staleTime: 60_000,
  refetchOnWindowFocus: true,
  refetchInterval: 30_000,
  enabled: !!dashboardId,
  retry: 2,
}, dashboardId);

// Suspense: no loading checks; wrap the component in <Suspense fallback={<Loader />}>
const data = useSuspenseQuery('getSalesChart', {}, startDate, endDate, 'month');

// Mutate: returns a function taking the action's params
const updateStatus = useMutation('updateEntityStatus', {
  invalidateOnSuccess: ['getEntities', 'getEntityCount'],
  invalidateStoresOnSuccess: [{ datasourceId: 'Entity', alias: 'entity-list' }], // name the store
  onSuccess: (row) => console.info('Updated', row.id),
});
<Button onClick={() => updateStatus(entityId, 'active')}>Activate</Button>;

// Cache
invalidateQuery('getEntity', '123');               // one query, by params
invalidateQueries(['getEntities', 'getEntityCount']);
<button onMouseEnter={() => prefetchQuery('getChartData', {}, chartId)}>View chart</button>;
```

## Direct Next.js Server Actions (a separate channel)

For functions imported straight into client components from a `'use server'` file. Not the
registry; never a `defineAction` `handler`.

```typescript
import { withDBAction, withDBSessionAction, withSessionAction } from '@wayvo-ai/core/server';

export const myAction = withDBSessionAction(async (client, session, arg1, arg2) => { /* … */ });
export const mySessionAction = withSessionAction(async (session, arg1) => { /* … */ });  // no DB
export const myPublicAction = withDBAction(async (client, arg1) => { /* … */ });         // no session
```

## Errors

Registered actions, the direct wrappers and `/api/ds` all answer through `createErrorResponse`: a
`UserError` message for every caller; `PermissionRequiredError` as 403 with the permission's key;
technical detail only for holders of `core.diagnostics.view`. A `route.ts` catch block returns
`createErrorResponse(e, session)` too, never raw `e.message`.

```typescript
import { UserError } from '@wayvo-ai/core/common';
import logger from '@wayvo-ai/core/server/logger';
import { requireAuthorized } from '@wayvo-ai/core/server';

async function sensitiveHandler(client: PgPoolClient, session: Session) {
  requireAuthorized(session, APP_PERMISSIONS.entities.manage); // throws PermissionRequiredError
  try {
    await client.query('...');
  } catch (error) {
    logger.error('Database error', { error });
    throw new UserError('An error occurred. Please try again.');
  }
}
```

## App setup (once per app)

A consuming app needs `APP_ACTIONS` on `ServerConfig.actions`, a `src/types/actions.d.ts`
`ActionTypeRegistry` augmentation (like `src/types/flags.d.ts`) and an `actionRoute` re-export
(`@wayvo-ai/core/server/routes`) at `src/app/api/action/route.ts`. Pin the strict-input rule with a
unit test that `findNonStrictActionInputs(APP_ACTIONS)` (`@wayvo-ai/core/common`, with
`@wayvo-ai/core/server` mocked so `defineAction` is the identity) is empty. A param mismatch always
throws a `UserError`; delete any stale `actions.paramValidation` line. See
`.cursor/rules/action-pattern.mdc` → "App setup".
