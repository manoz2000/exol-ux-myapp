/* Copyright (c) 2024-present Wayvo Corp. */

import { oauthOpenIdConfigurationRoute } from '@wayvo-ai/core/server/routes';

const { GET, OPTIONS } = oauthOpenIdConfigurationRoute;

export { GET, OPTIONS };

export const runtime = 'nodejs';
