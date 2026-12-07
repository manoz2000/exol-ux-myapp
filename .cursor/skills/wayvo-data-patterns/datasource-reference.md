# DataSource Reference

Worked examples. Every attribute option, joins, export, delete semantics, hook context and secondary
databases: `.cursor/rules/datasource-pattern.mdc`.

## Before you write one

- Read the table first: `information_schema.columns` gives names, types, lengths and nullability,
  the constraints give the primary key. Never guess them.
- Files: `src/lib/server/ds/defs/<module>/<Name>DS.ts`, exported from the module's `index.ts` and
  registered from `src/lib/server/ds/defs/index.ts`; the row type in
  `src/lib/common/ds/types/<module>/<Name>.ts`.
- Changes reload in dev without a restart (make any request). Restart after changing
  `src/lib/server/init/init.ts` or the core package.

## Definition

```typescript
/* Copyright (c) 2024-present Wayvo Corp. */

import type { DataSource } from '@wayvo-ai/core/common';
import { accessSpec, DefaultAttribute, DefaultDataSource, WhoColumnDescriptions } from '@wayvo-ai/core/ds';
import { APP_PERMISSIONS } from '@/lib/common/permissions';
import type { Entity } from '@/lib/common/ds/types/module/Entity';
import { PREFIX } from '@/lib/server/constants';

export const EntityDataSource: DataSource<Entity> = {
  ...DefaultDataSource,
  id: 'Entity',
  tableName: `${PREFIX}entity`,
  description: 'One row per entity the module tracks. Written by users on the Entities page; scoped to this app.',
  attributes: [
    {
      ...DefaultAttribute,
      code: 'id', name: 'ID', type: 'Text', column: 'id', maxLength: 40,
      primary: true,
      defaultValue: 'UUID', // UUIDv7
      optional: false,
      description: 'Primary key, a UUIDv7 generated on insert.',
    },
    {
      ...DefaultAttribute,
      code: 'name', name: 'Name', type: 'Text', column: 'name', maxLength: 120,
      optional: false, // optional: true is the default
      description: 'Short name shown in lists and pickers.',
    },
    {
      ...DefaultAttribute,
      code: 'amount', name: 'Amount', type: 'Number', column: 'amount',
      allowDecimals: true,
      description: 'Amount in the account currency; decimals allowed.',
    },
    {
      ...DefaultAttribute,
      code: 'isActive', name: 'Is Active', type: 'Boolean', column: 'is_active', optional: false,
      description: 'true while the entity is in use; inactive rows are hidden from pickers.',
    },
    {
      ...DefaultAttribute,
      code: 'userId', name: 'User ID', type: 'Text', column: 'user_id', maxLength: 40,
      ref: 'Users', refTableName: 'wv_users',
      description: 'User name of the owner; references the Users DataSource.',
    },
    // Audit columns: the framework sets them; descriptions are the shared strings
    { ...DefaultAttribute, code: 'createdAt', name: 'Created At', type: 'Date', column: 'created_at',
      optional: false, description: WhoColumnDescriptions.createdAt },
    { ...DefaultAttribute, code: 'createdBy', name: 'Created By', type: 'Text', column: 'created_by',
      maxLength: 128, optional: false, description: WhoColumnDescriptions.createdBy },
    { ...DefaultAttribute, code: 'updatedAt', name: 'Updated At', type: 'Date', column: 'updated_at',
      description: WhoColumnDescriptions.updatedAt },
    { ...DefaultAttribute, code: 'updatedBy', name: 'Updated By', type: 'Text', column: 'updated_by',
      maxLength: 128, description: WhoColumnDescriptions.updatedBy },
  ],
  access: accessSpec({
    read: APP_PERMISSIONS.entities.view,
    write: APP_PERMISSIONS.entities.manage,
    export: APP_PERMISSIONS.entities.export,
  }),
};
```

```typescript
// src/lib/common/ds/types/module/Entity.ts
export interface Entity {
  id: string;
  name: string;
  amount?: number;
  isActive: boolean;
  userId?: string;
  createdAt: string;
  createdBy: string;
  updatedAt?: string;
  updatedBy?: string;
}
```

Attribute types: `Text` (`maxLength`), `Number` (`allowDecimals`), `Date`, `Boolean`.

## Descriptions

The DataSource and every attribute need a `description`: it is all an agent (MCP
`describe_datasource`) or an operator (`/api/ds/list`) sees. Write it for them, never just the label:

- **DataSource**: what one row is, who writes it (users on a page, the system, an admin), how it is
  scoped (per app, per user, shared with core).
- **Attribute**: meaning plus unit or format (ms, UTC timestamp, ISO date, cron, UUID); allowed
  values and their meaning; a JSON column's shape; what a reference points at; where a calculated or
  joined column comes from; who sets it and what changing it does.
- Audit columns use `WhoColumnDescriptions.<code>` (`createdAt`, `createdBy`, `updatedAt`,
  `updatedBy`, and `appId` on app-owned rows).

Core's own DataSources are held to this by a test; hold the app's to the same standard.

## Calculated attributes

`calculated: true` makes the attribute read-only and `column` an SQL expression over snake_case
column names. Joined columns are `calculated: true` too (the `joins` array: see the rule).

```typescript
{ ...DefaultAttribute, code: 'totalAmount', name: 'Total Amount', type: 'Number', allowDecimals: true,
  calculated: true, column: 'quantity * unit_price', description: 'quantity × unit_price, in the line currency.' },
{ ...DefaultAttribute, code: 'fullName', name: 'Full Name', type: 'Text',
  calculated: true, column: "CONCAT(first_name, ' ', last_name)", description: 'First and last name joined by a space.' },
```

## Access

One requirement per operation (`query`, `insert`, `update`, `delete`, `export`, `audit`): a
permission or `AUTHENTICATED`. An omitted operation is refused, `PUBLIC` fails boot, role codes do
not exist. A refusal is `PermissionRequiredError` (HTTP 403, `code: 'PERMISSION_REQUIRED'`);
`/api/export-ds` checks `export`.

**Start with the permissions.** Use the resource of the page the DataSource serves (`view`, `export`,
`manage`; `.cursor/rules/page-pattern.mdc`), or for data with no page add a resource to the app's
tree (`src/lib/common/permissions.ts`) with `defaultRoles`, then run
`pnpm wayvo grants:new --write`.
Never write `AUTHENTICATED` because the permission does not exist yet.

```typescript
import { AUTHENTICATED } from '@wayvo-ai/core/common';
import { accessSpec, fullAccess, readOnlyAccess } from '@wayvo-ai/core/ds';

access: fullAccess(APP_PERMISSIONS.entities.manage),     // query, insert, update, delete, export (not audit)
access: readOnlyAccess(APP_PERMISSIONS.entities.view),   // query only
access: accessSpec({ read: APP_PERMISSIONS.entities.view, write: APP_PERMISSIONS.entities.manage,
  export: APP_PERMISSIONS.entities.export }),            // the usual split
access: accessSpec({ read: AUTHENTICATED, write: APP_PERMISSIONS.entityTypes.manage }), // a lookup list every user reads
access: { query: APP_PERMISSIONS.entities.view, update: APP_PERMISSIONS.entities.manage, audit: APP_PERMISSIONS.entities.view },
```

One attribute can need its own permission with `requires` (rule → "One attribute's own permission").

## Hooks

| Hook | When | Returns |
|------|------|---------|
| `preQuery` | Before query | modified `Query<T>` |
| `preQuery2` | After `preQuery` | `{ sql, params }` |
| `postQuery` | After results | `DBRow<T>[]` |
| `beforeInsert` / `beforeUpdate` | Before the DML | `{ rows, skipDML? }` |
| `beforeDelete` | Before the delete | `DBRow<T>[]` |
| `afterInsert` / `afterUpdate` / `afterDelete` | After the DML, same transaction | `DBRow<T>[]` |

A thrown `UserError` reaches the user and rolls back; any other error is logged and shown as a
generic one. Audit columns are set by the framework, not by hooks.

```typescript
import { UserError } from '@wayvo-ai/core/common';
import { authorize } from '@wayvo-ai/core/server';

export const EntityDataSource: DataSource<Entity> = {
  ...DefaultDataSource,

  // Narrow the query for the caller
  preQuery: async ({ query, session }) => {
    if (!authorize(session, APP_PERMISSIONS.entities.manage)) {
      query.filters = [...(query.filters || []), { userId: { is: session.user.id } }];
    }
    return query;
  },

  // Edit SQL directly (sparingly)
  preQuery2: ({ query, sql, params }) => {
    const planId = query.match?.planId;
    if (planId) {
      params.push(planId);
      sql = sql.replace('WHERE', `WHERE plan_id = $${params.length} AND`);
    }
    return { sql, params };
  },

  postQuery: async ({ rows }) => rows.map((row) => ({ ...row, displayName: `${row.firstName} ${row.lastName}` })),

  beforeInsert: async ({ rows }) => {
    for (const row of rows) {
      if (!row.name?.trim()) throw new UserError('Name is required');
      row.status ??= 'draft'; // a default defaultValue cannot express
    }
    return { rows };
  },

  beforeUpdate: async ({ rows }) => {
    for (const row of rows) {
      if (row.status === 'published' && !row.publishedAt) row.publishedAt = new Date().toISOString();
    }
    return { rows };
  },

  // Decide by the DATABASE row: posted `rows` carry only a trustworthy key
  beforeDelete: async ({ rows, previousRows }) => {
    if (previousRows?.some((row) => row.isProtected)) throw new UserError('Cannot delete protected records');
    return rows;
  },
};
```

A delete is pre-read through the scoped query, like an update: a row the caller cannot query is
`Record not found for delete`, a posted `updatedAt` must match, and the delete is audited from the
database row. Do not audit it again in `afterDelete` (rule → "What a delete gets").

## Cascade delete (`afterDelete`)

```typescript
import type { DataSource, DBRow } from '@wayvo-ai/core/common';
import { UserError } from '@wayvo-ai/core/common';
import type { Session } from '@wayvo-ai/core/auth';
import type { PgPoolClient } from '@wayvo-ai/core/server';

export const ProjectDS: DataSource<Project> = {
  ...DefaultDataSource,
  // ... attributes and access ...

  async afterDelete(props: { rows: DBRow<Project>[]; session: Session; client: PgPoolClient }): Promise<DBRow<Project>[]> {
    const { client, rows } = props;
    if (rows.length > 1) throw new UserError('Bulk deletion is not supported.'); // optional safety
    const projectId = rows[0]?.projectId;
    if (!projectId) return rows;
    await client.query('DELETE FROM project_tasks WHERE project_id = $1', [projectId]);
    await client.query('DELETE FROM project_roles WHERE project_id = $1', [projectId]);
    return rows;
  },
};
```

Rows are `DBRow<T>`; `Session` comes from `@wayvo-ai/core/auth`; the queries run in the delete's
transaction, sequentially on `client`. On the page, refresh the child store after the save
(store-reference.md).
