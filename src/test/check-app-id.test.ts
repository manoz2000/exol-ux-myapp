/* Copyright (c) 2024-present Wayvo Corp. */

import { describe, expect, it } from 'vitest';
import { placeholderAppIdFiles } from '../../scripts/check-app-id.mjs';

// Spelled in two parts so the placeholder scan does not count this file.
const PLACEHOLDER = `change${'Me'}`;
const withPlaceholder = {
  appIdSource: `export const APP_ID = '${PLACEHOLDER}';`,
  defaultConfig: `# comment\nappId: '${PLACEHOLDER}'\ninit:\n`,
};

describe('the build check for the placeholder app id', () => {
  it('lets the template itself build', () => {
    expect(placeholderAppIdFiles({ packageName: 'exol-ux-template', ...withPlaceholder })).toEqual([]);
  });

  it('names both files once the package has its own name', () => {
    expect(placeholderAppIdFiles({ packageName: 'exol-ux-partner-hub', ...withPlaceholder })).toEqual([
      'src/lib/common/app-id.ts',
      'config/default.yml',
    ]);
  });

  it('passes an app with its own id', () => {
    expect(
      placeholderAppIdFiles({
        packageName: 'exol-ux-appointments',
        appIdSource: "export const APP_ID = 'appt';",
        defaultConfig: "appId: 'appt'\n",
      }),
    ).toEqual([]);
  });
});
