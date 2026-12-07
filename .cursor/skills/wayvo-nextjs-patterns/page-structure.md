# Page Structure Reference

The page rules and their examples are in `.cursor/rules/page-pattern.mdc`: directory layout, store
hook, table columns hook (`row.original` holds only the row `id`; read values with `useRowValue` or
`TableCell`, details in `table-columns-pattern.mdc`), sibling sections with `PageTabs`, key rules and
page access. This file adds what the rule does not show.

## Smart search columns hook

A hook, so the columns can vary with the user's permissions (display only: the server still decides
by the DataSource's `access`). Columns are `Column<T>` from `@wayvo-ai/core/ui/smart-search`, keyed
by attribute code; `type` is the attribute type.

```typescript
// hooks/use-smart-search-columns.ts
import { usePermission } from '@wayvo-ai/core/hooks';
import type { Column } from '@wayvo-ai/core/ui/smart-search';
import { useMemo } from 'react';
import { APP_PERMISSIONS } from '@/lib/common/permissions';
import type { Entity } from '@/lib/common/ds/types/module/Entity';

export default function useSmartSearchColumns(): Column<Entity>[] {
  const canManage = usePermission(APP_PERMISSIONS.entities.manage);
  return useMemo(() => [
    { key: 'name', label: 'Name', type: 'Text', defaultOperator: 'is' },
    { key: 'createdAt', label: 'Created', type: 'Date', defaultOperator: 'on' },
    ...(canManage ? [{ key: 'internalCode', label: 'Internal Code', type: 'Text', defaultOperator: 'is' } as const] : []),
  ], [canManage]);
}
```

Dropdown filters (`type: 'Select'`, fixed options or an options hook):
`wayvo-data-patterns` skill → `store-reference.md`.

## Async request APIs

```typescript
const cookieStore = await cookies();
const headersList = await headers();
const { isEnabled } = await draftMode();

// Server components await params; client pages unwrap them with use(params)
const params = await props.params;
const searchParams = await props.searchParams;
```

## Importing `PageShell`
If this repo has `src/components/core/page/page-shell.tsx`, `page.tsx` imports `PageShell` from `@/components/core/page/page-shell` (the app wrapper) rather than `@wayvo-ai/core/ui/components`. See `page-pattern.mdc` → “Importing `PageShell`”.
