// Takes a group request from the Rotta chat, opens (or reuses) WhatsApp Web
// and hands the request to it; sends the progress back to the chat tab.
// Requests live in session storage: the service worker may sleep meanwhile.
const WA_URL = 'https://web.whatsapp.com/';
const WA_ORIGIN = 'https://web.whatsapp.com';
// The chat opens at both addresses.
const CHAT_ORIGINS = new Set([
  'https://atendimento.via-cargo.com',
  'https://n8nsaas-chatwoot-rotta.u9nqzz.easypanel.host',
]);
const MAX_AGE = 15 * 60 * 1000;
// A request WhatsApp Web has not picked up by then is reported as failed.
const TAKE_TIMEOUT = 60 * 1000;
const WATCHDOG = 'rotta-wa-watchdog';
const FINAL = new Set(['done', 'error']);
// From these steps on, WhatsApp is changing things: never hand the job out again.
const STARTED = new Set(['creating', 'welcome', 'done']);

const LIMITS = { id: 64, name: 100, welcome: 4000, participants: 10, label: 100, phone: 30 };
const BAD_IDS = new Set(['__proto__', 'constructor', 'prototype']);

const RELOAD_WA = 'Recarregue o WhatsApp Web e tente de novo.';
const NOT_TAKEN = `O WhatsApp Web não respondeu. ${RELOAD_WA}`;
const EXPIRED = `O pedido expirou sem resposta do WhatsApp Web. ${RELOAD_WA}`;

const own = (jobs, id) => (Object.prototype.hasOwnProperty.call(jobs, id) ? jobs[id] : undefined);

const notify = (tabId, payload) => {
  if (!tabId) return;
  chrome.tabs.sendMessage(tabId, { type: 'status', payload }).catch(() => {});
};

// ---- Job store: every read-modify-write goes through one chain ----
let chain = Promise.resolve();

const readJobs = async () => {
  const { jobs } = await chrome.storage.session.get('jobs');
  return jobs && typeof jobs === 'object' ? jobs : {};
};

// Requests that waited too long leave the store; their chat hears about it.
const sweep = jobs => {
  const now = Date.now();
  const failed = [];
  Object.keys(jobs).forEach(id => {
    const entry = jobs[id];
    const age = now - (entry.at || 0);
    let error = '';
    if (age > MAX_AGE) error = EXPIRED;
    else if (!entry.taken && age >= TAKE_TIMEOUT) error = NOT_TAKEN;
    if (!error) return;
    failed.push({ requester: entry.requester, payload: { id, status: 'error', error } });
    delete jobs[id];
  });
  return failed;
};

const nextCheck = jobs => {
  const times = Object.values(jobs).map(entry => (entry.at || 0) + (entry.taken ? MAX_AGE : TAKE_TIMEOUT) + 1000);
  return times.length ? Math.min(...times) : null;
};

const scheduleWatchdog = when => {
  if (when == null) chrome.alarms.clear(WATCHDOG).catch(() => {});
  else chrome.alarms.create(WATCHDOG, { when: Math.max(when, Date.now() + 1000) }).catch(() => {});
};

const withJobs = fn => {
  const step = chain.then(async () => {
    const jobs = await readJobs();
    const failed = sweep(jobs);
    const result = await fn(jobs);
    await chrome.storage.session.set({ jobs });
    failed.forEach(({ requester, payload }) => notify(requester, payload));
    scheduleWatchdog(nextCheck(jobs));
    return result;
  });
  chain = step.catch(() => {});
  return step;
};

// ---- Requests from the chat ----
const text = (value, limit) => {
  if (value == null) return '';
  if (typeof value !== 'string' && typeof value !== 'number') return null;
  const clean = String(value);
  return clean.length > limit ? null : clean;
};

// Returns { id, job } or { error } in pt-BR for the chat.
const validate = message => {
  const id = message?.id;
  if (typeof id !== 'string' || !id || id.length > LIMITS.id || BAD_IDS.has(id) || !/^[A-Za-z0-9_-]+$/.test(id)) {
    return { error: 'Pedido inválido (identificador).' };
  }
  const raw = message.job;
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return { id, error: 'Pedido inválido.' };
  if (typeof raw.name !== 'string') return { id, error: 'O grupo está sem nome.' };
  const name = raw.name.replace(/\s+/g, ' ').trim();
  if (!name) return { id, error: 'O grupo está sem nome.' };
  if (name.length > LIMITS.name) return { id, error: `O nome do grupo passa de ${LIMITS.name} caracteres.` };
  const welcome = text(raw.welcome, LIMITS.welcome);
  if (welcome == null) return { id, error: `A mensagem de boas-vindas passa de ${LIMITS.welcome} caracteres.` };
  if (!Array.isArray(raw.participants) || !raw.participants.length) return { id, error: 'O grupo está sem participantes.' };
  if (raw.participants.length > LIMITS.participants) {
    return { id, error: `No máximo ${LIMITS.participants} participantes por grupo.` };
  }
  const participants = [];
  for (const person of raw.participants) {
    if (!person || typeof person !== 'object') return { id, error: 'Participante inválido.' };
    const label = text(person.label, LIMITS.label);
    const phone = text(person.phone, LIMITS.phone);
    if (label == null || phone == null) return { id, error: 'Participante inválido.' };
    participants.push({ label, phone });
  }
  return { id, job: { name, welcome, participants } };
};

const focusTab = async tab => {
  await chrome.tabs.update(tab.id, { active: true });
  if (tab.windowId != null) await chrome.windows.update(tab.windowId, { focused: true });
};

const handleCreate = async ({ id, job }, requester) => {
  await withJobs(jobs => {
    jobs[id] = { job, requester: requester.id, requesterWindow: requester.windowId, at: Date.now(), taken: false, started: false };
  });
  notify(requester.id, { id, status: 'opening' });

  let [wa] = await chrome.tabs.query({ url: `${WA_URL}*` });
  if (wa) await focusTab(wa);
  else wa = await chrome.tabs.create({ url: WA_URL, active: true });

  // Marked as taken before sending, so a pull never hands it out twice.
  const claimed = await withJobs(jobs => {
    const entry = own(jobs, id);
    if (!entry || entry.taken) return false;
    entry.waTab = wa.id;
    entry.taken = true;
    return true;
  });
  if (!claimed) return;
  try {
    await chrome.tabs.sendMessage(wa.id, { type: 'run', id, job });
  } catch (error) {
    // No content script there: still loading (it pulls when ready), or it
    // was open before the extension was installed/updated (needs a reload).
    await withJobs(jobs => {
      const entry = own(jobs, id);
      if (entry && !entry.started) entry.taken = false;
    });
    const tab = await chrome.tabs.get(wa.id).catch(() => null);
    if (tab?.status === 'complete') await chrome.tabs.reload(wa.id).catch(() => {});
  }
};

// ---- WhatsApp Web side ----
const pullFor = tabId => withJobs(jobs => Object.entries(jobs)
  .filter(([, entry]) => !entry.started && (!entry.taken || entry.waTab === tabId))
  .map(([id, entry]) => {
    entry.taken = true;
    entry.waTab = tabId;
    return { id, job: entry.job };
  }));

const forward = async (payload, tabId) => {
  if (!payload || typeof payload !== 'object' || typeof payload.id !== 'string') return;
  const entry = await withJobs(jobs => {
    const found = own(jobs, payload.id);
    if (!found || found.waTab !== tabId) return null;
    if (STARTED.has(payload.status)) found.started = true;
    found.taken = true;
    if (FINAL.has(payload.status)) delete jobs[payload.id];
    return { ...found };
  });
  if (!entry) return;
  notify(entry.requester, payload);
  // Back to the chat, where the pop-up shows the result.
  if (payload.status === 'done') {
    chrome.tabs.get(entry.requester).then(focusTab).catch(() => {});
  }
};

const originOf = sender => {
  if (sender.origin) return sender.origin;
  try {
    return new URL(sender.url).origin;
  } catch (error) {
    return '';
  }
};

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (!sender.tab || sender.id !== chrome.runtime.id) return false;
  const origin = originOf(sender);
  if (message?.type === 'create' && CHAT_ORIGINS.has(origin)) {
    const request = validate(message);
    if (request.error) {
      if (request.id) notify(sender.tab.id, { id: request.id, status: 'error', error: request.error });
      return false;
    }
    handleCreate(request, sender.tab).catch(error => {
      notify(sender.tab.id, { id: request.id, status: 'error', error: `Não foi possível abrir o WhatsApp Web: ${error?.message || error}` });
    });
    return false;
  }
  if (origin !== WA_ORIGIN) return false;
  if (message?.type === 'pull') {
    pullFor(sender.tab.id).then(sendResponse, () => sendResponse([]));
    return true;
  }
  if (message?.type === 'status') {
    forward(message.payload, sender.tab.id).catch(() => {});
  }
  return false;
});

chrome.alarms.onAlarm.addListener(alarm => {
  if (alarm.name === WATCHDOG) withJobs(() => {}).catch(() => {});
});

// WhatsApp Web tabs opened before install/update have no content scripts.
chrome.runtime.onInstalled.addListener(async () => {
  const tabs = await chrome.tabs.query({ url: `${WA_URL}*` }).catch(() => []);
  tabs.forEach(tab => chrome.tabs.reload(tab.id).catch(() => {}));
});
