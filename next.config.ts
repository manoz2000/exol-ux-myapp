import { withDataInspectorSource } from '@wayvo-ai/core/next';
import type { NextConfig } from 'next';
import { ensureDatabaseUrl } from './scripts/database-url.mjs';

// The app database from DB_HOST, DB_NAME, … when they are set (core reads the primary as DATABASE_URL). Next has
// loaded the .env files by the time this file runs.
ensureDatabaseUrl();

/**
 * Security headers following OWASP best practices
 * @see https://owasp.org/www-project-secure-headers/
 */
const securityHeaders = [
  {
    key: 'X-DNS-Prefetch-Control',
    value: 'on',
  },
  {
    key: 'Strict-Transport-Security',
    value: 'max-age=63072000; includeSubDomains; preload',
  },
  {
    key: 'X-XSS-Protection',
    value: '1; mode=block',
  },
  {
    key: 'X-Frame-Options',
    value: 'SAMEORIGIN',
  },
  {
    key: 'X-Content-Type-Options',
    value: 'nosniff',
  },
  {
    key: 'Referrer-Policy',
    value: 'strict-origin-when-cross-origin',
  },
  {
    key: 'Permissions-Policy',
    value: 'camera=(), microphone=(self), geolocation=(self), interest-cohort=()',
  },
];

const allowedOrigins = process.env.ALLOWED_ORIGINS?.split(',');

// @napi-rs/canvas ships one native binding per platform. The image runs on Linux, built on a
// node of the same architecture: usually x64 for GKE (`docker buildx --platform linux/amd64`),
// arm64 for Arm node pools. The build's own arch picks the binding.
const canvasBinding = process.arch === 'x64' ? 'linux-x64-gnu' : 'linux-arm64-gnu';

// Standalone trace: @napi-rs/canvas plus the target platform's binding.
// Scope includes to the canvas package itself — a broad pnpm package glob also
// matches optional platform package symlinks. Turbopack NFT then tries to hash
// those directory symlinks as files and panics ("Is a directory (os error 21)").
const canvasLinuxTracing = [
  './node_modules/@napi-rs/canvas/**',
  `./node_modules/@napi-rs/canvas-${canvasBinding}/**`,
  './node_modules/.pnpm/@napi-rs+canvas@0.1.84/node_modules/@napi-rs/canvas/**',
  `./node_modules/.pnpm/@napi-rs+canvas-${canvasBinding}@0.1.84/**`,
];

// @swc/helpers 0.5.23 (bumped by next 16.3.1) added a "module-sync" export
// condition pointing at esm/*.js. Node 24's CJS loader honors module-sync, so
// at runtime require('@swc/helpers/_/...') resolves to the esm file — but
// Next's build-time tracing resolves without that condition and only copies
// cjs/ into .next/standalone. Result: MODULE_NOT_FOUND at container boot
// (see next.js#93852). Force the whole package into the trace (~1 MB).
// Globs go *through* the @swc/helpers symlinks (trailing /**) — matching a
// directory symlink itself panics Turbopack NFT (see canvas note above).
const swcHelpersTracing = [
  './node_modules/.pnpm/@swc+helpers@*/node_modules/@swc/helpers/**',
  './node_modules/.pnpm/next@*/node_modules/@swc/helpers/**',
];

// Exclude every other platform binding from NFT. Each entry covers the package root and its
// contents (NFT lists the symlink path itself), in the hoisted, .pnpm and nested-optional-dep spots.
const canvasExcludedBindings = [
  'darwin-*',
  'win32-*',
  'android-*',
  'linux-arm-gnueabihf',
  'linux-riscv64-*',
  ...(canvasBinding === 'linux-x64-gnu'
    ? ['linux-arm64-gnu', 'linux-arm64-musl', 'linux-x64-musl']
    : ['linux-x64-*', 'linux-arm64-musl']),
];
const canvasPlatformTracingExcludes = canvasExcludedBindings.flatMap((binding) => {
  const pnpmDir = binding.endsWith('*') ? `@napi-rs+canvas-${binding}` : `@napi-rs+canvas-${binding}@*`;
  return [
    `./node_modules/@napi-rs/canvas-${binding}`,
    `./node_modules/.pnpm/${pnpmDir}`,
    `./node_modules/.pnpm/@napi-rs+canvas@*/node_modules/@napi-rs/canvas-${binding}`,
  ].flatMap((entry) => [entry, `${entry}/**`]);
});

const nextConfig: NextConfig = {
  reactStrictMode: false,
  poweredByHeader: false,
  reactCompiler: true,
  typescript: {
    ignoreBuildErrors: true,
  },
  transpilePackages: ['@wayvo-ai/core'],
  experimental: {
    // Emit .map files for the server bundle so production stacks name source
    // files instead of chunks/NNNN.js. Generation alone is a no-op at runtime:
    // standalone runs `node server.js` (never `next dev`, which is the only
    // path where Next itself passes --enable-source-maps), so the container
    // must also set NODE_OPTIONS=--enable-source-maps — in the deployment's
    // environment, and it must repeat the image's --max-old-space-size=3072
    // since a container env var replaces the image ENV.
    serverSourceMaps: true,
    serverActions: {
      allowedOrigins,
      bodySizeLimit: '50mb',
    },
    proxyClientMaxBodySize: 50 * 1024 * 1024, // 50MB — matches MAX_FILE_SIZE in KB upload route
    // Off: with it on, next dev reloads every open page forever on the first start after any file change (Turbopack's
    // first HMR update is `restart`). Turn back on once vercel/next.js#100291 ships. Costs ~20s on the first page load.
    turbopackFileSystemCacheForDev: false,
    // Off in the Docker build (Dockerfile sets TURBOPACK_BUILD_CACHE=off): .next/cache is discarded
    // with the builder layer, so writing it only adds ~2 minutes.
    turbopackFileSystemCacheForBuild: process.env.TURBOPACK_BUILD_CACHE !== 'off',
    // Optimize barrel file imports for better bundle size and faster builds
    // See: https://vercel.com/blog/how-we-optimized-package-imports-in-next-js
    optimizePackageImports: [
      'lucide-react',
      'framer-motion',
      'recharts',
      'date-fns',
      'date-fns-tz',
      'lodash-es',
      '@radix-ui/react-dialog',
      '@dnd-kit/core',
      '@dnd-kit/sortable',
      '@dnd-kit/utilities',
      'd3',
      'react-syntax-highlighter',
      'zod',
    ],
    // Limit parallel workers to reduce memory usage (was using 45GB+ with 8 workers).
    // 4 workers exhausted a 16GB build machine during "Collecting page data".
    cpus: 2,
  },
  images: {
    remotePatterns: [
      {
        protocol: 'https',
        hostname: 'pluggingly-wreathlike-quintin.ngrok-free.dev',
        pathname: '/srv/sr/orchestrator/media/**',
      },
      {
        protocol: 'https',
        hostname: '*.ngrok.io',
        pathname: '/srv/sr/orchestrator/media/**',
      },
    ],
  },
  productionBrowserSourceMaps: false,
  output: 'standalone',
  serverExternalPackages: [
    'oracledb',
    'sharp',
    'pino',
    'pino-pretty',
    'handlebars',
    'pdf-parse',
    'pdfjs-dist',
    '@napi-rs/canvas',
    '@google-cloud/pubsub',
    'google-auth-library-11',
    // Core's read-only SQL check (Postgres's own parser, WASM): bundled, it cannot find its .wasm.
    'libpg-query',
  ],
  outputFileTracingIncludes: {
    '/(secure)/(cc)/api/command-center/chat': [...canvasLinuxTracing],
    '/(secure)/(cc)/api/command-center/kb/upload': ['./node_modules/pdfjs-dist/legacy/build/pdf.worker.mjs'],
    '/**': ['./email-templates/**', ...swcHelpersTracing],
  },
  outputFileTracingExcludes: {
    '/**': canvasPlatformTracingExcludes,
  },
  // Add security headers to all responses
  async headers() {
    return [
      {
        source: '/(.*)',
        headers: securityHeaders,
      },
    ];
  },
};

export default withDataInspectorSource(nextConfig);
