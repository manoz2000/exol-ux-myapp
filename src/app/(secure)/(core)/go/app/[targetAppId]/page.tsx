import { CrossAppRedirect } from './redirect-client';

interface Props {
  params: Promise<{ targetAppId: string }>;
  searchParams: Promise<{ path?: string }>;
}

/**
 * Cross-app SSO launch page: mints a single-use login token for the target
 * app (registered in wv_apps via /admin/settings/apps) and hops the browser
 * there, already signed in. See redirect-client.tsx for why the final hop is
 * client-side.
 */
export default async function CrossAppLaunchPage({ params, searchParams }: Props) {
  const { targetAppId } = await params;
  const { path } = await searchParams;
  const { buildCrossAppLaunchUrl } = await import('@wayvo-ai/core/server');
  const url = await buildCrossAppLaunchUrl({ targetAppId, targetPath: path ?? '/' });
  return <CrossAppRedirect url={url} />;
}
