/* Copyright (c) 2024-present Wayvo Corp. */
'use client';

import { CCPage } from '@wayvo-ai/core/ui/command-center';
import { clientAgentConfigs } from './common/agents';
import { commandCenterGetToolUI } from './cc-chat-registry';

export default function Page({ params }: { params: Promise<{ domainSlug: string; id?: string[] }> }) {
  return <CCPage params={params} getToolUI={commandCenterGetToolUI} chatAgents={clientAgentConfigs} />;
}
