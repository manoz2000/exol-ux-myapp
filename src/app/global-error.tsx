/* Copyright (c) 2024-present Wayvo Corp. */
'use client';

/**
 * Global error boundary for the entire application.
 * This component catches errors that occur in the root layout.
 * It must be a client component and cannot use providers from the root layout.
 */
export default function GlobalError({ error, reset }: { error: Error & { digest?: string }; reset: () => void }) {
  return (
    <html lang="en">
      <body className="flex min-h-screen items-center justify-center bg-gray-50">
        <div className="mx-auto max-w-md px-4 text-center">
          <h1 className="mb-4 font-semibold text-2xl text-gray-900">Something went wrong</h1>
          <p className="mb-6 text-gray-600">An unexpected error occurred. Please try again.</p>
          {error.digest && <p className="mb-4 font-mono text-gray-400 text-xs">Error ID: {error.digest}</p>}
          <button
            type="button"
            onClick={reset}
            className="rounded-md bg-blue-600 px-4 py-2 font-medium text-sm text-white hover:bg-blue-700 focus:outline-none focus:ring-2 focus:ring-blue-500 focus:ring-offset-2"
          >
            Try again
          </button>
        </div>
      </body>
    </html>
  );
}
