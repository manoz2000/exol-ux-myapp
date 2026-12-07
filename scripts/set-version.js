import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';

const pkg = JSON.parse(readFileSync(path.resolve('package.json'), 'utf8'));
const now = new Date();
function pad(n) {
  return n.toString().padStart(2, '0');
}
const date = `${now.getFullYear()}${pad(now.getMonth() + 1)}${pad(now.getDate())}`;
const time = `${pad(now.getHours())}${pad(now.getMinutes())}`;
const version = `${pkg.version}.${date}${time}`;
const content = `export const APP_VERSION = '${version}';
`;

const targets = [
  path.resolve('src/lib/app-info.js'),
  path.resolve('node_modules/@wayvo-ai/core/src/lib/app-info.js'),
  path.resolve('node_modules/@wayvo-ai/core/dist/lib/app-info.js'),
];

targets.forEach((target) => {
  const dir = path.dirname(target);
  if (!existsSync(dir)) {
    return;
  }

  writeFileSync(target, content);
});
