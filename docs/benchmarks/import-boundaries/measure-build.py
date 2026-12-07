# Usage: python3 measure-build.py FRESH_WORKTREE LABEL OUTPUT_DIRECTORY
# macOS runner: /usr/bin/time reports maximum resident set size in bytes.
# Logs may contain application output; keep OUTPUT_DIRECTORY private.
import subprocess, pathlib, time, json, re, os, sys, hashlib
root = pathlib.Path(sys.argv[1])
label = sys.argv[2]
out = pathlib.Path(sys.argv[3]).resolve()
out.mkdir(parents=True, exist_ok=True)
assert not (root / '.next').exists(), 'Benchmark requires absent .next'
meta = {'label': label, 'revision': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip(), 'node': subprocess.check_output(['node', '--version'], text=True).strip(), 'next': json.loads((root / 'node_modules/next/package.json').read_text())['version'], 'core': json.loads((root / 'node_modules/@wayvo-ai/core/package.json').read_text())['version'], 'initial_next_absent': True, 'command': 'pnpm build', 'rss_sampling_interval_seconds': 1, 'node_options_from_build_script': json.loads((root / 'package.json').read_text())['scripts']['build']}
meta['git'] = subprocess.check_output(['git', '--version'], text=True).strip()
meta['pnpm'] = subprocess.check_output(['pnpm', '--version'], cwd=root, text=True).strip()
meta['environment_file_hashes'] = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in root.glob('.env*') if p.is_file() and not any(x in p.name for x in ['example', 'sample', 'template'])}
meta['lockfile_sha256'] = hashlib.sha256((root / 'pnpm-lock.yaml').read_bytes()).hexdigest()
meta['source_changes_before_build'] = subprocess.check_output(['git', 'diff', '--name-only', 'HEAD'], cwd=root, text=True).splitlines()
meta['untracked_files_before_build'] = subprocess.check_output(['git', 'ls-files', '--others', '--exclude-standard'], cwd=root, text=True).splitlines()
log = out / (label + '-build.log')
fd = os.open(log, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 384)
start = time.monotonic()
proc = subprocess.Popen(['/usr/bin/time', '-l', 'pnpm', 'build'], cwd=root, stdout=fd, stderr=subprocess.STDOUT)
os.close(fd)
peak_proc = peak_tree = 0
samples = 0
while proc.poll() is None:
    try:
        lines = subprocess.check_output(['ps', '-axo', 'pid=,ppid=,rss='], text=True).splitlines()
        rows = [tuple(map(int, x.split())) for x in lines if len(x.split()) == 3]
        descendants = {proc.pid}
        while True:
            updated = descendants | {p for p, pp, r in rows if pp in descendants}
            if updated == descendants:
                break
            descendants = updated
        rss = [r * 1024 for p, pp, r in rows if p in descendants]
        peak_proc = max(peak_proc, max(rss, default=0))
        peak_tree = max(peak_tree, sum(rss))
        samples += 1
    except subprocess.CalledProcessError:
        pass
    time.sleep(1)
meta.update(exit_code=proc.returncode, wall_seconds=round(time.monotonic() - start, 3), sampled_peak_single_process_rss_bytes=peak_proc, sampled_peak_process_tree_rss_bytes=peak_tree, rss_samples=samples)
text = log.read_text(errors='replace')
match = re.search('(\\d+)\\s+maximum resident set size', text)
meta['time_maximum_resident_set_size_bytes'] = int(match[1]) if match else None
trace = root / '.next/trace'
if trace.exists():
    events = []
    for line in trace.read_text().splitlines():
        try:
            events.extend(json.loads(line))
        except json.JSONDecodeError:
            pass
    meta['trace_durations_seconds'] = [{'name': e['name'], 'seconds': round(e.get('duration', 0) / 1000000.0, 3)} for e in events if e.get('name') in ['next-build', 'run-turbopack', 'webpack-build', 'static-check', 'static-generation', 'collect-build-traces']]
p = root / '.next/server/server-reference-manifest.json'
if p.exists():
    manifest = json.loads(p.read_text())
    meta['manifest_bytes'] = p.stat().st_size
    meta['actions'] = {}
    for runtime in ['node', 'edge']:
        actions = manifest.get(runtime, {})
        counts = [len(v.get('workers', {})) for v in actions.values()]
        meta['actions'][runtime] = {'count': len(actions), 'worker_entries': sum(counts), 'max_workers_per_action': max(counts, default=0)}
    meta['action_fanout'] = [{'name': v.get('exportedName'), 'file': v.get('filename'), 'workers': len(v.get('workers', {}))} for v in manifest.get('node', {}).values()]
p = root / '.next/required-server-files.json'
if p.exists():
    cfg = json.loads(p.read_text()).get('config', {})
    exp = cfg.get('experimental', {})
    meta['config'] = {'reactCompiler': cfg.get('reactCompiler'), 'cpus': exp.get('cpus'), 'webpackBuildWorker': exp.get('webpackBuildWorker'), 'turbopackFileSystemCacheForBuild': exp.get('turbopackFileSystemCacheForBuild'), 'serverSourceMaps': exp.get('serverSourceMaps'), 'output': cfg.get('output'), 'ignoreBuildErrors': cfg.get('typescript', {}).get('ignoreBuildErrors')}
(out / (label + '-metrics.json')).write_text(json.dumps(meta, indent=2) + '\n')
print(json.dumps({k: v for k, v in meta.items() if k != 'action_fanout'}, indent=2))
sys.exit(proc.returncode)
