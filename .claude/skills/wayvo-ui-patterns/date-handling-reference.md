# Date Handling Reference

Why `new Date('2025-05-11')` shows May 10 west of UTC, the three fixes and the red flags:
`.cursor/rules/date-handling.mdc`. This file is the helpers and the patterns that use them.

## Calendar dates vs instants

- A **calendar date** (`yyyy-MM-dd`: a start date, a period end) has no zone. Never convert it:
  parse it with `parseDateLocal` or format it with a helper below.
- An **instant** (a timestamp: `createdAt`, `updatedAt`) is shown in one zone. Core's table, smart
  search, page layout, edit components and fields show it in the session's zone, so the server and
  the browser agree; let them render it rather than `format(parseISO(value))`.

## The app's helpers (`src/lib/utils.ts`)

This repo's own copy; keep using it rather than writing another.

| Function | Output | Use |
|---|---|---|
| `formatDateDisplay(date, options?)` | "Jan 15, 2025" | Default; `options` are `Intl.DateTimeFormat` options |
| `formatDateShort(date)` | "01/15/2025" | Compact |
| `formatDateLong(date)` | "January 15, 2025" | Formal |
| `formatMonthYear(date)` | "Jan 2025" | Periods |
| `parseDateLocal(date)` | `Date` at local midnight | Before any date-fns call |

They accept a string or a `Date` (the database may return either), and the formatters return `—`
for an empty or invalid value. `parseDateLocal` reads a `Date`'s UTC parts, so a UTC-midnight value
keeps its calendar day.

```typescript
import { differenceInDays } from 'date-fns';
import { formatDateDisplay, formatMonthYear, parseDateLocal } from '@/lib/utils';

formatDateDisplay(row.startDate);                                   // "Jan 15, 2025"
formatDateDisplay(row.startDate, { month: 'long', year: 'numeric' }); // "January 2025"
formatMonthYear(row.periodStart);                                   // "Jan 2025"
const daysUntil = differenceInDays(parseDateLocal(row.dueDate), new Date());

// ❌ new Date(row.startDate).toLocaleDateString()   — off by one day west of UTC
// ❌ format(new Date(row.startDate), 'MMM dd, yyyy') — same
```

## Patterns

```typescript
// Compare calendar dates: string comparison is safe for yyyy-MM-dd
const isAfter = endDate > startDate;

// Today as a calendar date, in the user's local zone
// (not new Date().toISOString().slice(0, 10), which is the UTC date and is tomorrow on a US evening)
const now = new Date();
const today = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`;

// In messages and help text
const periodStr = `${formatDateDisplay(periodFrom)} to ${formatDateDisplay(periodTo)}`;
```

Test date code in more than one zone (`TZ=America/Los_Angeles pnpm test --run <file>`): a test that
passes only in UTC hides exactly this bug.
