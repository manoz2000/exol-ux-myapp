/* Copyright (c) 2024-present Wayvo Corp. */

import { oauthProtectedResourceMetadataRoute } from '@wayvo-ai/core/server/routes';

const { GET, OPTIONS } = oauthProtectedResourceMetadataRoute;

export { GET, OPTIONS };

export const runtime = 'nodejs';
