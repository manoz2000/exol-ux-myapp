/* Copyright (c) 2024-present Wayvo Corp. */

// `pnpm dev`: opens the SSH tunnel to the QA databases (see TUNNEL below), then runs `next dev` and, when WAYVO_RS_EMBEDDED=1, the vendored wayvo-rs (Command Center
// embeddings) beside it on 127.0.0.1, the way scripts/docker-entrypoint.sh does in the container.
//
// Off by default, so `pnpm dev` is plain `next dev` unless the flag is set in the environment or a
// .env file. With it on, this needs a Rust toolchain (rustup; wayvo-rs/rust-toolchain.toml pins the
// version). The first run fetches the embedding model (~0.5 GB) and PDFium into wayvo-rs/model and
// wayvo-rs/lib and builds wayvo-rs (a minute or two); later runs rebuild only when its source changed.
// wayvo-rs reads the same DATABASE_URL and KB_BUCKET as the app, and GCS through Application Default
// Credentials (`gcloud auth application-default login`). `pnpm dev:next` skips all of this.
//
// The tunnel opens when DB_PORT or DATALAKE_DB_PORT (or DATABASE_URL) names one of its local ports, so
// a local database on 5432 never starts it; DEV_TUNNEL=1 forces it and DEV_TUNNEL=0 turns it off. It
// needs the gcloud CLI and access to the QA bastion, and is skipped when the ports already answer (a
// tunnel you started yourself).
//
// On Windows gcloud connects with PuTTY's plink instead of OpenSSH. PuTTY keeps its own host-key cache
// and would stop to ask about the bastion's key, so the key is pinned here (TUNNEL.hostKey) and plink
// runs with -batch: a changed key fails the tunnel instead of prompting.

import { spawn, spawnSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';
import { ensureDatabaseUrl } from './database-url.mjs';

const root = process.cwd();
const rsDir = path.join(root, 'wayvo-rs');

// Same precedence as `next dev`: the real environment, then .env.development.local, .env.local,
// .env.development, .env. loadEnvFile never overwrites a variable that is already set.
// envSource records which file set each variable, for the APP_URL check's message.
const envSource = {};
for (const file of ['.env.development.local', '.env.local', '.env.development', '.env']) {
  if (!fs.existsSync(path.join(root, file))) continue;
  const before = new Set(Object.keys(process.env));
  process.loadEnvFile(path.join(root, file));
  for (const key of Object.keys(process.env)) if (!before.has(key)) envSource[key] = file;
}
// The app database from DB_HOST, DB_NAME, … when they are set: next dev and wayvo-rs both read DATABASE_URL.
ensureDatabaseUrl();

// QA databases, reached through the QA bastion over IAP. Each forward is local port → host:port
// inside the QA network; point DB_HOST / DB_PORT (and the datalake's) at 127.0.0.1 and these ports.
const TUNNEL = {
  instance: 'qa-ssh-001',
  project: 'qa-exol-oms-network',
  zone: 'us-central1-a',
  // The bastion's ed25519 host key, pinned for PuTTY on Windows (OpenSSH elsewhere checks it through
  // gcloud's own known_hosts). If the bastion is rebuilt, read the new one from a trusted machine:
  //   ssh-keygen -lf ~/.ssh/google_compute_known_hosts   (the compute.<instance id> line)
  hostKey: 'SHA256:agg5T/TR9+Oj2WpPhQACnxgPCZOjm5rgS10ThihUpvI',
  forwards: [
    { localPort: 15432, target: '172.25.11.6:5432' },
    { localPort: 25432, target: '172.25.11.5:6432' },
  ],
};

const isWindows = process.platform === 'win32';

// gcloud is gcloud.cmd on Windows, which Node starts only through a shell; quote the arguments with spaces.
function gcloud(args) {
  if (!isWindows) return { command: 'gcloud', args, options: {} };
  return { command: 'gcloud', args: args.map((arg) => (/\s/.test(arg) ? `"${arg}"` : arg)), options: { shell: true } };
}

const children = [];
let stopping = false;

function stopAll(code) {
  if (stopping) return;
  stopping = true;
  for (const child of children) {
    if (child.exitCode !== null) continue;
    if (isWindows) {
      // No process groups on Windows: end the whole tree (the shell, gcloud and plink).
      spawnSync('taskkill', ['/pid', String(child.pid), '/T', '/F'], { stdio: 'ignore' });
    } else if (child.ownGroup) {
      // gcloud runs ssh as its own child: signal the whole group so the forward does not outlive us.
      try {
        process.kill(-child.pid, 'SIGTERM');
      } catch {
        child.kill('SIGTERM');
      }
    } else {
      child.kill('SIGTERM');
    }
  }
  setTimeout(() => process.exit(code), 500).unref();
}

process.on('SIGINT', () => stopAll(130));
process.on('SIGTERM', () => stopAll(143));

function run(command, args, options) {
  const result = spawnSync(command, args, { stdio: 'inherit', ...options });
  if (result.error) throw result.error;
  if (result.status !== 0) throw new Error(`${command} ${args.join(' ')} exited with ${result.status}`);
}

// Coloured line prefixes so the two processes' output can be told apart (plain when not a terminal).
const useColor = process.stdout.isTTY && !process.env.NO_COLOR;
const NEXT_PREFIX = useColor ? '\x1b[36m[next]\x1b[0m ' : '[next] ';
const RS_PREFIX = useColor ? '\x1b[35m[wayvo-rs]\x1b[0m ' : '[wayvo-rs] ';
const DEV_PREFIX = useColor ? '\x1b[31m[dev]\x1b[0m ' : '[dev] ';
const TUNNEL_PREFIX = useColor ? '\x1b[33m[tunnel]\x1b[0m ' : '[tunnel] ';

function pipeWithPrefix(stream, out, prefix) {
  let pending = '';
  stream.on('data', (chunk) => {
    const lines = (pending + chunk.toString()).split('\n');
    pending = lines.pop() ?? '';
    for (const line of lines) out.write(`${prefix}${line}\n`);
  });
  stream.on('end', () => {
    if (pending) out.write(`${prefix}${pending}\n`);
  });
}

function isPortOpen(port) {
  return new Promise((resolve) => {
    const socket = net.connect({ host: '127.0.0.1', port });
    socket.setTimeout(1000);
    socket.once('connect', () => {
      socket.destroy();
      resolve(true);
    });
    for (const event of ['error', 'timeout']) {
      socket.once(event, () => {
        socket.destroy();
        resolve(false);
      });
    }
  });
}

async function closedForwards() {
  const open = await Promise.all(TUNNEL.forwards.map((forward) => isPortOpen(forward.localPort)));
  return TUNNEL.forwards.filter((_, index) => !open[index]);
}

async function startTunnel() {
  // Only the forwards whose local port is closed: one you opened yourself is left alone.
  const forwards = await closedForwards();
  if (forwards.length === 0) {
    console.info(`${TUNNEL_PREFIX}the local ports already answer; using the tunnel that is running.`);
    return;
  }
  const ports = forwards.map((forward) => forward.localPort).join(' and ');
  const version = gcloud(['--version']);
  const versionResult = spawnSync(version.command, version.args, { stdio: 'ignore', ...version.options });
  if (versionResult.error || versionResult.status !== 0) {
    console.warn(
      `${TUNNEL_PREFIX}gcloud is not installed (https://cloud.google.com/sdk/docs/install); starting without the tunnel.`,
    );
    return;
  }
  // Sign in only when there is no usable credential (none yet, or expired).
  const token = gcloud(['auth', 'print-access-token']);
  if (spawnSync(token.command, token.args, { stdio: 'ignore', ...token.options }).status !== 0) {
    if (!process.stdin.isTTY) {
      console.warn(`${TUNNEL_PREFIX}not signed in to gcloud; run \`gcloud auth login\`. Starting without the tunnel.`);
      return;
    }
    console.info(`${TUNNEL_PREFIX}signing in to gcloud`);
    const login = gcloud(['auth', 'login']);
    run(login.command, login.args, login.options);
  }

  console.info(`${TUNNEL_PREFIX}opening ${ports} through ${TUNNEL.instance}`);
  const ssh = gcloud([
    'compute',
    'ssh',
    TUNNEL.instance,
    `--project=${TUNNEL.project}`,
    `--zone=${TUNNEL.zone}`,
    '--tunnel-through-iap',
    // No prompts: stdin is not attached, so a first-run question would hang the start.
    '--quiet',
    ...forwards.map((forward) => `--ssh-flag=-L ${forward.localPort}:${forward.target}`),
    // Forward only, no remote shell.
    '--ssh-flag=-N',
    ...(isWindows
      ? [
          // A remote command makes gcloud use console plink instead of the putty.exe window; -N
          // means it is never run. -batch never prompts, and -hostkey trusts only the bastion's key.
          '--command=sleep infinity',
          '--ssh-flag=-batch',
          `--ssh-flag=-hostkey ${TUNNEL.hostKey}`,
        ]
      : ['--ssh-flag=-o ExitOnForwardFailure=yes']),
  ]);
  // Own process group on macOS/Linux so stopAll can end gcloud and ssh together; on Windows detached
  // would open a separate console window, and stopAll uses taskkill instead.
  const child = spawn(ssh.command, ssh.args, {
    stdio: ['ignore', 'pipe', 'pipe'],
    detached: !isWindows,
    ...ssh.options,
  });
  child.ownGroup = !isWindows;
  pipeWithPrefix(child.stdout, process.stdout, TUNNEL_PREFIX);
  pipeWithPrefix(child.stderr, process.stderr, TUNNEL_PREFIX);
  let exited = false;
  child.on('error', (error) => {
    exited = true;
    console.error(`${TUNNEL_PREFIX}could not start: ${error.message}`);
  });
  child.on('exit', (code, signal) => {
    exited = true;
    if (!stopping) {
      console.warn(
        `${TUNNEL_PREFIX}closed (${signal ?? code}); database connections will fail until \`pnpm dev\` is restarted.`,
      );
    }
  });
  children.push(child);

  // The app runs its migrations as it starts, so wait for the forwards before starting it.
  const deadline = Date.now() + 45_000;
  while (!exited && Date.now() < deadline) {
    if ((await closedForwards()).length === 0) {
      console.info(`${TUNNEL_PREFIX}ready`);
      return;
    }
    await new Promise((resolve) => setTimeout(resolve, 500));
  }
  console.warn(`${TUNNEL_PREFIX}${ports} did not open; starting anyway.`);
}

function wantsTunnel() {
  if (process.env.DEV_TUNNEL === '0') return false;
  if (process.env.DEV_TUNNEL === '1') return true;
  const ports = TUNNEL.forwards.map((forward) => String(forward.localPort));
  const configured = [process.env.DB_PORT, process.env.DATALAKE_DB_PORT];
  return ports.some((port) => configured.includes(port) || process.env.DATABASE_URL?.includes(`:${port}/`));
}

function startWayvoRs() {
  if (spawnSync('cargo', ['--version'], { stdio: 'ignore' }).error) {
    console.warn(
      `${RS_PREFIX}WAYVO_RS_EMBEDDED=1 but cargo is not installed (https://rustup.rs); starting Next.js alone.`,
    );
    return;
  }

  const modelDir = path.join(rsDir, 'model');
  const libDir = path.join(rsDir, 'lib');
  if (!fs.existsSync(path.join(modelDir, 'model.safetensors'))) {
    console.info(`${RS_PREFIX}fetching the embedding model (first run only)`);
    run('sh', [path.join(rsDir, 'scripts/fetch-model.sh')], { env: { ...process.env, MODEL_DIR: modelDir } });
  }
  if (!fs.existsSync(libDir) || fs.readdirSync(libDir).length === 0) {
    console.info(`${RS_PREFIX}fetching PDFium (first run only)`);
    run('sh', [path.join(rsDir, 'scripts/fetch-pdfium.sh')], { env: { ...process.env, LIB_DIR: libDir } });
  }

  console.info(`${RS_PREFIX}building (cargo build --release; quick when nothing changed)`);
  run('cargo', ['build', '--release', '--bin', 'wayvo-rs'], { cwd: rsDir });

  const port = process.env.WAYVO_RS_PORT || '8787';
  const token = process.env.WAYVO_RS_TOKEN || randomBytes(32).toString('hex');
  const rsEnv = {
    ...process.env,
    WAYVO_RS_TOKEN: token,
    WAYVO_RS_BIND: `127.0.0.1:${port}`,
    WAYVO_RS_MODEL_DIR: modelDir,
    WAYVO_RS_PDFIUM_LIB: libDir,
    WAYVO_STORAGE_PROVIDER: process.env.WAYVO_STORAGE_PROVIDER || 'gcs',
    WAYVO_RS_MODULES: process.env.WAYVO_RS_MODULES || 'embed,utils',
  };
  // node-postgres' sslmode=no-verify is not a value the Rust driver parses: ask for TLS instead, as the container
  // entrypoint does. wayvo-rs always verifies the server certificate, so a database whose certificate no CA vouches
  // for (Exol's app database is self-signed) needs its fingerprint in WAYVO_RS_PG_TLS_PIN_SHA256.
  if (rsEnv.DATABASE_URL?.includes('sslmode=no-verify')) {
    rsEnv.DATABASE_URL = rsEnv.DATABASE_URL.replace('sslmode=no-verify', 'sslmode=require');
    if (!rsEnv.WAYVO_RS_PG_TLS_PIN_SHA256) {
      console.warn(
        `${RS_PREFIX}the database URL says sslmode=no-verify and WAYVO_RS_PG_TLS_PIN_SHA256 is not set: wayvo-rs will refuse a certificate the system CA store does not trust.`,
      );
    }
  }

  const child = spawn(path.join(rsDir, 'target/release/wayvo-rs'), [], {
    cwd: rsDir,
    env: rsEnv,
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  pipeWithPrefix(child.stdout, process.stdout, RS_PREFIX);
  pipeWithPrefix(child.stderr, process.stderr, RS_PREFIX);
  child.on('exit', (code, signal) => {
    if (!stopping) {
      console.warn(`${RS_PREFIX}exited (${signal ?? code}); Next.js keeps running without embeddings.`);
    }
  });
  children.push(child);

  // Next.js reads these from its environment, which wins over the .env files.
  process.env.WAYVO_RS_URL = `http://127.0.0.1:${port}`;
  process.env.WAYVO_RS_TOKEN = token;
}

// The links the app builds (sign-in redirects, email links, short links) all start with APP_URL, so a dev
// server on another port hands out links to the wrong place, and nothing on screen says why. Stop before
// starting anything when a local APP_URL and the port Next.js will use differ. With neither -p nor PORT,
// Next.js would take 3000 and move to the next free port when that is busy, so the port is taken from
// APP_URL and passed explicitly: a busy port then fails instead of moving. DEV_CHECK_APP_URL=0 skips this
// (say, behind a local proxy that serves APP_URL and forwards to another port).
function checkAppUrlPort() {
  if (process.env.DEV_CHECK_APP_URL === '0') return;
  const appUrl = readAppUrl();
  if (!appUrl) return;
  let url;
  try {
    url = new URL(appUrl.value);
  } catch {
    return;
  }
  const host = url.hostname;
  const local = host === 'localhost' || host.endsWith('.localhost') || ['127.0.0.1', '[::1]', '0.0.0.0'].includes(host);
  if (!local) return;
  const appPort = Number(url.port || (url.protocol === 'https:' ? 443 : 80));

  const argPort = portFromArgs(process.argv.slice(2));
  const port = argPort ?? (process.env.PORT ? Number(process.env.PORT) : undefined);
  if (port === undefined) {
    process.env.PORT = String(appPort);
    return;
  }
  if (port === appPort) return;

  const portFrom = argPort !== undefined ? 'the -p/--port argument' : `PORT in ${envSource.PORT ?? 'the environment'}`;
  console.error(
    `${DEV_PREFIX}APP_URL is ${appUrl.value} (${appUrl.from}), but Next.js would listen on ${port} (${portFrom}).\n` +
      `${DEV_PREFIX}Sign-in redirects and email links would point at port ${appPort}. Make them match: ` +
      `set APP_URL to ${url.protocol}//${url.host.replace(/:\d+$/, '')}:${port}, or the port to ${appPort}.\n` +
      `${DEV_PREFIX}DEV_CHECK_APP_URL=0 skips this check (for a local proxy in front of the dev server).`,
  );
  process.exit(1);
}

// APP_URL as the app will see it: the environment (and .env files) first, else appUrl in config/*.yml in
// node-config's order for development (the last file that sets it wins).
function readAppUrl() {
  if (process.env.APP_URL) return { value: process.env.APP_URL, from: envSource.APP_URL ?? 'the environment' };
  let found;
  for (const file of ['default.yml', 'development.yml', 'local.yml', 'local-development.yml']) {
    const full = path.join(root, 'config', file);
    if (!fs.existsSync(full)) continue;
    const match = fs.readFileSync(full, 'utf8').match(/^appUrl:\s*['"]?([^'"\s#]+)/m);
    if (match) found = { value: match[1], from: `appUrl in config/${file}` };
  }
  return found;
}

function portFromArgs(args) {
  for (let index = 0; index < args.length; index++) {
    const arg = args[index];
    if ((arg === '-p' || arg === '--port') && args[index + 1]) return Number(args[index + 1]);
    const inline = arg.match(/^(?:--port=|-p=?)(\d+)$/);
    if (inline) return Number(inline[1]);
  }
  return undefined;
}

checkAppUrlPort();

if (wantsTunnel()) {
  try {
    await startTunnel();
  } catch (error) {
    console.error(`${TUNNEL_PREFIX}could not start: ${error.message}. Starting without the tunnel.`);
  }
}

if (process.env.WAYVO_RS_EMBEDDED === '1') {
  try {
    startWayvoRs();
  } catch (error) {
    console.error(`${RS_PREFIX}could not start: ${error.message}. Starting Next.js alone.`);
  }
}

// Piped so its lines get the [next] prefix; FORCE_COLOR keeps Next.js colours when this is a terminal.

// Run Next's CLI with this Node rather than the `next` shim, which is next.cmd on Windows.
const next = spawn(
  process.execPath,
  [path.join(root, 'node_modules/next/dist/bin/next'), 'dev', ...process.argv.slice(2)],
  {
    stdio: ['inherit', 'pipe', 'pipe'],
    env: useColor ? { FORCE_COLOR: '1', ...process.env } : process.env,
  },
);
pipeWithPrefix(next.stdout, process.stdout, NEXT_PREFIX);
pipeWithPrefix(next.stderr, process.stderr, NEXT_PREFIX);
children.push(next);
next.on('exit', (code) => stopAll(code ?? 0));
