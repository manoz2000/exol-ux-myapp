---
name: wayvo-ui-patterns
description: UI components and styling patterns for forms, tables, and layouts. Use when creating forms with input fields, table columns, modal dialogs (ALWAYS use core Popup, never shadcn Dialog or hand-rolled modals), DataTables over ad-hoc/in-memory data (transient store), store-based multi-row selection, or when styling scrollable regions and grid layouts.
---

> **App-specific overrides:** this skill is synced from `@wayvo-ai/core` — do not edit it in an
> app. This repo's own conventions live in `.cursor/rules/project.mdc`, which wins on conflict.

# Wayvo UI Patterns

Worked examples for forms, dialogs, tables and layout. The rules: `.cursor/rules/general.mdc` (UI
state and dialogs, Popup, input fields, styling, click-outside), `.cursor/rules/table-columns-pattern.mdc`
and `.cursor/rules/date-handling.mdc`.

- Table columns, styled cells, custom cells: [table-columns-reference.md](table-columns-reference.md)
- Calendar dates without timezone drift: [date-handling-reference.md](date-handling-reference.md)

## Input fields

From `@wayvo-ai/core/ui/components`:

| Component | Use |
|---|---|
| `TextInput` | Text; `multiline` (with `rows`) for a textarea |
| `NumberInput` | Numbers |
| `DateInputField` | Date picker with its label; `showTime` for a date and time |
| `SelectInput` | Dropdown |
| `BooleanInput` | Checkbox on a boolean (`YNInput` stores `'Y'`/`'N'`, `TFInput` `'T'`/`'F'`) |
| `ComboboxInput` / `AsyncComboboxInput` | Searchable dropdown / one that loads as you type |

Bind to the store with `store` + `attributeCode`: value, dirty state and field errors come from the
store. Use controlled `value` / `onChange` only for custom logic (one field driving another).

```typescript
import { useCurrentRowSync } from '@wayvo-ai/core/hooks';
import { DateInputField, NumberInput, SelectInput, TextInput } from '@wayvo-ai/core/ui/components';

const STATUS_OPTIONS = [{ value: 'draft', label: 'Draft' }, { value: 'active', label: 'Active' }];

// The edit form of a PageLayoutTemplate (`editForm={<EntityForm store={store} />}`): fields only.
function EntityForm({ store }: { store: Store<Entity> }) {
  const row = useCurrentRowSync(store);
  if (!row) return null;

  return (
    <div className="grid grid-cols-2 items-start gap-4">
      <TextInput label="Name" required store={store} attributeCode="name" />
      <TextInput label="Email" store={store} attributeCode="email" transformValue={(v) => v?.toLowerCase()} />
      <NumberInput label="Amount" store={store} attributeCode="amount" />
      <SelectInput label="Status" store={store} attributeCode="status"
        options={STATUS_OPTIONS} getValue={(o) => o.value} getLabel={(o) => o.label} />
      <DateInputField label="Start Date" store={store} attributeCode="startDate" />
    </div>
  );
}
```

- **No Save button in an edit form.** `PageLayoutTemplate`'s sheet or popup owns Save, Cancel and
  Delete, disables the fields for a user without the update permission, and closes itself. A
  button of the form's own saves a second time and stays enabled when the sheet is read-only.
- **A form the page owns** (a detail page, a panel) does add its buttons: Save calls
  `store.save()`, Discard `store.resetStore()`, both disabled while `useIsStorePosting(store)` or
  not `useIsStoreDirty(store)`. Nothing disables its fields by permission for you: pass
  `requires={P.<resource>.manage}` to each field and to Save. To make a whole form read-only for
  another reason, wrap it in `<FieldsDisabledProvider disabled={…}>` (`@wayvo-ai/core/ui/components`):
  every core field below it is disabled.
- `SelectInput` takes the same props as `ComboboxInput`: `options` of any shape, with `getValue`
  and `getLabel` saying how to read one. Both are required (a type error without them).

- `items-start` on every grid of side-by-side fields, or fields with help text misalign.
- `transformValue` (store-backed `TextInput` and `NumberInput`) runs on blur and writes only when
  the result differs; it changes only its own attribute. `TextInput` already trims on blur
  (`trimOnBlur`, on except for passwords).

## ComboboxInput

```typescript
import { ComboboxInput } from '@wayvo-ai/core/ui/components';

// Fixed options
<ComboboxInput label="Currency" store={store} attributeCode="currency"
  options={CURRENCY_OPTIONS} getLabel={(o) => o.label} getValue={(o) => o.value}
  placeholder="Select currency..." />

// Master data from an options hook (store-reference.md in wayvo-data-patterns); the same hook
// feeds the SmartSearch Select column for this field, so the two agree
const { rows: customerOptions } = useCustomerOptions();
<ComboboxInput label="Customer" store={store} attributeCode="customerId"
  options={customerOptions} getLabel={(o) => o.customerName} getValue={(o) => o.customerId}
  placeholder="Select customer..." searchPlaceholder="Search customers..." />
```

Other props: `labelOnTop`; controlled use takes `value` and `onSelect(value, option)`.

## Optional date fields

```typescript
// Type: endDate?: ISODateString | null
// DataSource attribute: type: 'Date', excludeTime: true, optional: true

<DateInputField
  labelOnTop
  label="End Date"
  value={row.endDate ?? ''}
  onChange={(value) => store.setValue('endDate', value || null)} // null, not '', when cleared
  helpText={`Defaults to project end (${project.endDate ? formatDateDisplay(project.endDate) : 'ongoing'})`}
/>

// Display: project.endDate ? formatDateDisplay(project.endDate) : 'Ongoing'
```

## Dialogs: always `Popup`

Every dialog, confirmations and previews included, is `Popup` from `@wayvo-ai/core/ui/components`:
never shadcn's `Dialog` and never a hand-rolled `fixed inset-0` overlay. It is open while rendered,
so render it conditionally and let the trigger set state. It brings the overlay, header, footer
slot, sizing, focus trap, Escape, resize and move. A worked form dialog is in `wayvo-data-patterns`
→ store-reference.md ("Dialog"); props and sizing rules in `general.mdc` → "Popup Component".

```typescript
{isOpen && (
  <Popup title="Edit Entity" onClose={handleClose} width={520} fitContent footer={<FooterButtons />}>
    {/* fields */}
  </Popup>
)}
```

Sizing: pass `fitContent` (the height follows the content; `height` becomes the cap past which the
body scrolls, so set it generously) and choose a width:

| Dialog | Width |
|---|---|
| Confirmation, 1-4 fields | ~460-500 |
| Form, 5+ fields | ~520-560 |
| Settings, pickers, JSON or code previews | ~700-900 |

A fixed `height` without `fitContent` only when the body fills the height itself: a textarea or
iframe with `h-full` / `flex-1`, or a DataTable, whose rows then scroll inside the table:

```typescript
<Popup title={title} width={1024} height={700} modal footer={<FooterButtons />}>
  <div className="flex h-full flex-col">
    <div className="shrink-0">{/* header, counts */}</div>
    <div className="relative min-h-0 flex-1 overflow-hidden rounded-lg border">
      <DataTable table={table} store={store} />
    </div>
    <div className="shrink-0">{/* notes, errors */}</div>
  </div>
</Popup>
```

## DataTable over in-memory rows

`DataTable` and `useTable` are store-bound. For rows with no DataSource (query results, data pulled
from an API), load them into a transient local store:

```typescript
import { useEffect, useId } from 'react';
import { useStore } from '@wayvo-ai/core/client';
import { useDisposeStoreOnUnmount } from '@wayvo-ai/core/hooks';
import { type Attribute, DefaultAttribute } from '@wayvo-ai/core/common';
import { DataTable, DataTableCell, HeaderCell, rowSelectionColumnDef, useTable } from '@wayvo-ai/core/ui/components';

// One store per rendered table: with a fixed name two instances on one page share a store, and
// the first table shows the second one's rows. Attributes are keyed by datasourceId, so the alias
// alone is not enough: name both from useId().
const id = useId();
const store = useStore<Row>({
  datasourceId: `adhoc-rows-${id}`, page: 'adhoc', alias: `adhoc-rows-${id}`, displayName: 'Rows',
  limit: 1000, transient: true, localStore: true, autoQuery: false, filterLocally: true, ignorePKDuplicate: true,
});
// Right after useStore: removes this instance's store once its component is gone, so each mount
// does not leave a store in the registry.
useDisposeStoreOnUnmount(store);

useEffect(() => {
  store.setAttributes([
    { ...DefaultAttribute, code: 'id', name: 'ID', type: 'Text', primary: true }, // required: see below
    ...COLUMNS.map((c) => ({ ...DefaultAttribute, code: c.code, name: c.title, type: c.type })),
  ] as Attribute<Row>[]);
  store.clearSync();
  store.processServerResponse(records as Parameters<typeof store.processServerResponse>[0]);
}, [records, store]);
```

The attributes must include a primary-key attribute whose `code` is each row's id field, or
`selectAll` and `useSelectedRowIds` key off the wrong ids.

`useDisposeStoreOnUnmount` is only for a store one component instance creates for itself, named
from `useId()`. Never use it on a store with a fixed name that another page or a later mount
expects to find with its rows, and never call `store.cleanup()` yourself in an effect cleanup
(React's development replay of effects would destroy a store still in use; the hook waits and
checks).

**Multi-row selection lives on the store**, not TanStack's `enableMultiRowSelection` (`useTable`
pins it to `false`): `rowSelectionColumnDef<Row>()` adds the select-all and per-row checkboxes;
read with `useSelectedRowIds(store)`; act with `store.selectAll()`, `store.selectRows(ids)`,
`store.deSelectAll()`, `store.deleteSelectedRecords()`.

## Several buttons, one async handler

Track which action is running, not a boolean, so only the clicked button spins and all are disabled.

```typescript
const [savingStatus, setSavingStatus] = useState<'Draft' | 'Sent' | null>(null);

const handleSave = async (status: 'Draft' | 'Sent') => {
  setSavingStatus(status);
  try {
    await saveAction(status);
  } finally {
    setSavingStatus(null);
  }
};

<Button variant="outline" onClick={() => handleSave('Draft')} disabled={!!savingStatus}>
  {savingStatus === 'Draft' ? <Loader2 className="mr-2 size-4 animate-spin" /> : <Save className="mr-2 size-4" />}
  Save as Draft
</Button>
<Button onClick={() => handleSave('Sent')} disabled={!!savingStatus}>
  {savingStatus === 'Sent' ? <Loader2 className="mr-2 size-4 animate-spin" /> : <Send className="mr-2 size-4" />}
  Save & Send
</Button>
```

## Click-outside with Radix portals

Popovers, selects and combobox lists render in portals outside your container, so a plain
`contains` check closes the editor when an option is clicked. Ignore clicks inside portal content:

```typescript
useEffect(() => {
  if (!isEditing) return;
  function handleClickOutside(e: MouseEvent) {
    const target = e.target as HTMLElement;
    if (containerRef.current?.contains(target)) return;
    if (target.closest('[data-radix-popper-content-wrapper], [role="listbox"], [data-radix-menu-content]')) return;
    handleCancel();
  }
  document.addEventListener('mousedown', handleClickOutside);
  return () => document.removeEventListener('mousedown', handleClickOutside);
}, [isEditing, handleCancel]);
```

## Scrollable regions

Every scrollable region gets
`scrollbar-thin scrollbar-track-transparent scrollbar-thumb-muted-foreground/20 hover:scrollbar-thumb-muted-foreground/40`.

## Tables and dates

- `row.original` holds only the row `id`: render with `DataTableCell`, a styled cell, or a wrapper
  component that calls `useRowValue`. A custom cell wraps its content in `Cell` for the 8px left
  inset. Examples: table-columns-reference.md.
- A calendar date (`yyyy-MM-dd`) is never passed to `new Date()` for display: it shifts a day west of
  UTC. Use the app's helpers in `src/lib/utils.ts` (`formatDateDisplay`, `parseDateLocal`, …;
  date-handling-reference.md).
