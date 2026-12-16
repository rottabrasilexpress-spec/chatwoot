// WhatsApp Web, extension side: passes requests to the page script (which
// talks to WhatsApp) and its progress to the extension.
(() => {
  const FROM_MAIN = 'rotta-wa-main';
  const TO_MAIN = 'rotta-wa-relay';
  const toMain = message => window.postMessage({ source: TO_MAIN, ...message }, location.origin);

  window.addEventListener('message', event => {
    if (event.source !== window || event.origin !== location.origin) return;
    const data = event.data;
    if (!data || data.source !== FROM_MAIN) return;
    if (data.type === 'status') {
      chrome.runtime.sendMessage({ type: 'status', payload: data.payload }).catch(() => {});
    } else if (data.type === 'ready') {
      chrome.runtime.sendMessage({ type: 'pull' }).then(jobs => {
        (jobs || []).forEach(({ id, job }) => toMain({ type: 'run', id, job }));
      }).catch(() => {});
    }
  });

  chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
    if (sender.id !== chrome.runtime.id || message?.type !== 'run') return false;
    toMain({ type: 'run', id: message.id, job: message.job });
    sendResponse({ ok: true });
    return false;
  });

  toMain({ type: 'hello' });
})();
