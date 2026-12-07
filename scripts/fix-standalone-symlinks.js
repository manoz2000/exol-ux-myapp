import fs from 'node:fs';
import path from 'node:path';

const standaloneNodeModules = path.join(process.cwd(), '.next/standalone/node_modules');

// The .pnpm directory of a traced package, whatever version the lockfile resolved
// (e.g. `sharp@0.35.4_@types+node@26.6.3`). A hardcoded version goes stale on the next bump
// and leaves a dangling symlink.
function pnpmPackageDir(name) {
  const pnpmDir = path.join(standaloneNodeModules, '.pnpm');
  const prefix = `${name.replace('/', '+')}@`;
  const match = fs.existsSync(pnpmDir) ? fs.readdirSync(pnpmDir).find((entry) => entry.startsWith(prefix)) : undefined;
  return match ? `.pnpm/${match}/node_modules/${name}` : undefined;
}

// Native packages that Next.js standalone output may not symlink correctly under pnpm.
const packagesToLink = [{ name: 'sharp', pnpmPath: pnpmPackageDir('sharp') }].filter(({ name, pnpmPath }) => {
  if (!pnpmPath) {
    console.warn(`Skipping ${name}: not in the standalone trace`);
  }
  return pnpmPath;
});

// @napi-rs/canvas packages - need to link the main package and platform-specific bindings.
// The build's arch picks the binding, as in next.config.ts: x64 for GKE's default nodes, arm64 for Arm nodes.
const canvasBinding = process.arch === 'x64' ? 'linux-x64-gnu' : 'linux-arm64-gnu';
const napiRsCanvasPackages = [
  { name: '@napi-rs/canvas', pnpmPath: '.pnpm/@napi-rs+canvas@0.1.84/node_modules/@napi-rs/canvas' },
  {
    name: `@napi-rs/canvas-${canvasBinding}`,
    pnpmPath: `.pnpm/@napi-rs+canvas-${canvasBinding}@0.1.84/node_modules/@napi-rs/canvas-${canvasBinding}`,
  },
];

packagesToLink.forEach(({ name, pnpmPath }) => {
  const linkPath = path.join(standaloneNodeModules, name);
  const targetPath = pnpmPath;

  // Ensure parent directory exists
  const parentDir = path.dirname(linkPath);
  if (!fs.existsSync(parentDir)) {
    console.info(`Creating parent directory: ${parentDir}`);
    fs.mkdirSync(parentDir, { recursive: true });
  }

  console.info(`Removing existing symlink: ${linkPath}`);
  fs.rmSync(linkPath, { recursive: true, force: true });

  fs.symlinkSync(targetPath, linkPath, 'dir');
  console.info(`Created symlink: ${name} -> ${pnpmPath}`);
});

// Handle @napi-rs scoped packages
const napiRsDir = path.join(standaloneNodeModules, '@napi-rs');
if (!fs.existsSync(napiRsDir)) {
  fs.mkdirSync(napiRsDir, { recursive: true });
  console.info(`Created directory: ${napiRsDir}`);
}

napiRsCanvasPackages.forEach(({ name, pnpmPath }) => {
  const packageName = name.replace('@napi-rs/', '');
  const linkPath = path.join(napiRsDir, packageName);
  // Adjust relative path since we're inside @napi-rs directory
  const targetPath = path.join('..', pnpmPath);

  // Check if the source package exists in pnpm store
  const sourcePath = path.join(standaloneNodeModules, pnpmPath);
  if (!fs.existsSync(sourcePath)) {
    console.warn(`Skipping ${name}: source not found at ${sourcePath}`);
    return;
  }

  console.info(`Removing existing symlink: ${linkPath}`);
  fs.rmSync(linkPath, { recursive: true, force: true });

  fs.symlinkSync(targetPath, linkPath, 'dir');
  console.info(`Created symlink: ${name} -> ${targetPath}`);
});

console.info('Symlinks created successfully!');
