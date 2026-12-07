# Forecast Page Restructuring — Implementation Plan

## Overview

Restructure the forecast page to follow a supply chain planner's mental model: **understand first -> decide -> review -> approve -> continue**. This involves reorganizing existing content, adding two new components (Attention Banner + Step Approval Section), modifying the ReviewPanel props/behavior, and lifting review item state to the page level.

---

## Architecture Decision: State Lifting

The most consequential design decision is how to share review item state between the Attention Banner, ReviewPanel, and Step Approval Section.

**Chosen approach: Lift review item state to `page-content.tsx`.**

Rationale:
- The Attention Banner needs to read draft/resolved counts to determine which variant to render.
- The Step Approval Section needs to know when all items are resolved.
- The "fast path" (Approve All & Continue) requires calling ReviewPanel's batch approve from outside the panel.
- Having a single source of truth in the page eliminates synchronization bugs.

The lifted state will be:
```ts
const [reviewItemsState, setReviewItemsState] = useState<ReviewItem[]>(initialItems);
```

ReviewPanel will receive `items`, `onItemsChange`, and stop managing its own `useState(initialItems)`. Instead, it will call `onItemsChange(updatedItems)` whenever it mutates items.

---

## File-by-File Implementation Plan

### Phase 1: State Lifting and ReviewPanel Refactoring

#### 1. `/src/app/(secure)/ops/supply-chain/components/review-panel.tsx`

**Goal**: Convert from internally-managed state to externally-controlled state. Add collapse support.

**Changes**:

1. **Update the Props interface**:
```ts
interface Props {
  agentName: string;
  items: ReviewItem[];                    // was: initialItems
  onItemsChange: (items: ReviewItem[]) => void;  // NEW: external state callback
  showDefer?: boolean;
  collapsed?: boolean;                    // NEW: controlled collapse state
  onToggleCollapse?: () => void;          // NEW: collapse toggle callback
  stepId?: string | null;                 // NEW: for context (not used directly by panel)
}
```

2. **Remove `useState(initialItems)`**:
   - Replace all `setItems(...)` calls with `onItemsChange(...)` calls.
   - The `items` prop is now the source of truth.
   - The `updateItem` helper becomes:
     ```ts
     const updateItem = useCallback((id: string, updates: Partial<ReviewItem>) => {
       onItemsChange(items.map((item) => (item.id === id ? { ...item, ...updates } : item)));
     }, [items, onItemsChange]);
     ```

3. **Remove `onContinue` and `onViewDashboard` props** (moved to Step Approval Section).

4. **Add collapsed rendering mode**:
   - When `collapsed === true`, render a minimal strip:
     ```tsx
     <button onClick={onToggleCollapse} className="flex w-full items-center gap-3 rounded-lg border bg-card px-4 py-3">
       <ChevronRight className="h-4 w-4" />
       <span className="font-medium text-sm">Review Panel</span>
       <span className="text-muted-foreground text-sm">({items.length} items)</span>
       {pendingCount > 0 && (
         <Badge variant="secondary">{pendingCount} pending</Badge>
       )}
     </button>
     ```
   - When `collapsed === false`, render the full panel (existing UI) with a collapse button at the top.

5. **Modify ReviewCompleteSummary usage**:
   - When `allResolved`, still show `ReviewCompleteSummary` but **without** the action buttons.
   - Pass `onContinue={undefined}` and `onViewDashboard={undefined}` (those buttons move to Step Approval Section).

6. **Keep `handleApproveAll` logic** (only approves items, does NOT trigger step approval). But now it calls `onItemsChange(...)` instead of `setItems(...)`.

7. **Export `isPersistedItem`** as a named export so page-content.tsx can reuse it for its own batch approve logic.

---

#### 2. `/src/app/(secure)/ops/supply-chain/components/review-complete-summary.tsx`

**Goal**: Remove action buttons when not provided (moved to Step Approval Section).

**Changes**:

1. The `onContinue` and `onViewDashboard` props are already optional. When neither is provided, the actions `<div>` at lines 109-122 simply won't render (both conditions are falsy). No code change needed here beyond ensuring ReviewPanel stops passing these props.
2. No other changes -- the stats display is reused as-is.

---

### Phase 2: New Components

#### 3. `/src/app/(secure)/ops/supply-chain/components/attention-banner.tsx` (NEW FILE)

**Goal**: Bridge between the dashboard section and the review section. Dynamic content based on review state.

**Props**:
```ts
interface AttentionBannerProps {
  items: ReviewItem[];
  stepId: string | null;
  stepStatus: 'pending_approval' | 'queued' | 'succeeded' | null;
  onExpandReview: () => void;            // scroll to / expand ReviewPanel
  onApproveAllAndContinue: () => void;   // fast path
  onApproveStepAndContinue: () => void;  // step-level approval only
  isApproving?: boolean;                 // loading state
}
```

**State machine** (5 variants):

| Condition | Left Content | Left Button | Right Button |
|---|---|---|---|
| `pendingCount > 0 && reviewedCount === 0` | "{total} items ready for review. {memoryCount} with memories. {flaggedCount} flagged." | `[Review Items ▼]` | `[Approve All & Continue ->]` |
| `pendingCount > 0 && reviewedCount > 0` | "{reviewedCount} of {total} reviewed. {pendingCount} remaining." | `[Review Items ▼]` | `[Approve Remaining & Continue ->]` |
| `pendingCount === 0 && stepStatus === 'pending_approval'` | "All {total} items reviewed. Ready for step approval." | `[View Review Details ▼]` | `[Approve Step & Continue ->]` |
| `pendingCount === 0 && stepStatus === 'succeeded'` | "All {total} items reviewed. Step approved." | `[View Review Details ▼]` | `[Continue to Procurement ->]` |
| `stepStatus === 'succeeded'` (completed run) | "Review Complete — {approved} approved, {edited} edited, {rejected} rejected" | (none) | (none) |

**Flagged item detection**:
```ts
function isFlagged(item: ReviewItem): boolean {
  const metrics = item.originalData?.metrics as { mape?: number; r2?: number } | undefined;
  return (metrics?.mape ?? 0) > 12 || (metrics?.r2 ?? 1) < 0.3;
}
```

**Memory count**:
```ts
const memoryCount = items.filter(i => (i.memoryAttributions?.length ?? 0) > 0).length;
```

**Styling**: Use a card with amber/blue accent border. Reference `in-context-approval-banner.tsx` for the collapsible pattern styling. The banner should be visually prominent -- use `border-2` and a subtle background color.

**"Approve All & Continue" confirmation dialog**: Use `confirmWithUser` from `@wayvo-ai/core/ui` (same import as `step-approval-card.tsx` line 12):
```ts
import { confirmWithUser, showSuccess } from '@wayvo-ai/core/ui';

const confirmed = await confirmWithUser({
  title: 'Approve All & Continue',
  content: `This will:\n\n• Approve ${pendingCount} remaining review items\n• Approve the Forecast step and trigger the supply chain cascade\n• Downstream agents (Procurement, Regulatory, Manufacturing, Logistics, Service) will begin processing\n\nProceed?`,
});
if (!confirmed) return;
onApproveAllAndContinue();
```

---

#### 4. `/src/app/(secure)/ops/supply-chain/components/step-approval-section.tsx` (NEW FILE)

**Goal**: Appears below ReviewPanel only when all review items are resolved. Provides the Level 2 "Approve Step & Trigger Cascade" button.

**Props**:
```ts
interface StepApprovalSectionProps {
  items: ReviewItem[];
  stepId: string | null;
  stepStatus: 'pending_approval' | 'queued' | 'succeeded' | null;
  onStepApproved: () => void;  // callback after step approval succeeds
}
```

**Render condition**: Only renders when `items.length > 0 && items.every(i => i.status !== 'draft') && stepId != null`.

**Content sections**:

1. **Summary row**: Reuse the same stat-counting logic from `review-complete-summary.tsx`:
   ```ts
   const approved = items.filter(i => i.status === 'approved').length;
   const edited = items.filter(i => i.status === 'edited').length;
   const rejected = items.filter(i => i.status === 'rejected').length;
   ```
   Display as badges/chips: "12 approved", "2 edited", "1 rejected".

2. **Memory Impact card**:
   - New memories created: `items.filter(i => i.status === 'edited' && i.correctionReason).length`
   - Existing reinforced: `items.filter(i => i.status === 'approved' && i.memoryAttributions?.length).length`
   - Edit rate: `(edited / total * 100).toFixed(0)%`

3. **Cascade Preview card**:
   - Static list of downstream agents: Procurement, Regulatory, Manufacturing, Logistics, Service.
   - Note: "{rejected} items excluded from cascade input" if rejected > 0.
   - Note: "The `sc_forecast_validated` event will fire, triggering all downstream supply chain agents."

4. **Action button**:
   ```ts
   const approveMutation = useMutation('approveStep', {
     invalidateOnSuccess: ['getSupplyChainPendingApproval', 'getSupplyChainOverview', 'getOpsDashboardStats'],
     invalidateStoresOnSuccess: ['OpsMissionSteps'],
   });
   ```
   Button text: "Approve Step & Trigger Cascade"
   On click: call `approveMutation(stepId)` then `onStepApproved()`.
   Uses `confirmWithUser` before executing.

5. **Post-approval state** (when `stepStatus === 'queued' || stepStatus === 'succeeded'`):
   - Replace the action button with a green success banner: "Step approved. Cascade triggered."
   - Show "Continue to Procurement" link that navigates to `/ops/supply-chain/procurement`.

---

### Phase 3: Page-Level Orchestration

#### 5. `/src/app/(secure)/ops/supply-chain/forecast/page-content.tsx`

**Goal**: Orchestrate all components, manage lifted state, wire up the two-level approval flow.

**New imports**:
```ts
import { useState, useEffect, useMemo, useCallback } from 'react';
import { confirmWithUser, showSuccess } from '@wayvo-ai/core/ui';
import { invalidateQuery } from '@wayvo-ai/core/client';
import { useMutation } from '@/lib/core/client/useQuery';
import AttentionBanner from '../components/attention-banner';
import StepApprovalSection from '../components/step-approval-section';
import { isPersistedItem } from '../components/review-panel';
```

**New state variables** (add after existing state/queries):
```ts
const [reviewItemsState, setReviewItemsState] = useState<ReviewItem[]>([]);
const [reviewCollapsed, setReviewCollapsed] = useState(true);  // collapsed by default
const [isApproving, setIsApproving] = useState(false);
```

**Sync reviewItems -> reviewItemsState**:
```ts
useEffect(() => {
  setReviewItemsState(reviewItems);
}, [reviewItems]);
```

**Derive stepStatus**:
```ts
const stepStatus = useMemo(() => {
  if (!approvalStepId) return null;
  const steps = pendingResult.status === 'success' ? (pendingResult.data as PendingStepApproval[]) : null;
  if (!steps || !Array.isArray(steps)) return null;
  const gate = steps.find((s) => s.kind === 'sc_approve_forecast');
  // If the step appears in pending results, it's still pending_approval
  if (gate) return 'pending_approval' as const;
  // If we have a stepId but it's not in pending, it was already approved
  return 'succeeded' as const;
}, [approvalStepId, pendingResult]);
```

**Mutations for page-level batch approve**:
```ts
const updateItemStatus = useMutation('updateReviewItemStatus' as never);
const createAction = useMutation('createReviewAction' as never);
const approveStepMutation = useMutation('approveStep', {
  invalidateOnSuccess: ['getSupplyChainPendingApproval', 'getSupplyChainOverview', 'getOpsDashboardStats'],
  invalidateStoresOnSuccess: ['OpsMissionSteps'],
});
```

**handleBatchApproveAll** (Level 1 only):
```ts
const handleBatchApproveAll = useCallback(async () => {
  const draftItems = reviewItemsState.filter((i) => i.status === 'draft');
  // Optimistic update
  setReviewItemsState((prev) =>
    prev.map((item) => (item.status === 'draft' ? { ...item, status: 'approved' as const } : item))
  );
  // Persist
  for (const item of draftItems) {
    if (isPersistedItem(item.id)) {
      (updateItemStatus as (...args: unknown[]) => Promise<unknown>)(item.id, 'approved').catch(() => {
        // Revert on error
        setReviewItemsState((prev) =>
          prev.map((i) => (i.id === item.id ? { ...i, status: 'draft' as const } : i))
        );
      });
      (createAction as (...args: unknown[]) => Promise<unknown>)({
        itemId: item.id,
        action: 'approve',
      }).catch(() => {});
    }
  }
}, [reviewItemsState, updateItemStatus, createAction]);
```

**handleApproveAllAndContinue** (Fast Path = Level 1 + Level 2):
```ts
const handleApproveAllAndContinue = useCallback(async () => {
  if (!approvalStepId) return;
  setIsApproving(true);
  try {
    // Level 1: batch approve remaining items
    await handleBatchApproveAll();
    // Small delay to let optimistic updates settle before step approval reads DB
    // Level 2: approve step
    await (approveStepMutation as (...args: unknown[]) => Promise<unknown>)(approvalStepId);
    showSuccess('Forecast step approved. Cascade triggered.');
    invalidateQuery('getSupplyChainPendingApproval');
    invalidateQuery('getSupplyChainOverview');
  } catch {
    // Error shown by useMutation
  } finally {
    setIsApproving(false);
  }
}, [approvalStepId, handleBatchApproveAll, approveStepMutation]);
```

**handleApproveStep** (Level 2 only, for Step Approval Section):
```ts
const handleApproveStep = useCallback(async () => {
  if (!approvalStepId) return;
  setIsApproving(true);
  try {
    await (approveStepMutation as (...args: unknown[]) => Promise<unknown>)(approvalStepId);
    showSuccess('Forecast step approved. Cascade triggered.');
    invalidateQuery('getSupplyChainPendingApproval');
    invalidateQuery('getSupplyChainOverview');
  } catch {
    // Error shown by useMutation
  } finally {
    setIsApproving(false);
  }
}, [approvalStepId, approveStepMutation]);
```

**Updated JSX layout** (replace the current return statement content):
```tsx
return (
  <div className="scrollbar-thin scrollbar-track-transparent scrollbar-thumb-muted-foreground/20 flex h-full flex-col gap-6 overflow-auto p-6">
    {/* ═══ SECTION 1: Situation Awareness (existing dashboard, unchanged) ═══ */}
    
    {/* Header */}
    <div className="flex items-center justify-between">
      {/* ... existing header code ... */}
    </div>

    {/* AI Narrative Summary */}
    <NarrativeSummary summary={data.narrativeSummary} agentName="Forecast" />

    {/* Forecast Chart */}
    <Card>
      {/* ... existing chart code ... */}
    </Card>

    {/* Model Comparison */}
    <div className="grid grid-cols-2 gap-4">
      {/* ... existing model comparison code ... */}
    </div>

    {/* Site Breakdown */}
    <div>
      {/* ... existing site breakdown code ... */}
    </div>

    {/* Per-Product Summary Table */}
    <div>
      {/* ... existing table code ... */}
    </div>

    {/* ═══ SECTION 2: Attention Banner (NEW) ═══ */}
    {!dbReviewLoading && reviewItemsState.length > 0 && (
      <AttentionBanner
        items={reviewItemsState}
        stepId={approvalStepId}
        stepStatus={stepStatus}
        onExpandReview={() => setReviewCollapsed(false)}
        onApproveAllAndContinue={handleApproveAllAndContinue}
        onApproveStepAndContinue={handleApproveStep}
        isApproving={isApproving}
      />
    )}

    {/* ═══ SECTION 3: Review Panel (collapsed by default) ═══ */}
    {dbReviewLoading ? (
      <div className="flex items-center justify-center py-8">
        <Loader2 className="h-6 w-6 animate-spin text-muted-foreground" />
      </div>
    ) : (
      <ReviewPanel
        key={approvalStepId ?? 'fixtures'}
        agentName="Forecast"
        items={reviewItemsState}
        onItemsChange={setReviewItemsState}
        collapsed={reviewCollapsed}
        onToggleCollapse={() => setReviewCollapsed((prev) => !prev)}
      />
    )}

    {/* ═══ SECTION 4: Step Approval Section (NEW) ═══ */}
    <StepApprovalSection
      items={reviewItemsState}
      stepId={approvalStepId}
      stepStatus={stepStatus}
      onStepApproved={() => {
        invalidateQuery('getSupplyChainPendingApproval');
        invalidateQuery('getSupplyChainOverview');
      }}
    />
  </div>
);
```

---

### Phase 4: Item Ordering in ReviewPanel

#### 6. `/src/app/(secure)/ops/supply-chain/components/review-panel.tsx` (additional change)

**Goal**: Sort items so flagged items appear first, then memory items, then everything else.

Add a `useMemo` for sorted items at the top of the component:

```ts
const sortedItems = useMemo(() => {
  return [...items].sort((a, b) => {
    const aFlagged = isFlaggedItem(a);
    const bFlagged = isFlaggedItem(b);
    const aMemory = (a.memoryAttributions?.length ?? 0) > 0;
    const bMemory = (b.memoryAttributions?.length ?? 0) > 0;
    
    // Flagged first
    if (aFlagged && !bFlagged) return -1;
    if (!aFlagged && bFlagged) return 1;
    // Then memory items
    if (aMemory && !bMemory) return -1;
    if (!aMemory && bMemory) return 1;
    return 0;
  });
}, [items]);

function isFlaggedItem(item: ReviewItem): boolean {
  const metrics = item.originalData?.metrics as { mape?: number; r2?: number } | undefined;
  return (metrics?.mape ?? 0) > 12 || (metrics?.r2 ?? 1) < 0.3;
}
```

Use `sortedItems` instead of `items` in the render loop. Add visual indicators in the item header:
- Flagged items: small lightning bolt icon + "High MAPE" or "Low R²" badge in red
- Memory items already have the brain badge (lines 417-422)

---

### Phase 5: Bug Fixes

#### 7. Country Badge Bug

**File**: `/src/app/(secure)/ops/supply-chain/run-output-mappers.ts`

The `siteIdToCountry()` function at line 172-178 correctly maps based on site_id keywords. The fixture data in `phase2-fixtures.ts` also has correct country codes ("US", "MX", "MY").

The bug likely occurs in run-scoped data when the ML service returns `site_id` values that use different naming conventions (e.g., lowercase or abbreviated forms that don't match "TIJUANA" or "PENANG").

**Fix**: Strengthen `siteIdToCountry` to also check `site_name` and add more patterns:

```ts
function siteIdToCountry(siteId: string, siteName?: string): string {
  if (!siteId && !siteName) return 'US';
  const u = ((siteId ?? '') + ' ' + (siteName ?? '')).toUpperCase();
  if (u.includes('TIJUANA') || u.includes('_MX') || u.includes('MEXICO')) return 'MX';
  if (u.includes('PENANG') || u.includes('_MY') || u.includes('MALAYSIA')) return 'MY';
  if (u.includes('IRVINE') || u.includes('_CA') || u.endsWith('_US')) return 'US';
  return 'US';
}
```

Update the call site in `stepOutputToForecastData` (line 225):
```ts
country: siteIdToCountry(siteId, str(first?.site_name)),
```

#### 8. Total Units Aggregation

**File**: `/src/app/(secure)/ops/supply-chain/forecast/page-content.tsx` (line 207)

Current: `const totalUnits = data.series.reduce((s, f) => s + f.total, 0)` sums all series.

In fixture mode (5 non-site-scoped series): 108800 + 87700 + 37500 + 18200 + 19870 = 272,070.

In run-scoped mode (15 site-scoped series): each product appears 3 times (one per site), so the sum is naturally different and represents actual total demand across all sites.

**Verify**: The 293,070 figure is likely correct for run-scoped data. The discrepancy with fixtures is because fixtures are product-level aggregates, not site-level. No bug here unless the fixture totals are supposed to match site-level sums. If the fixture data should be site-scoped too, update `phase2-fixtures.ts` to have 15 series instead of 5.

#### 9. Work Orders Count

**File**: `/src/app/(secure)/ops/supply-chain/actions.ts` (lines 411-418)

Potential issue: site_id key mismatch between forecast and manufacturing step outputs.

**Fix**: Normalize keys when building the Map:
```ts
const workOrdersBySite = new Map(
  mfgData.sites.map((s) => [s.siteId.toUpperCase(), s.workOrders])
);
for (const site of data.sites) {
  site.workOrders = workOrdersBySite.get(site.siteId.toUpperCase()) ?? 0;
}
```

---

## Implementation Sequence

1. **Phase 1** (prerequisite for everything): Refactor ReviewPanel to accept external state + collapse.
   - Modify `review-panel.tsx` -- externalize state, add collapse support, export `isPersistedItem`
   - Verify `review-complete-summary.tsx` gracefully handles missing action props (already does)
   
2. **Phase 2a**: Create `attention-banner.tsx` (NEW).

3. **Phase 2b**: Create `step-approval-section.tsx` (NEW, can be developed in parallel with 2a).

4. **Phase 3**: Update `page-content.tsx` -- lift state, add new components, wire approval flow.

5. **Phase 4**: Add item ordering in `review-panel.tsx`.

6. **Phase 5**: Bug fixes (can be done in parallel with any phase).

---

## Dependency Graph

```
review-panel.tsx refactor (Phase 1)
    |
    +---> attention-banner.tsx (Phase 2a) ----+
    |                                          |
    +---> step-approval-section.tsx (Phase 2b) +---> page-content.tsx (Phase 3)
    |                                          |
    +---> review-complete-summary.tsx (Phase 1) +

item ordering (Phase 4) -- after Phase 1
bug fixes (Phase 5) -- independent
```

---

## Key Imports and Patterns to Follow

**Step approval mutation** (reference: `step-approval-card.tsx` line 68):
```ts
const approveMutation = useMutation('approveStep', {
  invalidateOnSuccess: ['getSupplyChainPendingApproval', 'getSupplyChainOverview', 'getOpsDashboardStats'],
  invalidateStoresOnSuccess: ['OpsMissionSteps'],
});
```

**Confirmation dialog** (reference: `step-approval-card.tsx` line 12):
```ts
import { confirmWithUser, showSuccess } from '@wayvo-ai/core/ui';
```

**Query invalidation** (reference: `in-context-approval-banner.tsx` line 12):
```ts
import { invalidateQuery } from '@wayvo-ai/core/client';
```

**Persisted item check** (reference: `review-panel.tsx` line 72):
```ts
export function isPersistedItem(id: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
}
```

---

## Potential Challenges

1. **Race condition on fast path**: Batch approving items and then immediately approving the step could create a timing issue if the step approval reads item statuses from the DB before the batch writes complete. Mitigation: use `await Promise.all()` for all batch mutations before calling approveStep, or accept that the step worker reads the latest DB state when it actually executes (which happens asynchronously).

2. **ReviewPanel key prop**: Currently `key={approvalStepId ?? 'fixtures'}` forces remount on step ID change. With lifted state, the key is still useful for resetting internal UI state (expandedId, editingId, etc.) when switching runs. The page-level `useEffect` syncs data, while the key resets UI.

3. **Optimistic updates vs. server state**: The current code does optimistic UI updates (immediately mark items as approved in state) with fire-and-forget server calls. On error, it reverts individual items. This pattern must be preserved in the lifted state.

4. **Step status after approval**: After calling `approveStep`, the step transitions `pending_approval -> queued`. The step worker then picks it up and transitions `queued -> running -> succeeded`. The UI should show "Queued..." then update when `getSupplyChainPendingApproval` refetches and no longer includes the step.

---

## Summary: Files to Create

| File | Est. Lines | Purpose |
|---|---|---|
| `components/attention-banner.tsx` | ~160 | Dynamic bridge banner between dashboard and review |
| `components/step-approval-section.tsx` | ~220 | Level 2 approval with cascade preview |

## Summary: Files to Modify

| File | Nature of Change |
|---|---|
| `components/review-panel.tsx` | Externalize state (`items`+`onItemsChange`), add `collapsed`/`onToggleCollapse`, add item ordering, export `isPersistedItem`, remove `onContinue`/`onViewDashboard` |
| `forecast/page-content.tsx` | Lift review state, add Attention Banner + Step Approval Section, wire two-level approval flow, reorder JSX layout |
| `run-output-mappers.ts` | Fix `siteIdToCountry()` to accept siteName parameter for more robust country detection |
| `actions.ts` | Normalize siteId keys when merging work order counts from manufacturing step |
