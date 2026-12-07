/* Copyright (c) 2024-present Wayvo Corp. */

import { redirect } from '@wayvo-ai/core/server';

interface PageProps {
  params: Promise<{ connectionId: string }>;
}

// Each connection section owns its own route; the bare id lands on the default one (core does the same).
export default async function Page({ params }: PageProps) {
  const { connectionId } = await params;
  redirect(`/flow/connections/${connectionId}/streams`);
}
