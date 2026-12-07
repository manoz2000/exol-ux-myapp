import fs from 'node:fs';
import path from 'node:path';

// Next's standalone copy ships every server chunk but almost none of the
// .js.map files that experimental.serverSourceMaps emits alongside them
// (verified on 16.3.1: 5931 chunk maps in .next/server, 0 in standalone).
// Without the maps in the shipped bundle, --enable-source-maps on the
// container is a silent no-op. Copy the map for every .js file that
// standalone actually ships — and only those, so unshipped code adds nothing.

const srcRoot = path.join(process.cwd(), '.next/server');
const destRoot = path.join(process.cwd(), '.next/standalone/.next/server');

if (!fs.existsSync(destRoot)) {
  console.info('No .next/standalone/.next/server — skipping source map copy.');
  process.exit(0);
}

let copied = 0;
let missing = 0;
let bytes = 0;

const walk = (dir) => {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const destPath = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      walk(destPath);
    } else if (entry.name.endsWith('.js')) {
      const rel = path.relative(destRoot, destPath);
      const srcMap = path.join(srcRoot, `${rel}.map`);
      const destMap = `${destPath}.map`;
      if (fs.existsSync(destMap)) continue;
      if (!fs.existsSync(srcMap)) {
        missing++;
        continue;
      }
      fs.copyFileSync(srcMap, destMap);
      bytes += fs.statSync(destMap).size;
      copied++;
    }
  }
};

walk(destRoot);

console.info(
  `Copied ${copied} server source maps into standalone (${(bytes / 1048576).toFixed(1)} MB); ${missing} js files had no map.`,
);
