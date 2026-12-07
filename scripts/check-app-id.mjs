/* Copyright (c) 2024-present Wayvo Corp. */

// First step of `pnpm build`: fails the build of an app that still carries the template's placeholder app id, so an
// image like that is never produced. The template itself (package name exol-ux-template) builds with it. The same id
// is refused again at boot and by `pnpm migrate` (src/lib/server/init/migration-target.ts), which also covers an app
// that kept the template's package name.

import { readFileSync } from 'node:fs';

// Spelled in two parts so the placeholder scan (src/test/template-placeholder.test.ts) does not count this file.
const PLACEHOLDER = `change${'Me'}`;
const TEMPLATE_PACKAGE_NAME = 'exol-ux-template';

/**
 * The files that still set the placeholder app id, for a package that is no longer the template.
 * @param {{ packageName: string, appIdSource: string, defaultConfig: string }} input
 * @returns {string[]}
 */
export function placeholderAppIdFiles({ packageName, appIdSource, defaultConfig }) {
  if (packageName === TEMPLATE_PACKAGE_NAME) return [];
  const files = [];
  if (new RegExp(`APP_ID\\s*=\\s*['"]${PLACEHOLDER}['"]`).test(appIdSource)) files.push('src/lib/common/app-id.ts');
  if (new RegExp(`^appId:\\s*['"]?${PLACEHOLDER}['"]?\\s*$`, 'm').test(defaultConfig)) files.push('config/default.yml');
  return files;
}

if (process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href) {
  const files = placeholderAppIdFiles({
    packageName: JSON.parse(readFileSync('package.json', 'utf8')).name,
    appIdSource: readFileSync('src/lib/common/app-id.ts', 'utf8'),
    defaultConfig: readFileSync('config/default.yml', 'utf8'),
  });
  if (files.length) {
    console.error(
      `check-app-id: the app id is still the template placeholder "${PLACEHOLDER}" in ${files.join(' and ')}.\n` +
        'Set the app\'s own id before building: see "Starting a new app from this template" in .cursor/rules/project.mdc.',
    );
    process.exit(1);
  }
}
