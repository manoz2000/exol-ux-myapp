import Link from 'next/link';
import { Button } from '@/components/ui/button';
import { ArrowLeft } from 'lucide-react';
import { headers } from 'next/headers';

export const dynamic = 'force-dynamic';

export default async function NotFound() {
  const h = await headers();
  const pathname = h.get('x-pathname');

  return (
    <div className="flex min-h-screen flex-col items-center justify-center px-4 text-center">
      <div className="mx-auto max-w-md space-y-6">
        <div className="space-y-2">
          <h1 className="font-bold text-9xl text-muted-foreground tracking-tighter">404</h1>
          <h2 className="font-bold text-3xl text-muted-foreground tracking-tight">Page not found</h2>
          <p className="text-muted-foreground">
            {`Sorry, we couldn't find the page you're looking for. It might have been moved or deleted.`}
          </p>
          <p className="text-muted-foreground">{pathname}</p>
        </div>

        <div className="relative h-40 w-full">
          <div className="absolute inset-0 flex items-center justify-center opacity-10">
            {Array.from({ length: 20 }).map((_, i) => {
              const seed = (i + 1) * 7;
              const size = (seed % 10) + 5;
              const top = (seed * 13) % 100;
              const left = (seed * 17) % 100;
              const duration = (seed % 10) + 10;
              return (
                <div
                  // biome-ignore lint/suspicious/noArrayIndexKey: index is fine here
                  key={i}
                  className="absolute rounded-full bg-primary/80"
                  style={{
                    width: `${size}px`,
                    height: `${size}px`,
                    top: `${top}%`,
                    left: `${left}%`,
                    animation: `float ${duration}s linear infinite`,
                  }}
                />
              );
            })}
          </div>
        </div>

        <Button activityId="404-back-home" asChild size="lg" className="gap-2">
          <Link prefetch={false} href="/">
            <ArrowLeft className="h-4 w-4" />
            Back to home
          </Link>
        </Button>
      </div>
    </div>
  );
}
