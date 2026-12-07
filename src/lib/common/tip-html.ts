/* Copyright (c) 2024-present Wayvo Corp. */

/**
 * Multi-line tooltips for core's `data-tip-html` (pair the result with `data-tip-html` on the element). Core rebuilds
 * the HTML from formatting tags only (`b`, `strong`, `code`, `br`…), so values are never injected; every text piece
 * here is HTML-escaped as well, so a value from a row (`<`, `&`, `*`, backticks) always shows literally.
 *
 * Use it instead of `data-tip-markdown` for tips built from data: core renders a Markdown tip as plain, whitespace-
 * collapsing text unless it detects Markdown syntax, so plain lines run together, and a value's own `*` or backticks
 * would be read as formatting.
 */

/** One piece of a line: plain text, bold text or a code (monospace) value. */
export type TipPiece = string | { bold: string } | { code: string };

/** A line: one piece or several. Null, undefined, false and empty lines are left out. */
export type TipLine = TipPiece | readonly TipPiece[] | null | undefined | false;

const ESCAPES: Record<string, string> = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };

export function escapeTipHtml(text: string): string {
  return text.replace(/[&<>"']/g, (ch) => ESCAPES[ch] ?? ch);
}

function piece(p: TipPiece): string {
  if (typeof p === 'string') return escapeTipHtml(p);
  if ('bold' in p) return `<b>${escapeTipHtml(p.bold)}</b>`;
  return `<code>${escapeTipHtml(p.code)}</code>`;
}

/**
 * The tip's HTML: each line on its own row (`<br>`), pieces escaped. `gap` puts a blank row between lines (for a
 * title and paragraphs); the default is one line per row.
 */
export function tipHtml(lines: readonly TipLine[], { gap = false }: { gap?: boolean } = {}): string {
  const rows = lines
    .filter((line): line is TipPiece | readonly TipPiece[] => line != null && line !== false && line !== '')
    .map((line) => (Array.isArray(line) ? line : [line as TipPiece]).map(piece).join(''))
    .filter((row) => row.length > 0);
  return rows.join(gap ? '<br><br>' : '<br>');
}
