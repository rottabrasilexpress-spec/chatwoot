// Runs on the Rotta chat. Tells the page the extension is installed and
// carries group requests to the extension and their progress back.
(() => {
  const VERSION = chrome.runtime.getManifest().version;
  const FROM_PAGE = 'rotta-chat';
  const FROM_EXT = 'rotta-wa-ext';

  const announce = () => {
    document.documentElement.dataset.rottaWa = VERSION;
    window.postMessage({ source: FROM_EXT, type: 'rotta-wa:ready', version: VERSION }, location.origin);
  };

  window.addEventListener('message', event => {
    if (event.source !== window || event.origin !== location.origin) return;
    const data = event.data;
    if (!data || data.source !== FROM_PAGE) return;
    if (data.type === 'rotta-wa:ping') {
      announce();
      return;
    }
    if (data.type === 'rotta-wa:create' && data.id && data.job) {
      try {
        chrome.runtime.sendMessage({ type: 'create', id: String(data.id), job: data.job }).catch(() => {});
      } catch (error) {
        window.postMessage({
          source: FROM_EXT,
          type: 'rotta-wa:status',
          id: data.id,
          status: 'error',
          error: 'A extensão foi atualizada. Recarregue esta página (F5) e tente de novo.',
        }, location.origin);
      }
    }
  });

  chrome.runtime.onMessage.addListener(message => {
    if (message?.type !== 'status') return;
    window.postMessage({ source: FROM_EXT, type: 'rotta-wa:status', ...message.payload }, location.origin);
  });

  announce();
  document.addEventListener('DOMContentLoaded', announce, { once: true });
})();
