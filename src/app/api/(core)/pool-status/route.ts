import { getPoolStatus } from '@wayvo-ai/core/server';

export async function GET() {
  const status = await getPoolStatus();
  return Response.json(status);
}
