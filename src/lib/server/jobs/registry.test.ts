/* Copyright (c) 2024-present Wayvo Corp. */

import { describe, expect, it, vi } from 'vitest';
import { jobs } from './registry';

vi.mock('@wayvo-ai/core/server', () => ({ hashJobName: () => BigInt(1) }));

describe('jobs', () => {
  it('has unique job names', () => {
    const names = jobs.map((job) => job.name);
    expect(new Set(names).size).toBe(names.length);
  });

  // Core's scheduler parses with cron-parser `strict: true`, which rejects five-field expressions, and keeps
  // retrying instead of running the job. cron-parser is not a dependency of this app, so the field count is
  // pinned here; core's own scheduler tests cover the parse itself.
  it.each(jobs.map((job) => [job.name, job.schedule]))('%s has a six-field schedule', (_name, schedule) => {
    expect(schedule.trim().split(/\s+/)).toHaveLength(6);
  });
});
