# Master/Detail Workspace Pattern

One entity with several related entities on one scrolling page: a header with metrics, then a
collapsible section per related entity, shown as cards and edited in dialogs.

## Workspace or tabs?

| | Multi-tab (multi-tab-reference.md) | Workspace |
|---|---|---|
| Navigation | One tab at a time, tab in the URL | Everything visible, scroll |
| Best for | Deep sections: forms, tables, separate workflows | An overview; data that reads well as cards |
| Editing | Inline or dialog | Dialogs |
| Metrics | Per tab or header | Metrics bar |

## Layout

```
src/app/(secure)/module/entity/[entityId]/
├── page.tsx                    # loads the entity, loading/not-found
├── page-content.tsx            # header, metrics bar, sections
├── hooks/use-entity-workspace.ts  # every related store, its rows and loading state; metrics
└── components/
    ├── workspace-header.tsx, metrics-bar.tsx, collapsible-section.tsx
    ├── sections/   # one per related entity: owns its dialogs and CRUD
    ├── cards/
    └── dialogs/
```

## 1. Page

```typescript
// page.tsx
'use client';

import { use, useEffect } from 'react';
import dynamic from 'next/dynamic';
import { Loader2 } from 'lucide-react';
import { useDBRows, useIsStoreLoading } from '@wayvo-ai/core/hooks';
import { PageShell } from '@wayvo-ai/core/ui/components';
import { useEntityStore } from '../hooks/use-store';

const PageContent = dynamic(() => import('./page-content'), { ssr: false });

interface Props { params: Promise<{ entityId: string }> }

function PageInner({ params }: Props) {
  const { entityId } = use(params);
  const store = useEntityStore();
  const isLoading = useIsStoreLoading(store);
  const row = useDBRows(store)[0];

  useEffect(() => {
    store.executeQuery({ query: { match: { entityId } } });
  }, [entityId, store]);

  if (isLoading) {
    return <div className="flex h-full items-center justify-center"><Loader2 className="size-10 animate-spin text-muted-foreground" /></div>;
  }
  if (!row) {
    return <div className="flex h-full items-center justify-center"><p className="text-muted-foreground">Entity not found</p></div>;
  }
  return <PageContent entity={row} />;
}

export default function Page({ params }: Props) {
  return (
    <PageShell title="Entity Workspace" noPadding>
      <PageInner params={params} />
    </PageShell>
  );
}
```

`noPadding` is right here because page-content brings its own padding (`p-6` below).

## 2. Content

```typescript
// page-content.tsx
'use client';

export default function EntityWorkspaceContent({ entity }: { entity: Entity }) {
  const workspace = useEntityWorkspace(entity);
  const metrics = useWorkspaceMetrics(workspace.items);

  return (
    <div className="flex h-full flex-col overflow-auto">
      <WorkspaceHeader entity={entity} metrics={metrics} />
      <MetricsBar metrics={metrics} isLoading={workspace.isLoading} />
      <div className="flex flex-col gap-4 p-6">
        <ItemsSection entity={entity} items={workspace.items} itemsStore={workspace.itemsStore} isLoading={workspace.isItemsLoading} />
        <DetailsSection entity={entity} entityStore={workspace.entityStore} />
      </div>
    </div>
  );
}
```

## 3. Workspace hook

Scope each related store to the parent with `match` in `executeQuery` (or `childStores`), never
with `usePreQuery`: that misses the first query and every refresh (`store-pattern.mdc`).

```typescript
// hooks/use-entity-workspace.ts
'use client';

import { useEffect, useMemo } from 'react';
import { useStore } from '@wayvo-ai/core/client';
import { useDBRows, useIsStoreLoading } from '@wayvo-ai/core/hooks';
import type { Entity } from '@/lib/common/ds/types/module/Entity';
import type { RelatedItem } from '@/lib/common/ds/types/module/RelatedItem';
import { useEntityStore } from '../../hooks/use-store';

export function useEntityWorkspace(entity: Entity) {
  const entityId = entity.entityId;
  const entityStore = useEntityStore(); // the store page.tsx loaded (same key)

  const itemsStore = useStore<RelatedItem>({
    datasourceId: 'RelatedItem',
    page: 'entity-workspace',
    alias: 'workspace-items',
    limit: 100,
    includeCount: true,
    autoQuery: false,
  });

  useEffect(() => {
    if (entityId) itemsStore.executeQuery({ query: { match: { entityId } } });
  }, [entityId, itemsStore]);

  const items = useDBRows(itemsStore);
  const isItemsLoading = useIsStoreLoading(itemsStore);

  return { entityStore, itemsStore, items, isItemsLoading, isLoading: isItemsLoading };
}

export function useWorkspaceMetrics(items: readonly RelatedItem[]) {
  return useMemo(() => {
    const total = items.length;
    const active = items.filter((i) => i.status === 'active').length;
    return { items: { total, active, completionPercent: total > 0 ? Math.round((active / total) * 100) : 0 } };
  }, [items]);
}
```

## 4. Collapsible section

```typescript
// components/collapsible-section.tsx
'use client';

import { type ReactNode, useState } from 'react';
import { ChevronDown, ChevronRight } from 'lucide-react';
import { cn } from '@/lib/utils';

interface Props { title: string; summary?: string; actions?: ReactNode; children: ReactNode; defaultOpen?: boolean }

export function CollapsibleSection({ title, summary, actions, children, defaultOpen = true }: Props) {
  const [isOpen, setIsOpen] = useState(defaultOpen);
  const Chevron = isOpen ? ChevronDown : ChevronRight;
  return (
    <div className="rounded-lg border bg-card">
      <div className="flex items-center justify-between p-4">
        <button type="button" onClick={() => setIsOpen(!isOpen)} aria-expanded={isOpen} className="flex items-center gap-2 text-left">
          <Chevron className="size-5 text-muted-foreground" />
          <h3 className="font-semibold">{title}</h3>
          {summary && <span className="text-muted-foreground text-sm">· {summary}</span>}
        </button>
        {actions}
      </div>
      <div className={cn('border-t px-4 pb-4', !isOpen && 'hidden')}>{children}</div>
    </div>
  );
}
```

The actions sit beside the toggle button, not inside it: a button nested in a button is invalid
HTML.

## 5. Section

```typescript
// components/sections/items-section.tsx
'use client';

import { useCallback, useState } from 'react';
import { Loader2, Plus } from 'lucide-react';
import { generateUUID, type Store } from '@wayvo-ai/core/common';
import { confirmWithUser } from '@wayvo-ai/core/ui/components';
import { Button } from '@/components/ui/button';

interface Props { entity: Entity; items: readonly RelatedItem[]; itemsStore: Store<RelatedItem>; isLoading: boolean }

export function ItemsSection({ entity, items, itemsStore, isLoading }: Props) {
  const [isDialogOpen, setIsDialogOpen] = useState(false);
  const [editingItem, setEditingItem] = useState<RelatedItem | null>(null);

  const handleAdd = useCallback(() => {
    itemsStore.createNew({ partialRecord: { itemId: generateUUID(), entityId: entity.entityId, status: 'draft' } }); // before opening
    setEditingItem(null);
    setIsDialogOpen(true);
  }, [itemsStore, entity.entityId]);

  const handleEdit = useCallback((item: RelatedItem) => {
    itemsStore.setCurrentRow(item);
    setEditingItem(item);
    setIsDialogOpen(true);
  }, [itemsStore]);

  const handleDelete = useCallback(async (item: RelatedItem) => {
    if (!(await confirmWithUser({ title: 'Delete item', content: `Delete "${item.name}"?` }))) return;
    await itemsStore.deleteRow(item.itemId);
    await itemsStore.save({ feedback: 'Item deleted' });
  }, [itemsStore]);

  // The dialog saves the store, which refreshes itself: just close
  const handleClose = useCallback(() => {
    itemsStore.resetStore();
    setIsDialogOpen(false);
    setEditingItem(null);
  }, [itemsStore]);

  const addButton = (
    <Button variant="outline" size="sm" onClick={handleAdd}>
      <Plus className="mr-1 size-4" />
      Add Item
    </Button>
  );

  return (
    <>
      <CollapsibleSection title="Items" summary={`${items.length} ${items.length === 1 ? 'item' : 'items'}`} actions={addButton}>
        {isLoading ? (
          <div className="flex items-center justify-center py-8"><Loader2 className="size-6 animate-spin text-muted-foreground" /></div>
        ) : items.length === 0 ? (
          <div className="flex flex-col items-center gap-2 py-8 text-center">
            <p className="text-muted-foreground">No items yet</p>
            {addButton}
          </div>
        ) : (
          <div className="flex flex-wrap gap-4 pt-4">
            {items.map((item) => (
              <ItemCard key={item.itemId} item={item} onEdit={() => handleEdit(item)} onDelete={() => handleDelete(item)} />
            ))}
          </div>
        )}
      </CollapsibleSection>

      {isDialogOpen && <AddItemDialog entity={entity} item={editingItem} itemsStore={itemsStore} onClose={handleClose} />}
    </>
  );
}
```

The dialog itself follows the dialog pattern in `wayvo-data-patterns` → store-reference.md.

## Importing `PageShell`
If this repo has `src/components/core/page/page-shell.tsx`, `page.tsx` imports `PageShell` from `@/components/core/page/page-shell` (the app wrapper) rather than `@wayvo-ai/core/ui/components`. See `page-pattern.mdc` → “Importing `PageShell`”.
