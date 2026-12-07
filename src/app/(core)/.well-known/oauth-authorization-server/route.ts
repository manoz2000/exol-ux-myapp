/* Copyright (c) 2024-present Wayvo Corp. */

import { oauthAuthorizationServerMetadataRoute } from '@wayvo-ai/core/server/routes';

const { GET, OPTIONS } = oauthAuthorizationServerMetadataRoute;

export { GET, OPTIONS };

export const runtime = 'nodejs';
