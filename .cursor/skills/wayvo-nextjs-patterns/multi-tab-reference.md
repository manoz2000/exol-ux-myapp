# Multi-Tab Detail Page Reference

One entity, one header, several tabs. The pattern (component structure, store passing, URL tab
state, why `history: 'push'` and a controlled `Tabs`, rendering only the active tab, checklist) is
`.cursor/rules/multi-tab-detail-page-pattern.mdc`. Tabs that are each a list page of their own use
`PageTabs` instead (`page-pattern.mdc`).

## Page: main store, query, loading gates

```typescript
// page.tsx
'use client';

import { use, useEffect, useState } from 'react';
import { Loader2 } from 'lucide-react';
import type { DBRow } from '@wayvo-ai/core/common';
import { useCurrentRow } from '@wayvo-ai/core/hooks';
import { PageShell } from '@wayvo-ai/core/ui/components';
// App wrapper: if src/components/core/page/page-shell.tsx exists in this repo,
// import PageShell from '@/components/core/page/page-shell' instead.
import type { Entity } from '@/lib/common/ds/types/module/Entity';
import { useEntityStore } from './hooks/use-store'; // limit: 1, autoQuery: false, alias 'entity-edit'
import { DetailPage } from './page-inner';

type Load = { id: string; status: 'loading' | 'done' | 'failed' };

export default function Page({ params }: { params: Promise<{ id: string }> }) {
  const store = useEntityStore();
  const { id } = use(params);
  // The status of THIS id's own query: the store keeps its previous rows while a query is in
  // flight and when one fails, and reports a failure through `outcome`, not by rejecting.
  const [load, setLoad] = useState<Load>({ id, status: 'loading' });

  useEffect(() => {
    let live = true;
    const outcome = { failed: false };
    setLoad({ id, status: 'loading' });
    store.executeQuery({ query: { match: { id } }, force: true, outcome }).then(
      () => live && setLoad({ id, status: outcome.failed ? 'failed' : 'done' }),
      () => live && setLoad({ id, status: 'failed' }),
    );
    return () => {
      live = false;
    };
  }, [id, store]);

  const status = load.id === id ? load.status : 'loading';
  const current = useCurrentRow(store) as DBRow<Entity> | undefined;
  const row = current?.id === id ? current : undefined; // never the previous id's row

  // No noPadding: a hand-rolled detail layout has no chrome of its own
  return (
    <PageShell title={`Entity: ${id}`} enableShareUrl>
      {status === 'loading' ? (
        <div className="flex h-full items-center justify-center"><Loader2 className="size-10 animate-spin" /></div>
      ) : status === 'failed' ? (
        <div className="flex h-full items-center justify-center"><p className="text-destructive">Failed to load. Please try again.</p></div>
      ) : !row ? (
        <div className="flex h-full items-center justify-center"><p>Entity not found</p></div>
      ) : (
        <DetailPage entity={row} entityStore={store} />
      )}
    </PageShell>
  );
}
```

## Tabs in the URL

```typescript
// page-content.tsx
import { useURLStringState } from '@wayvo-ai/core/hooks';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';

const TABS = ['details', 'schedule', 'documents'] as const;
type DetailTab = (typeof TABS)[number];
const isDetailTab = (value: string): value is DetailTab => (TABS as readonly string[]).includes(value);

export function DetailContent({ entity, entityStore }: Props) {
  const [activeTab, setActiveTab] = useURLStringState<DetailTab>('tab', 'details', isDetailTab, { history: 'push' });
  return (
    <Tabs value={activeTab} onValueChange={(value) => isDetailTab(value) && setActiveTab(value)}>
      <TabsList>
        <TabsTrigger value="details">Details</TabsTrigger>
        <TabsTrigger value="schedule">Schedule</TabsTrigger>
        <TabsTrigger value="documents">Documents</TabsTrigger>
      </TabsList>
      <TabsContent value="details"><DetailsTab entity={entity} entityStore={entityStore} /></TabsContent>
      <TabsContent value="schedule"><ScheduleTab entity={entity} /></TabsContent>
      <TabsContent value="documents"><DocumentsTab entity={entity} /></TabsContent>
    </Tabs>
  );
}
```

## Related data

```typescript
// A: queried when the entity loads, passed to one tab
const relatedStore = useRelatedStore('related-schedule');
const relatedItems = useDBRows(relatedStore);
useEffect(() => {
  if (entity.id) relatedStore.executeQuery({ query: { match: { entityId: entity.id } } });
}, [entity.id, relatedStore]);

// B: queried on demand, when a combobox opens
const userStore = useUserListStore({ alias: 'user-list' });
useEffect(() => {
  if (showCombobox) userStore.executeQuery({ query: { filters: [{ role: { like: '%coordinator%' } }] } });
}, [userStore, showCombobox]);
const users = useRows(userStore);
```

A related store that only ever shows one parent's rows can instead be a child store
(`childStores`, `wayvo-data-patterns` → store-reference.md), which re-queries on its own.

## Mutations and unsaved changes

```typescript
export function DetailsTab({ entity, entityStore }: Props) {
  const rowId = entity._id ?? entity._cid ?? entity.id;
  const isDirty = useIsStoreDirty(entityStore);

  const handleUpdate = async (newValue: string) => {
    entityStore.updateRow(rowId, { fieldName: newValue }); // UI updates at once
    await entityStore.save({ feedback: 'Updated' });
  };

  useEffect(() => {
    const onBeforeUnload = (e: BeforeUnloadEvent) => { if (isDirty) e.preventDefault(); };
    window.addEventListener('beforeunload', onBeforeUnload);
    return () => window.removeEventListener('beforeunload', onBeforeUnload);
  }, [isDirty]);

  // …
}
```
