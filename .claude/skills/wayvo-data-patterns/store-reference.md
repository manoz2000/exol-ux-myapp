# Store Reference

Props, hooks, methods and the larger worked examples. Rules and pitfalls: `.cursor/rules/store-pattern.mdc`.

## Store props

| Prop | Type | Default | Description |
|------|------|---------|-------------|
| `datasourceId` | `string` | required | DataSource id |
| `page` | `string` | required | Page identifier |
| `alias` | `string` | required | Instance identifier |
| `limit` | `number` | `20` | Page size |
| `autoQuery` | `boolean` | `false` | Query on mount |
| `autoRefresh` | `boolean` | `false` | Real-time updates (use sparingly) |
| `includeCount` | `boolean` | `false` | Total row count for pagination |
| `filterLocally` | `boolean` | `false` | Client-side filtering (small, static data) |
| `select` | `string[]` | — | Field projection |
| `sort` | `object` | — | Default sort |
| `match` / `filters` | `object` / `array` | — | Default conditions, merged into every query |
| `invalidateOnSave` | `string[]` | — | Query actions to invalidate after save |
| `invalidateStoresOnSave` | `StoreIdentifier[]` | — | Stores to refresh after save |
| `childStores` | `ChildStoreConfig[]` | — | Parent-child cascade (save, query, dirty, reset) |

A `StoreIdentifier` is a DataSource id (every store on it) or `{ datasourceId, alias }` (one store).

**Sort priority**: the sign is the direction (positive ascending), the absolute value the priority.

```typescript
sort: { createdAt: -1, name: 2, status: -3 } // createdAt desc, then name asc, then status desc
```

**Aliases**: `{module}-list`, `{module}-edit`, `{module}-dialog`, `{module}-combobox`,
`{module}-options`.

## Options hook and SmartSearch Select columns

One options hook feeds both a form's `ComboboxInput` and the SmartSearch filter for the same field,
so the two always agree.

```typescript
// hooks/use-customer-options.ts
import { useStore } from '@wayvo-ai/core/client';
import { useDBRows, useIsStoreLoading } from '@wayvo-ai/core/hooks';
import type { Customer } from '@/lib/common/ds/types/module/Customer';

export function useCustomerOptions() {
  const store = useStore<Customer>({
    datasourceId: 'Customers',
    page: 'page-name',
    alias: 'customer-options',
    limit: 1000,                              // every option
    autoQuery: true,
    select: ['customerId', 'customerName'],   // id and label only
    sort: { customerName: 1 },
  });
  return { rows: useDBRows(store), isLoading: useIsStoreLoading(store) };
}
```

```typescript
// SmartSearch columns: type 'Select' with fixed or store-backed options
export default function useSmartSearchColumns() {
  const { rows: customerOptions } = useCustomerOptions();
  return useMemo(() => [
    {
      key: 'status', label: 'Status', type: 'Select', defaultOperator: 'is',
      options: [{ value: 'draft', label: 'Draft' }, { value: 'active', label: 'Active' }],
      getOptionLabel: (opt) => opt.label,
      getOptionValue: (opt) => opt.value,
    },
    {
      key: 'customerId', label: 'Customer', type: 'Select', defaultOperator: 'is',
      options: customerOptions,
      getOptionLabel: (opt) => opt.customerName,
      getOptionValue: (opt) => opt.customerId,
    },
  ], [customerOptions]);
}
```

## Hooks (`@wayvo-ai/core/hooks`)

| Hook | Returns | Use |
|------|---------|-----|
| `useCurrentRowSync(store)` | `Row<T> \| undefined` | Forms (no cursor jump) |
| `useCurrentRow(store)` | `Row<T> \| undefined` | Display only |
| `useDBRows(store)` | `ReadonlyArray<DBRow<T>>` | Lists; every field present |
| `useRows(store)` | `ReadonlyArray<Row<T>>` | Lists that include unsaved rows |
| `useRowAtId(store, id)` | `Row<T> \| undefined` | One row |
| `useValue(store, key)` / `useRowValue(store, id, key)` | `T[K] \| undefined` | One field (table cells) |
| `useIsStoreLoading` / `useIsStorePosting` / `useIsStoreBusy` | `boolean` | Query / save / either |
| `useIsStoreDirty(store)` / `useIsRowDirty(store, id)` | `boolean` | Unsaved changes |
| `useStoreError(store)` | `string \| undefined` | Error state |
| `useStoreRowCount(store)` / `useHasMoreRows(store)` / `useStoreOffset(store)` | | Pagination |
| `useSelectedRowIds(store)` / `useSelectedRows(store)` | | Selection |
| `useFullSortState(store)` | | Sort state |
| `usePreQuery(store, fn)` | `void` | Dynamic query input only; never for scoping (see SKILL.md) |

`DBRow<T>` has every field (`T`), `NewRow<T>` is `Partial<T>`, and `Row<T>` is either.

## Methods

```typescript
// Query
await store.executeQuery();
await store.executeQuery({ query: { match: { projectId } } });
await store.executeQuery({ force: true });
await store.next();
await store.goToPage(2);
await store.refresh();
await store.refreshRow(rowId);

// Change
store.createNew({ partialRecord: { id: generateUUID(), status: 'draft' } });
store.setCurrentRow(row);
store.setCurrentRowId(rowId);
store.setValue('field', value);         // current row
store.setValue('field', value, rowId);
store.updateRow(rowId, { field: value });
await store.deleteRow(rowId);
await store.save({ feedback: 'Saved' }); // 'NONE' suppresses toasts
store.resetStore();
store.clearSync();
```

**Side reads.** `executeQuery({ handleResponse })` hands rows to the callback and never puts them in
the store; the main query's state (`previousQuery`, offset, sort, filters, count, loading) is
untouched. Identical side reads in flight share one request; a finished one is never reused. Pass
`noClear: true` unless you mean to wipe the store's rows, and `outcome` to tell "failed" from "no
rows" (`store-pattern.mdc` → "Querying").

```typescript
const outcome = { failed: false };
await store.executeQuery({ query, noClear: true, outcome, handleResponse: (rows) => use(rows) });
```

**After a cascade delete** (a DataSource `afterDelete` removed child rows), refresh the child store;
the parent store refreshed itself on save.

```typescript
rolesStore.deleteRow(role.id);
await rolesStore.save({ feedback: 'Role deleted' });
assignmentsStore.refresh();
```

## Dialog

```typescript
'use client';

import { useCallback, useState } from 'react';
import { generateUUID, type Store } from '@wayvo-ai/core/common';
import { useCurrentRowSync, useIsStoreDirty, useIsStorePosting } from '@wayvo-ai/core/hooks';
import { Popup, showSuccess, TextInput } from '@wayvo-ai/core/ui/components';
import { Button } from '@/components/ui/button';
import type { Entity } from '@/lib/common/ds/types/module/Entity';

interface Props {
  onClose: () => void;
  store: Store<Entity>;
  editingRow: Entity | null;
}

export function EntityDialog({ onClose, store, editingRow }: Props) {
  const row = useCurrentRowSync(store);
  const isDirty = useIsStoreDirty(store);
  const isPosting = useIsStorePosting(store);

  const handleSave = async () => {
    if (await store.save({ feedback: 'NONE' })) {
      showSuccess(editingRow ? 'Updated' : 'Created');
      onClose();
    }
  };
  const handleClose = () => {
    store.resetStore();
    onClose();
  };

  return (
    <Popup
      title={editingRow ? 'Edit Entity' : 'Add Entity'}
      onClose={handleClose}
      width={520}
      fitContent
      footer={
        <>
          <Button variant="outline" onClick={handleClose} disabled={isPosting}>Cancel</Button>
          <Button onClick={handleSave} disabled={isPosting || !isDirty || !row}>Save</Button>
        </>
      }
    >
      {row && (
        <div className="grid gap-4">
          <TextInput label="Name" store={store} attributeCode="name" />
        </div>
      )}
    </Popup>
  );
}

function ParentComponent() {
  const store = useEntityDialogStore();
  const [isDialogOpen, setIsDialogOpen] = useState(false);
  const [editingRow, setEditingRow] = useState<Entity | null>(null);

  const handleAdd = useCallback(() => {
    store.createNew({ partialRecord: { id: generateUUID(), status: 'draft' } }); // before opening
    setEditingRow(null);
    setIsDialogOpen(true);
  }, [store]);

  const handleEdit = useCallback((row: Entity) => {
    store.setCurrentRow(row);
    setEditingRow(row);
    setIsDialogOpen(true);
  }, [store]);

  return (
    <>
      <Button onClick={handleAdd}>Add Entity</Button>
      {isDialogOpen && (
        <EntityDialog onClose={() => setIsDialogOpen(false)} store={store} editingRow={editingRow} />
      )}
    </>
  );
}
```

## View + staging

The table reads a view; edits go to a staging table. Full pattern and pitfalls:
`.cursor/rules/store-staging-pattern.mdc`.

```typescript
const viewStore = useAdItemsVStore();     // view DataSource
const stagingStore = useDealsStgStore();  // staging table

await stagingStore.save();
viewStore.refreshRow(rowId);  // the view does not refresh itself
stagingStore.resetStore();    // on cancel: reset staging only
```

## Parent-child stores

A parent row with owned children (header/lines, sequence/steps): link the stores with `childStores`.

```typescript
const linesStore = useStore<ChildEntity>({
  datasourceId: 'ChildEntity',
  page: 'child-entity-edit',
  alias: 'child-entity-lines',
  autoQuery: false,
  sort: { lineNo: 1 },
  limit: 100,
});

const childStores = useMemo(
  () => [{ store: linesStore, fieldMapping: { parentId: 'id' as const } }], // child FK → parent field
  [linesStore],
);

const store = useStore<ParentEntity>({
  datasourceId: 'ParentEntity',
  page: 'parent-entity-page',
  alias: 'parent-entity-all',
  childStores,
});
```

What it does: a parent save fills the children's FKs and saves them (and saves only the children if
the parent is unchanged); a parent current-row change re-queries the children; `useIsStoreDirty(parent)`
includes the children; `parent.resetStore()` resets them; switching parent rows with dirty children
asks for confirmation.

Rules: wrap `childStores` in `useMemo`; keep the child alias static; put `sort` / `limit` on the
child store; return both stores from one hook and pass the child store down to nested tabs, never
create stores deep in the tree.
