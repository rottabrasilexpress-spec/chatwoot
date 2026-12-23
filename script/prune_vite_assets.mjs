// Keeps in public/vite only what the last KEEP_VERSIONS published versions use.
// Every deploy copies this folder into three images: with all the old versions
// it reached 5.8 GB and filled the server's disk (23/12/2026). A tab still open
// on a recent version keeps finding its files.
//
//   node script/prune_vite_assets.mjs          shows what would go
//   node script/prune_vite_assets.mjs --write  removes from disk and from git
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const KEEP_VERSIONS = 15;
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const folder = 'public/vite';
const manifestFile = `${folder}/.vite/manifest.json`;
const git = (args, options = {}) =>
  execFileSync('git', args, {
    cwd: root,
    encoding: 'utf8',
    maxBuffer: 1 << 28,
    ...options,
  });

const assetsOf = manifest =>
  Object.values(manifest).flatMap(entry => [
    entry.file,
    ...(entry.css ?? []),
    ...(entry.assets ?? []),
  ]);

const keep = new Set(
  assetsOf(JSON.parse(fs.readFileSync(path.join(root, manifestFile), 'utf8')))
);
git(['log', '--format=%H', `-${KEEP_VERSIONS}`, '--', manifestFile])
  .split('\n')
  .filter(Boolean)
  .forEach(commit =>
    assetsOf(JSON.parse(git(['show', `${commit}:${manifestFile}`]))).forEach(
      asset => keep.add(asset)
    )
  );

const stale = file =>
  file.startsWith(`${folder}/assets/`) &&
  !keep.has(file.slice(folder.length + 1));
const tracked = git(['ls-files', '-z', '--', `${folder}/assets`])
  .split('\0')
  .filter(file => file && stale(file));
const onDisk = fs
  .readdirSync(path.join(root, folder, 'assets'))
  .map(name => `${folder}/assets/${name}`)
  .filter(stale);

process.stdout.write(
  `Kept: ${keep.size} | old in git: ${tracked.length} | old on disk: ${onDisk.length}\n`
);

if (process.argv.includes('--write')) {
  if (tracked.length > 0) {
    git(
      ['rm', '--cached', '-q', '--pathspec-from-file=-', '--pathspec-file-nul'],
      { input: tracked.join('\0') }
    );
  }
  onDisk.forEach(file => fs.rmSync(path.join(root, file)));
}
