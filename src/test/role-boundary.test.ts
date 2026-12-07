/* Copyright (c) 2024-present Wayvo Corp. */

import { checkRoleBoundary } from '@wayvo-ai/core/overrides-check';
import { describe, it } from 'vitest';

describe('role data', () => {
  it('is read only through permissions', () => {
    checkRoleBoundary({ root: process.cwd() });
  });
});
