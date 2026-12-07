# Table Columns Reference

`.cursor/rules/table-columns-pattern.mdc` has the rules and the base examples: table types come
from core, `row.original` holds only the row `id`, a complete columns hook, the 8px inset that
`Cell` gives a custom cell, JSON cells, cell hooks, audit (WHO) columns, row actions, `meta.export`
and sizing a DataTable outside a page. This file adds the styled cells and custom cell details.

## Styled cells

From `@wayvo-ai/core/ui/components`. Each takes `attributeCode` and the cell props, and reads the
store itself.

```typescript
import {
  BadgeOutlineCell, CodeCell, CompoundCell, EntityNameCell, HeaderCell,
  NumericWithUnitsCell, PercentageCell, StatusBadgeCell,
} from '@wayvo-ai/core/ui/components';

export default function useTableColumns(store: Store<Entity>): AccessorKeyColumnDef<Entity>[] {
  return useMemo(() => [
    {
      accessorKey: 'name',
      header: (props) => <HeaderCell {...props} type="Text" store={store} accessorKey="name" title="Name" />,
      cell: (props) => <EntityNameCell attributeCode="name" preset="customer" useTableOnEdit {...props} />,
    },
    {
      accessorKey: 'status',
      header: (props) => <HeaderCell {...props} type="Text" store={store} accessorKey="status" title="Status" />,
      cell: (props) => <StatusBadgeCell attributeCode="status" {...props} />,
    },
    {
      accessorKey: 'currency',
      header: (props) => <HeaderCell {...props} type="Text" store={store} accessorKey="currency" title="Currency" />,
      cell: (props) => <BadgeOutlineCell attributeCode="currency" {...props} />,
    },
    {
      accessorKey: 'taxId',
      header: (props) => <HeaderCell {...props} type="Text" store={store} accessorKey="taxId" title="Tax ID" />,
      cell: (props) => <CodeCell attributeCode="taxId" {...props} />,
    },
  ], [store]);
}
```

| Cell | Use | Key props |
|---|---|---|
| `EntityNameCell` | Primary name with an icon; click to edit | `preset`, `useTableOnEdit`, or `icon` / `iconBgClass` / `iconClass` / `onClick` |
| `StatusBadgeCell` | Status badge, colours detected | `statusConfig` |
| `CodeCell` | Monospace ids and codes | `bgClass`, `textClass` |
| `BadgeOutlineCell` | Short values (currency, category) | `mono` (default on) |
| `NumericWithUnitsCell` | Number with unit and icon | `unit`, `icon`, `currency`, `fractionDigits` |
| `PercentageCell` | Percentages | `fractionDigits` |
| `CompoundCell` | Primary and secondary text | `primary`, `secondary`, `preset`, `useTableOnEdit` |

The barrel also has `CurrencyCell`, `DateCell`, `DateRangeCell`, `BooleanYesNoCell`,
`ConditionalBadgeCell`, `LabelMappedBadgeCell` and `JsonViewerCell`, plus `ENTITY_PRESETS`,
`STATUS_DEFAULTS` and the `EntityPreset` type.

**Presets** (`EntityNameCell`, `CompoundCell`): `customer`, `user`, `project`, `vendor`,
`document`, `task`.

```typescript
<EntityNameCell
  attributeCode="name"
  icon={<Building2 className="size-3.5" />}
  iconBgClass="bg-primary/10"
  iconClass="text-primary"
  onClick={(rowId) => router.push(`/items/${rowId}`)}
  {...props}
/>

<StatusBadgeCell
  attributeCode="status"
  statusConfig={{ Open: { variant: 'success' }, Closed: { variant: 'secondary' }, Blocked: { variant: 'destructive' } }}
  {...props}
/>

<CodeCell attributeCode="referenceCode" bgClass="bg-muted" textClass="text-muted-foreground" {...props} />
<BadgeOutlineCell attributeCode="category" mono={false} {...props} />
<NumericWithUnitsCell attributeCode="paymentTermsDays" unit="days" icon={<Calendar className="size-3.5" />} {...props} />
<NumericWithUnitsCell attributeCode="hourlyRate" currency unit="/hr" {...props} />
<PercentageCell attributeCode="allocation" fractionDigits={1} {...props} />
<CompoundCell primary="displayName" secondary="email" preset="user" useTableOnEdit {...props} />
```

Detected statuses (`STATUS_DEFAULTS`): success for Active, Approved, Complete(d), Done; secondary
for Inactive, Draft, Closed; destructive for Suspended, Rejected, Error, Failed, Cancelled; warning
for Pending, Review, In Progress, Processing.

## Custom cells

When no styled cell fits, take the cell context, read the value with `useRowValue`, and wrap the
content in `Cell` (8px inset, dirty and error indicators).

```typescript
import type { CellContext } from '@wayvo-ai/core/ui/components';
import { Cell, EMPTY_CELL, useCurrentStore } from '@wayvo-ai/core/ui/components';
import { useRowValue } from '@wayvo-ai/core/hooks';

function CustomCell({ row }: CellContext<Entity, unknown>) {
  const store = useCurrentStore<Entity>();
  const value = useRowValue(store, row.id, 'fieldName');
  if (!value) return EMPTY_CELL;
  return (
    <Cell attributeCode="fieldName" store={store} rowId={row.id}>
      {/* custom content */}
    </Cell>
  );
}
```

| Pattern | Classes |
|---|---|
| Numbers, amounts | `text-right tabular-nums` |
| Codes, ids | `font-mono` |
| Clickable names | `cursor-pointer group-hover:underline` |
| Icon container | `flex size-6 items-center justify-center rounded` |
| In-cell icon | `size-3.5` |
