---
name: wayvo-data-patterns
description: Data management with useStore, DataSource definitions, and caching. Use when creating stores, DataSources, implementing CRUD operations, or working with store hooks and dialog patterns.
---

> **App-specific overrides:** this skill is synced from `@wayvo-ai/core` — do not edit it in an
> app. This repo's own conventions live in `.cursor/rules/project.mdc`, which wins on conflict.

# Wayvo Data Patterns

Worked examples for `useStore` and DataSource definitions. The rules behind them, with every option
and pitfall, are in `.cursor/rules/store-pattern.mdc`, `.cursor/rules/store-staging-pattern.mdc` and
`.cursor/rules/datasource-pattern.mdc`: read the matching one before changing a store or DataSource.

- Store props, every hook, methods, options hooks, dialogs, parent-child stores: [store-reference.md](store-reference.md)
- DataSource definitions, descriptions, access, hooks, cascade delete: [datasource-reference.md](datasource-reference.md)

## Core concepts

- **Store identity** is `${alias}-${datasourceId}-${page}`. Two `useStore` calls with the same key
  return the same instance, so give each use its own alias (and never two configs for one key).
- **Row status**: `Q` queried, `I` insert pending, `U` update pending, `D` marked for delete,
  `N` local-only (never saved).

## Stores by use case

```typescript
// List page
useStore<Entity>({ datasourceId: 'Entity', page: 'entity-page', alias: 'entity-list',
  limit: 20, includeCount: true, autoQuery: true, sort: { createdAt: -1 } });

// Detail/edit page or dialog form: one row, queried or created explicitly
useStore<Entity>({ datasourceId: 'Entity', page: 'entity-page', alias: 'entity-dialog',
  limit: 1, autoQuery: false });

// Combobox lookup: project only the fields the picker shows
useStore<Users>({ datasourceId: 'Users', page: 'user-lookup', alias: 'user-combobox',
  limit: 50, autoQuery: false, select: ['userName', 'displayName', 'email'] });

// Scoped store: `match` for equality, `filters` for operators
useStore<WKProjects>({ datasourceId: 'WKProjects', page: 'project-switcher', alias: 'active-projects',
  limit: 500, autoQuery: true, match: { isArchived: false }, sort: { projectName: 1 } });
useStore<WKTimesheetPeriods>({ datasourceId: 'WKTimesheetPeriods', page: 'period-selector',
  alias: 'recent-periods', autoQuery: true,
  filters: [{ periodEnd: { inthepast: new Date().toISOString() } },
            { periodYear: { gte: new Date().getFullYear() - 1 } }] });
```

**Scope a store with `match` / `filters`, never with `usePreQuery`.** `usePreQuery` registers in a
`useEffect`, so an `autoQuery` store's first query goes out before it exists, and `next()` /
refresh-after-save skip it. `match` / `filters` are merged into every query. A store scoped only by
`usePreQuery` loads, and lets the page write, other records' rows. Use `usePreQuery` or
`executeQuery({ query })` only for dynamic input from state or props.

## Hooks: forms and lists

```typescript
import { useCurrentRowSync, useDBRows, useIsStoreDirty, useIsStoreLoading, useIsStorePosting } from '@wayvo-ai/core/hooks';

function EntityForm({ store }: { store: Store<Entity> }) {
  const row = useCurrentRowSync(store); // sync mode: no cursor jump (never useCurrentRow in a form)
  const isDirty = useIsStoreDirty(store);
  const isPosting = useIsStorePosting(store);
  if (!row) return null;
  return (
    <form>
      <TextInput label="Name" store={store} attributeCode="name" />
      <Button disabled={isPosting || !isDirty}>Save</Button>
    </form>
  );
}

function EntityList({ store }: { store: Store<Entity> }) {
  const rows = useDBRows(store); // database rows, every field present; useRows also has unsaved rows
  if (useIsStoreLoading(store)) return <Spinner />;
  return <ul>{rows.map((row) => <li key={row._id}>{row.name}</li>)}</ul>;
}
```

## CRUD

Persisted IDs are UUIDv7 from `generateUUID()`; never import from `uuid`. A DataSource PK with
`defaultValue: 'UUID'` also emits v7.

```typescript
import { generateUUID } from '@wayvo-ai/core/common';
import { confirmWithUser } from '@wayvo-ai/core/ui/components';

// Create: initialize BEFORE opening the dialog, never in a useEffect on `open`
const handleAdd = useCallback(() => {
  store.createNew({ partialRecord: { id: generateUUID(), status: 'draft' } });
  setIsDialogOpen(true);
}, [store]);

// Edit
const handleEdit = useCallback((row: Entity) => { store.setCurrentRow(row); setIsDialogOpen(true); }, [store]);

// Update fields
store.setValue('name', 'New Name');            // current row
store.setValue('name', 'New Name', rowId);
store.updateRow(rowId, { name: 'New Name', status: 'active' });

// Save: the store refreshes itself afterwards
await store.save({ feedback: 'Saved' });        // custom toast (preferred); 'NONE' suppresses toasts

// Delete with confirmation
const handleDelete = useCallback(async (entity: Entity) => {
  if (!(await confirmWithUser({ title: 'Delete Entity', content: `Delete "${entity.name}"?` }))) return;
  await store.deleteRow(entity.id);
  await store.save({ feedback: 'Entity deleted' });
}, [store]);
```

## Anti-patterns

Why each one bites: `store-pattern.mdc` (Querying, Refreshing, Anti-Patterns).

- Reading `store.rows()` / `store.isLoading()` during render: not reactive. Use the hooks.
- Calling `executeQuery()` or `refresh()` after `save()` on the same store: it already refreshed.
  Refresh a DIFFERENT store only when the database changed its rows (a cascade delete).
- Guarding `executeQuery` with "same id as last time" checks or `useRef`: the store deduplicates.
- Several `useEffect`s that each call `executeQuery`: they all run on mount. Use one effect with
  every dependency.
- `createNew` in a `useEffect` keyed on a dialog's `open`: timing bugs. Initialize, then open.
- `useCurrentRow` for form fields: cursor jumps. Use `useCurrentRowSync`.
- Deprecated query keys `data` / `filter`: write `match` / `filters` (core still normalizes the old
  names).
- `invalidateStoresOnSuccess: ['WKProjects']` refreshes every store on that DataSource, including the
  detail store you are on (and trips "Query is being executed too frequently"). Name the one you
  mean: `[{ datasourceId: 'WKProjects', alias: 'wk-projects-all' }]`.

## Store or action?

| Use case | Solution |
|---|---|
| Standard CRUD, paginated lists | `useStore` |
| Charts, aggregations, SQL reports | action + `useQuery` |
| Complex mutations | action + `useMutation` |
