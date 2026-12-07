#!/usr/bin/env node
/* Copyright (c) 2024-present Wayvo Corp. */

/**
 * Refresh third-party agent skills and normalize the skill trees.
 *
 * Layout contract (see AGENTS.md → Cursor Skills):
 *   .agents/skills/<name>   CLI-managed source of truth (`npx skills`), pinned by skills-lock.json
 *   .cursor/skills/<name>   real-directory mirror
 *   .claude/skills/<name>   real-directory mirror
 *
 * `npx skills` symlinks .claude/skills → .agents/skills by default. We do not use symlinks:
 * they are unreadable on a Windows checkout without developer mode, and they flatten into a
 * broken text file (git mode 100644) when a repo is scaffolded by copying a sibling — which is
 * exactly how the skill went silently missing in other Wayvo apps.
 * This script re-materializes both mirrors as plain copies after every update.
 *
 * Usage:
 *   node scripts/sync-skills.mjs            # normalize existing trees only
 *   node scripts/sync-skills.mjs --update   # `npx skills update` first, then normalize
 */

import { execFileSync } from 'node:child_process';
import { cpSync, existsSync, lstatSync, mkdirSync, readdirSync, rmSync } from 'node:fs';
import { join } from 'node:path';

const MIRRORS = ['.cursor/skills', '.claude/skills'];
const SOURCE = '.agents/skills';

const update = process.argv.includes('--update');

if (update) {
  console.info('› npx skills update');
  execFileSync('npx', ['-y', 'skills@latest', 'update', '--yes'], { stdio: 'inherit' });
}

if (!existsSync(SOURCE)) {
  console.info(`no ${SOURCE} directory — nothing to sync`);
  process.exit(0);
}

const skills = readdirSync(SOURCE, { withFileTypes: true })
  .filter((e) => e.isDirectory() || e.isSymbolicLink())
  .map((e) => e.name);

for (const mirror of MIRRORS) {
  mkdirSync(mirror, { recursive: true });

  // 1. refresh every CLI-managed skill into this mirror as a real directory
  for (const name of skills) {
    const dst = join(mirror, name);
    rmSync(dst, { recursive: true, force: true });
    cpSync(join(SOURCE, name), dst, { recursive: true, dereference: true });
  }

  // 2. de-symlink anything else already living in this mirror (our own wayvo-* skills)
  for (const entry of readdirSync(mirror)) {
    const p = join(mirror, entry);
    if (!lstatSync(p).isSymbolicLink()) continue;
    const tmp = `${p}.__real`;
    cpSync(p, tmp, { recursive: true, dereference: true });
    rmSync(p, { force: true });
    execFileSync('mv', [tmp, p]);
  }

  const counts = readdirSync(mirror).length;
  console.info(`✓ ${mirror} — ${counts} skills, 0 symlinks`);
}

console.info(`synced from ${SOURCE}: ${skills.join(', ')}`);
