/* Copyright (c) 2024-present Wayvo Corp. */

export async function register() {
  if (process.env.NEXT_RUNTIME === 'nodejs') {
    // Next's node-environment bootstrap (patch-error-inspect.ts) overwrites
    // Error.prepareStackTrace with a deliberately un-sourcemapped version, and
    // Node applies --enable-source-maps to err.stack only when no override is
    // installed. pino serializes err.stack — not util.inspect, which is the
    // only path Next maps — so without this the shipped .map files never reach
    // the error logs. Instrumentation runs after Next's patch, so deleting the
    // override here restores Node's own source-mapped stack preparation.
    const errorCtor = Error as { prepareStackTrace?: unknown };
    if (process.sourceMapsEnabled && errorCtor.prepareStackTrace) {
      delete errorCtor.prepareStackTrace;
    }

    const { installCoreOomRecorder } = await import('@wayvo-ai/core/server/boot/oom-recorder');
    await installCoreOomRecorder();

    const { registerCoreInstrumentation } = await import('@wayvo-ai/core/server/boot/instrumentation');
    await registerCoreInstrumentation();
  }
}

export async function onRequestError(err: Error, request: { path: string; method: string }): Promise<void> {
  const { onCoreRequestError } = await import('@wayvo-ai/core/server/boot/instrumentation');
  await onCoreRequestError(err, request);
}
