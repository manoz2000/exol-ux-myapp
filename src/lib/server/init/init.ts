import { initWayvoApp } from '@wayvo-ai/core/server/boot';
import { APP_ID } from '@/lib/common/app-id';
import { assertMigrationTarget } from './migration-target';

/**
 * Refuses to boot with the placeholder app id, or into a schema other than the one the search path names first
 * (./migration-target.ts). Runs once per process as core's `beforeInit`, before core's startup runs migrations. A
 * failure fails the whole init: in production the process exits and the container restarts, so a transient error
 * (one DB connect timing out on a cold start) costs a restart, not a pod that stays unready until its probe gives up.
 */
async function checkMigrationTarget(): Promise<void> {
  const { newClient, releaseQuietly } = await import('@wayvo-ai/core/server');
  const client = await newClient();
  try {
    await assertMigrationTarget(APP_ID, client);
  } finally {
    releaseQuietly(client, false);
  }
}

export async function init() {
  await initWayvoApp({
    beforeInit: checkMigrationTarget,
    loadServerConfig: () => import('./server-config'),
    appDsDefsResolve: require.resolve('../ds/defs'),
    serverConfigResolve: require.resolve('./server-config'),
    onAfterInit: async () => {
      // Core's custom SSE channel authorizers plus this app's read-model channels.
      const { registerAppSSEAuthorizers } = await import('./sse-authorizers');
      registerAppSSEAuthorizers();
    },
  });
}
