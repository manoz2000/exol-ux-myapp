/* Copyright (c) 2024-present Wayvo Corp. */

import { describe, expect, it } from 'vitest';
import { escapeTipHtml, tipHtml } from './tip-html';

describe('tipHtml', () => {
  it('puts each line on its own row and leaves out empty ones', () => {
    expect(tipHtml(['DM · Damaged', null, false, '', 'HL'])).toBe('DM · Damaged<br>HL');
  });

  it('separates paragraphs with a blank row when asked', () => {
    expect(tipHtml([{ bold: 'Released' }, 'Waiting to be allocated.'], { gap: true })).toBe(
      '<b>Released</b><br><br>Waiting to be allocated.',
    );
  });

  it('builds lines from bold, code and plain pieces', () => {
    expect(tipHtml([['OMS: ', { code: 'RELEASED' }]])).toBe('OMS: <code>RELEASED</code>');
  });

  it('escapes values so they always show literally', () => {
    expect(tipHtml(['Show *ABC* <orders> & `x`'])).toBe('Show *ABC* &lt;orders&gt; &amp; `x`');
    expect(escapeTipHtml(`"a" 'b'`)).toBe('&quot;a&quot; &#39;b&#39;');
  });
});
