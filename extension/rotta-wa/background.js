// Takes a group request from the Rotta chat, opens (or reuses) WhatsApp Web
// and hands the request to it; sends the progress back to the chat tab.
// Requests live in session storage: the service worker may sleep meanwhile.
const WA_URL = 'https://web.whatsapp.com/';
const MAX_AGE = 15 * 60 * 1000;
const FINAL = new Set(['done', 'error']);

const readJobs = async () => (await chrome.storage.session.get('jobs')).jobs || {};
const writeJobs = jobs => chrome.storage.session.set({ jobs });

const prune = jobs => {
  const now = Date.now();
  Object.keys(jobs).forEach(id => {
    if (now - (jobs[id].at || 0) > MAX_AGE) delete jobs[id];
  });
  return jobs;
};

const notify = (tabId, payload) => {
  if (!tabId) return;
  chrome.tabs.sendMessage(tabId, { type: 'status', payload }).catch(() => {});
};

const focusTab = async tab => {
  await chrome.tabs.update(tab.id, { active: true });
  if (tab.windowId != null) await chrome.windows.update(tab.windowId, { focused: true });
};

const handleCreate = async (message, requester) => {
  const jobs = prune(await readJobs());
  jobs[message.id] = { job: message.job, requester: requester.id, requesterWindow: requester.windowId, at: Date.now(), taken: false };
  await writeJobs(jobs);
  notify(requester.id, { id: message.id, status: 'opening' });

  let [wa] = await chrome.tabs.query({ url: `${WA_URL}*` });
  if (wa) await focusTab(wa);
  else wa = await chrome.tabs.create({ url: WA_URL, active: true });

  const current = await readJobs();
  if (!current[message.id]) return;
  current[message.id].waTab = wa.id;
  await writeJobs(current);
  try {
    await chrome.tabs.sendMessage(wa.id, { type: 'run', id: message.id, job: message.job });
    const after = await readJobs();
    if (after[message.id]) {
      after[message.id].taken = true;
      await writeJobs(after);
    }
  } catch (error) {
    // WhatsApp Web is still loading: it asks for pending requests when ready.
  }
};

const pullFor = async tabId => {
  const jobs = prune(await readJobs());
  const pending = Object.entries(jobs)
    .filter(([, entry]) => !entry.taken && (entry.waTab == null || entry.waTab === tabId))
    .map(([id, entry]) => {
      entry.taken = true;
      entry.waTab = tabId;
      return { id, job: entry.job };
    });
  await writeJobs(jobs);
  return pending;
};

const forward = async payload => {
  const jobs = await readJobs();
  const entry = jobs[payload?.id];
  if (!entry) return;
  notify(entry.requester, payload);
  if (!FINAL.has(payload.status)) return;
  delete jobs[payload.id];
  await writeJobs(jobs);
  // Back to the chat, where the pop-up shows the result.
  if (payload.status === 'done') {
    chrome.tabs.get(entry.requester).then(focusTab).catch(() => {});
  }
};

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (message?.type === 'create' && sender.tab) {
    handleCreate(message, sender.tab).catch(error => {
      notify(sender.tab.id, { id: message.id, status: 'error', error: `Não foi possível abrir o WhatsApp Web: ${error?.message || error}` });
    });
    return false;
  }
  if (message?.type === 'pull' && sender.tab) {
    pullFor(sender.tab.id).then(sendResponse);
    return true;
  }
  if (message?.type === 'status') {
    forward(message.payload);
  }
  return false;
});
