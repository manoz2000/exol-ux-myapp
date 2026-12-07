import 'server-only';

import type { Session, User } from '@wayvo-ai/core/auth';
import type { ServerConfig } from '@wayvo-ai/core/types';
import { teams } from '../../../components/sidebar/moduleIndex';
import { APP_ACTIONS } from '../actions';
import { APP_AUDIT_EVENTS, APP_AUDIT_TARGETS } from '../audit/events';
import { DataSources } from '../ds/defs';
import { jobs } from '../jobs/registry';
import { metrics } from '../metrics';
import relayStateProcessors from './relay-state-processors';
import { APP_FLAGS } from './flags';
import { APP_PROFILE_OPTIONS } from './profile-options';
import { P } from '@/lib/common/permissions';

export function validateAccess(_: { session: Session; headers: Headers }): void {
  // const customerNameHeader = headers.get('x-customer-name');
  // if (customerNameHeader) {
  //   validateCustomerAccess(session, customerNameHeader);
  //   session.user.customerName = customerNameHeader;
  // }
}

export function validateProfileUpdate(_key: string, _value: string | boolean | undefined, _user: User): void {
  // if (key === 'customerName') {
  //   const roles = rolesByCustomer[value as keyof typeof rolesByCustomer];
  //   if (!roles.some((role) => user.roles.includes(role))) {
  //     throw new Error('User is not authorized to update customer information');
  //   }
  // }
}

const serverConfig: ServerConfig = {
  permissions: [P],
  validateAccess,
  validateProfileUpdate,
  teams,
  dataSources: DataSources,
  jobs,
  metrics,
  chatAgents: {},
  relayStateProcessors,
  actions: APP_ACTIONS,
  newUserEmailSubject: 'Welcome to ExolUX',
  newUserEmailSubjectInternal: 'Welcome to ExolUX',
  // Chat models through OpenRouter (one key, OPENROUTER_API_KEY, read on the first AI request): Claude Haiku 5.5
  // for the chat, titles and extraction, Claude Sonnet 5.5 for memory. `defaultConfigureModels` is the direct
  // Anthropic/OpenAI wiring if a deployment prefers vendor keys.
  configureModelRegistry: async () => {
    const { configureOpenRouterModels } = await import('@wayvo-ai/core/ai');
    configureOpenRouterModels({ appName: 'ExolUX' });
  },
  // Administrator-managed AI connections and models at /admin/integrations/ai-models (core
  // docs/consumer-setup/ai-models.md). The OpenRouter registry above keeps serving until an administrator
  // activates the managed configuration there, and is the rollback target after.
  managedAiModels: true,
  // The same agent and custom tools the chat route runs, for the model-eval runner (core
  // docs/consumer-setup/cc-model-evals.md). Lazy: it pulls the agent and the models into the graph.
  commandCenterRuntime: async () => {
    const [{ commandCenter }, { customTools }] = await Promise.all([
      import('../../../app/(secure)/(cc)/command-center/[domainSlug]/[[...id]]/server/agents'),
      import('../../../app/(secure)/(cc)/command-center/[domainSlug]/[[...id]]/server/tools'),
    ]);
    return { commandCenter, tools: customTools };
  },
  flags: APP_FLAGS,
  profileOptions: APP_PROFILE_OPTIONS,
  languages: ['en', 'es', 'de', 'fr', 'ja'],
  // Single-tenant: Exol is the only organization.
  audit: { tenancy: 'single', events: APP_AUDIT_EVENTS, targets: APP_AUDIT_TARGETS },
};

export default serverConfig;
