// What failed on this screen lately. It never leaves the browser by itself: it
// only goes along when the person reports a problem (rottaReport.js), so nobody
// has to know how to describe an error.
const LIMIT = 12;
const LINE = 300;
const trail = [];
let started = false;

const add = text => {
  const line = text.replace(/\s+/g, ' ').trim().slice(0, LINE);
  const last = trail[trail.length - 1];
  if (!line || last?.line === line) return;
  trail.push({ line, at: new Date().toLocaleTimeString('pt-BR') });
  if (trail.length > LIMIT) trail.shift();
};
const textOf = value =>
  value instanceof Error ? `${value.name}: ${value.message}` : String(value);

export const recentErrors = () => trail.map(({ line, at }) => `${at} ${line}`);

export const startErrorTrail = () => {
  if (started) return;
  started = true;
  window.addEventListener('error', ({ message, filename, lineno }) => {
    if (message)
      add(`${message} (${String(filename).split('/').pop()}:${lineno})`);
  });
  window.addEventListener('unhandledrejection', ({ reason }) =>
    add(textOf(reason))
  );
  // Vue answers its own errors here.
  /* eslint-disable no-console */
  const original = console.error;
  console.error = (...args) => {
    add(args.map(textOf).join(' '));
    original.apply(console, args);
  };
  /* eslint-enable no-console */
  try {
    new PerformanceObserver(list =>
      list.getEntries().forEach(({ name, responseStatus }) => {
        // Only the path: the rest of an address may say too much.
        if (responseStatus >= 400)
          add(`HTTP ${responseStatus} ${new URL(name).pathname}`);
      })
    ).observe({ type: 'resource' });
  } catch {
    // An older browser: the other two are enough.
  }
};
