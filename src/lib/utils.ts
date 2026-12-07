import { clsx, type ClassValue } from 'clsx';
import { twMerge } from 'tailwind-merge';

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}

/**
 * Parse a date string or Date object as a calendar date (no timezone shifting).
 * Uses UTC date parts so that "2026-02-05" or UTC midnight always display as Feb 5, 2026.
 * Prevents the off-by-one-day bug when parsing ISO date strings or Date objects from the server.
 *
 * @param dateValue - Date string (YYYY-MM-DD or YYYY-MM-DDTHH:mm:ss.sssZ) or Date object
 * @returns Date object at local midnight for that calendar date (for formatting)
 */
export function parseDateLocal(dateValue: string | Date): Date {
  // Handle Date objects (e.g. from JSON/serialization): use UTC date parts so UTC midnight shows as the same calendar day
  if (dateValue instanceof Date) {
    const y = dateValue.getUTCFullYear();
    const m = dateValue.getUTCMonth();
    const d = dateValue.getUTCDate();
    if (Number.isNaN(dateValue.getTime())) return dateValue;
    return new Date(y, m, d);
  }
  // Parse string: YYYY-MM-DD or YYYY-MM-DDTHH:mm:ss.sssZ (day may be "05" or "05T00...")
  const parts = dateValue.split('-');
  const year = Number(parts[0]);
  const month = Number(parts[1]);
  const day = Number.parseInt(parts[2] ?? '0', 10);
  if (parts.length < 3 || Number.isNaN(year) || Number.isNaN(month) || Number.isNaN(day)) {
    return new Date(Number.NaN);
  }
  return new Date(year, month - 1, day); // month is 0-indexed
}

/**
 * Format a date for display without timezone issues.
 * Uses parseDateLocal internally to prevent date shifting.
 *
 * @param dateValue - Date string (YYYY-MM-DD) or Date object
 * @param options - Intl.DateTimeFormat options (default: 'MMM dd, yyyy')
 * @returns Formatted date string
 */
export function formatDateDisplay(
  dateValue: string | Date | null | undefined,
  options: Intl.DateTimeFormatOptions = { month: 'short', day: 'numeric', year: 'numeric' },
): string {
  if (!dateValue) return '—';
  try {
    const date = parseDateLocal(dateValue);
    if (Number.isNaN(date.getTime())) return '—';
    return date.toLocaleDateString('en-US', options ?? { month: 'short', day: 'numeric', year: 'numeric' });
  } catch {
    return String(dateValue);
  }
}

/**
 * Format a date for display in long format (e.g., "May 11, 2025").
 */
export function formatDateLong(dateValue: string | Date | null | undefined): string {
  return formatDateDisplay(dateValue, { month: 'long', day: 'numeric', year: 'numeric' });
}

/**
 * Format a date for display in short format (e.g., "05/11/2025").
 */
export function formatDateShort(dateValue: string | Date | null | undefined): string {
  return formatDateDisplay(dateValue, { month: '2-digit', day: '2-digit', year: 'numeric' });
}

/**
 * Format a date for display showing only month and year (e.g., "May 2025").
 */
export function formatMonthYear(dateValue: string | Date | null | undefined): string {
  return formatDateDisplay(dateValue, { month: 'short', year: 'numeric' });
}
