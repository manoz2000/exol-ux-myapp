'use client';

import { useEffect } from 'react';

/**
 * Client-side hop to the target app. A server-side redirect() here would make
 * the Next client router fetch the single-use token URL as an RSC payload and
 * then re-navigate to it, consuming the token twice. window.location.replace
 * performs one clean document navigation instead.
 */
export function CrossAppRedirect({ url }: { url: string }) {
  useEffect(() => {
    window.location.replace(url);
  }, [url]);

  return <div className="flex h-64 items-center justify-center text-muted-foreground text-sm">Opening&nbsp;app…</div>;
}
