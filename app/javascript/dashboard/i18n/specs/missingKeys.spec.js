import fs from 'node:fs';
import path from 'node:path';

// A text key that exists nowhere shows up raw on the screen
// ("CONVERSATION.TYPING.ONE" in the conversation list, 23/12/2026).
const ROOT = path.resolve(__dirname, '../..');
const KEY =
  /(?<![\w.])\$?tc?\(\s*['"]([A-Z][A-Z0-9_]+(?:\.[A-Za-z0-9_-]+)+)['"]/g;

const merge = (target, source) => {
  Object.entries(source).forEach(([key, value]) => {
    if (value && typeof value === 'object') {
      target[key] = merge(target[key] || {}, value);
    } else target[key] = value;
  });
  return target;
};

const texts = locale => {
  const folder = path.join(ROOT, 'i18n/locale', locale);
  return fs
    .readdirSync(folder)
    .filter(file => file.endsWith('.json'))
    .reduce(
      (all, file) =>
        merge(all, JSON.parse(fs.readFileSync(path.join(folder, file)))),
      {}
    );
};

const sources = folder =>
  fs.readdirSync(folder, { withFileTypes: true }).flatMap(entry => {
    const full = path.join(folder, entry.name);
    if (entry.isDirectory()) {
      return /^(i18n|specs?)$/.test(entry.name) ? [] : sources(full);
    }
    return /\.(vue|js)$/.test(entry.name) && !/spec|story/.test(entry.name)
      ? [full]
      : [];
  });

it('every text key used on screen exists in Portuguese or English', () => {
  const all = merge(texts('en'), texts('pt_BR'));
  const exists = key =>
    key.split('.').reduce((node, part) => node?.[part], all) !== undefined;
  const missing = sources(ROOT).flatMap(file =>
    [...fs.readFileSync(file, 'utf8').matchAll(KEY)]
      .map(match => match[1])
      .filter(key => !exists(key))
      .map(key => `${key} in ${path.relative(ROOT, file)}`)
  );
  expect(missing).toEqual([]);
});
