/* Verify public entrypoint identity without executing browser or server modules. */
import fs from 'node:fs';
import path from 'node:path';
import ts from '@typescript/typescript6';

// Resolve pnpm's real package location so peer dependencies resolve beside core.
const core = fs.realpathSync(path.resolve('node_modules/@wayvo-ai/core'));
const pkg = JSON.parse(fs.readFileSync(path.join(core, 'package.json'), 'utf8'));
const entries = Object.entries(pkg.exports).filter(([key, value]) => !key.includes('*') && value.types);
const roots = entries.map(([, value]) => path.join(core, value.types));
const program = ts.createProgram(roots, {
  moduleResolution: ts.ModuleResolutionKind.Bundler,
  module: ts.ModuleKind.ESNext,
  skipLibCheck: true,
  noEmit: true,
});
const checker = program.getTypeChecker();
function symbols(file) {
  const source = program.getSourceFile(file);
  const symbol = source && checker.getSymbolAtLocation(source);
  if (!symbol) throw new Error(`Cannot resolve public export: ${file}`);
  return new Map(checker.getExportsOfModule(symbol).map((item) => [item.name, item]));
}
function target(symbol) {
  return symbol.flags & ts.SymbolFlags.Alias ? checker.getAliasedSymbol(symbol) : symbol;
}
const broad = symbols(path.join(core, pkg.exports['./ui'].types));
const originalActions = symbols(path.join(core, pkg.exports['./server/actions'].types));
let checked = 0;
const errors = [];
for (const [key, entry] of entries) {
  if (!key.startsWith('./ui/') && key !== './hooks' && !key.startsWith('./server/actions/')) continue;
  if (!fs.existsSync(path.join(core, entry.default))) throw new Error(`Missing runtime export: ${key}`);
  const original = key.startsWith('./server/actions/') ? originalActions : broad;
  for (const [name, symbol] of symbols(path.join(core, entry.types))) {
    if (!original.has(name)) continue;
    checked++;
    const resolved = target(symbol);
    if (!resolved.declarations?.length || resolved !== target(original.get(name))) errors.push(`${key}: ${name}`);
  }
}
if (errors.length) throw new Error(`Changed symbol identities: ${errors.join(', ')}`);
console.info(JSON.stringify({ core: pkg.version, identicalPublicSymbols: checked }));
