/* Copyright (c) 2024-present Wayvo Corp. */

import { resolveFilterableToolOptions } from '@wayvo-ai/core/ai';
import { DomainsPage } from '@wayvo-ai/core/ui/command-center';
import { commandCenter } from '../../[domainSlug]/[[...id]]/server/agents';
import { customTools } from '../../[domainSlug]/[[...id]]/server/tools';

export default function Page() {
  const filterableToolOptions = resolveFilterableToolOptions(commandCenter, customTools);
  return <DomainsPage filterableToolOptions={filterableToolOptions} />;
}
